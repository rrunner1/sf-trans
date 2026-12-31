. ""$PSScriptRoot\config.ps1""
# Verifies patched chunks: every TSV key record must hold the exact TSV value
# and the export cooked_serial_size must equal len - (headerSize + 4).
param([string]$Work)

$rows = Import-Csv "$SfData\sf_seq_nl.tsv" -Delimiter "`t" -Header ns,key,val
$map=@{}; foreach($r in $rows){ $map[$r.key]=($r.val -replace '\\n',[char]10) }
$lat=[System.Text.Encoding]::GetEncoding(28591)
$rx=[regex]'SEQ_[A-Za-z0-9_]*?_Line_\d+'
$ok=0; $bad=0; $sizeBad=0; $sizeOk=0; $badChunks=@()
foreach($f in (Get-ChildItem "$Work\chunks" -File)){
  $b=[System.IO.File]::ReadAllBytes($f.FullName)
  if($b.Length -lt 64){ continue }
  $hdr=[BitConverter]::ToUInt32($b,4); $emap=[BitConverter]::ToUInt32($b,32)
  if($emap+16 -gt $b.Length -or $hdr+4 -ge $b.Length -or $emap -ge $hdr){ continue }
  $ds=[int]$hdr+4
  $s=$lat.GetString($b,$ds,$b.Length-$ds)
  if(-not $s.Contains("_Line_")){ continue }
  $chunkBad=0
  foreach($m in $rx.Matches($s)){
    $key=$m.Value; $kp=$ds+$m.Index; $kl=$key.Length
    if(-not $map.ContainsKey($key)){ continue }
    if($kp -lt 4 -or [BitConverter]::ToUInt32($b,$kp-4) -ne [uint32]($kl+1) -or $b[$kp+$kl] -ne 0){ $bad++; $chunkBad++; continue }
    $vlp=$kp+$kl+1
    if($vlp+4 -gt $b.Length){ $bad++; $chunkBad++; continue }
    $vlu=[uint64][BitConverter]::ToUInt32($b,$vlp)
    $val=$null
    if($vlu -gt 0x7FFFFFFF){
      $nch=[int](0x100000000-$vlu); $blen=$nch*2
      if($nch -lt 2 -or ($vlp+4+$blen) -gt $b.Length -or $b[$vlp+4+$blen-1] -ne 0 -or $b[$vlp+4+$blen-2] -ne 0){ $bad++; $chunkBad++; continue }
      $val=[System.Text.Encoding]::Unicode.GetString($b,$vlp+4,$blen-2)
    } else {
      $vl=[int]$vlu
      if($vl -lt 1 -or ($vlp+4+$vl) -gt $b.Length -or $b[$vlp+4+$vl-1] -ne 0){ $bad++; $chunkBad++; continue }
      $val=[System.Text.Encoding]::UTF8.GetString($b,$vlp+4,$vl-1)
    }
    if($val -eq $map[$key]){ $ok++ } else { $bad++; $chunkBad++ }
  }
  if([BitConverter]::ToUInt64($b,[int]$emap+8) -eq [uint64]($b.Length-$ds)){ $sizeOk++ } else { $sizeBad++; $chunkBad++; $badChunks+=$f.Name }
  if($chunkBad -gt 0){ Write-Host ("BADCHUNK "+$f.Name) }
}
Write-Host ("$Work valuesOk=$ok valuesBad=$bad sizeOkChunks=$sizeOk sizeBadChunks=$sizeBad")
