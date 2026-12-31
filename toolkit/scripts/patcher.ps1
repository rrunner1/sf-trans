. ""$PSScriptRoot\config.ps1""
# Patches subtitle sequence records inside unpacked IoStore chunks.
# Record layout in a chunk's data region (starts at headerSize+4):
#   [u32 nsLen][ns + null][u32 keyLen][key + null][u32 valLen][val + null]
# Lengths INCLUDE the null terminator. A negative valLen means UTF-16 (chars incl. null).
# Only the value bytes are replaced; the export's cooked_serial_size (u64 at emap+8,
# low 4 bytes used) is rewritten to newLen - (headerSize+4).
param([string]$Work)

$tsv = "$SfData\sf_seq_nl.tsv"
$rows = Import-Csv $tsv -Delimiter "`t" -Header ns,key,val
$map = @{}
foreach($r in $rows){ $map[$r.key] = ($r.val -replace '\\n',[char]10) }

$lat = [System.Text.Encoding]::GetEncoding(28591)
$rx  = [regex]'SEQ_[A-Za-z0-9_]*?_Line_\d+'

$assets=0; $vals=0; $wide=0; $fixed=0; $nosize=0; $skippedHdr=0

foreach($f in (Get-ChildItem "$Work\chunks" -File)){
  $b=[System.IO.File]::ReadAllBytes($f.FullName)
  if($b.Length -lt 64){ continue }
  $hdr=[BitConverter]::ToUInt32($b,4); $emap=[BitConverter]::ToUInt32($b,32)
  if($emap+16 -gt $b.Length -or $hdr+4 -ge $b.Length -or $emap -ge $hdr){ continue }
  $ds=[int]$hdr+4
  $s=$lat.GetString($b,$ds,$b.Length-$ds)
  if(-not $s.Contains("_Line_")){ continue }

  $hits=New-Object System.Collections.Generic.List[object]
  foreach($m in $rx.Matches($s)){
    $key=$m.Value
    if(-not $map.ContainsKey($key)){ continue }
    $kp=$ds+$m.Index; $kl=$key.Length
    if($kp -lt 4){ continue }
    if([BitConverter]::ToUInt32($b,$kp-4) -ne [uint32]($kl+1)){ continue }
    if($b[$kp+$kl] -ne 0){ continue }
    $vlp=$kp+$kl+1
    if($vlp+4 -gt $b.Length){ continue }
    $vlu=[uint64][BitConverter]::ToUInt32($b,$vlp)
    if($vlu -gt 0x7FFFFFFF){
      $nch=[int](0x100000000 - $vlu)
      $blen=$nch*2
      if($nch -lt 2){ continue }
      if(($vlp+4+$blen) -gt $b.Length){ continue }
      if($b[$vlp+4+$blen-1] -ne 0 -or $b[$vlp+4+$blen-2] -ne 0){ continue }
      $hits.Add([pscustomobject]@{pos=$vlp; len=$blen; key=$key; wide=$true})
    } else {
      $vl=[int]$vlu
      if($vl -lt 1){ continue }
      if(($vlp+4+$vl) -gt $b.Length){ continue }
      if($b[$vlp+4+$vl-1] -ne 0){ continue }
      $hits.Add([pscustomobject]@{pos=$vlp; len=$vl; key=$key; wide=$false})
    }
  }
  if($hits.Count -eq 0){ continue }
  $hits = $hits | Sort-Object pos

  $out=New-Object System.Collections.Generic.List[byte]
  $prev=0
  foreach($t in $hits){
    $val=$map[$t.key]
    if($prev -gt $t.pos){ continue }
    for($k2=$prev;$k2 -lt $t.pos;$k2++){ $out.Add($b[$k2]) }
    if($t.wide){
      $vb=[System.Text.Encoding]::Unicode.GetBytes($val)          # UTF-16LE, no null
      $lb=[BitConverter]::GetBytes([int](-($vb.Length/2 + 1)))    # negative char count
      foreach($x in $lb){ $out.Add($x) }
      foreach($x in $vb){ $out.Add($x) }
      $out.Add([byte]0); $out.Add([byte]0)
      $wide++
    } else {
      $vb=[System.Text.Encoding]::UTF8.GetBytes($val)
      $lb=[BitConverter]::GetBytes([uint32]($vb.Length+1))
      foreach($x in $lb){ $out.Add($x) }
      foreach($x in $vb){ $out.Add($x) }
      $out.Add([byte]0)
    }
    $prev=$t.pos+4+$t.len
    $vals++
  }
  for($k2=$prev;$k2 -lt $b.Length;$k2++){ $out.Add($b[$k2]) }
  $nb=[byte[]]$out
  $assets++
  if([BitConverter]::ToUInt64($b,[int]$emap+8) -eq [uint64]($b.Length-$ds)){
    $gb=[BitConverter]::GetBytes([uint32]($nb.Length-$ds))
    for($k2=0;$k2 -lt 4;$k2++){ $nb[[int]$emap+8+$k2]=$gb[$k2] }
    $fixed++
  } else {
    $nosize++
    Write-Host ("NO-SIZE-MATCH "+$f.Name+" sizeField="+[BitConverter]::ToUInt64($b,[int]$emap+8)+" expect="+($b.Length-$ds))
  }
  [System.IO.File]::WriteAllBytes($f.FullName,$nb)
}
Write-Host ("$Work assets=$assets values=$vals wideVals=$wide sizeFixed=$fixed noSizeField=$nosize")
