# Generalized patcher: patches every record whose key is in the combined TSV
# (SEQ_ sequence lines + VO_ voice-over + other UI/credits strings).
# Format-driven scan instead of a key regex: at every byte position try to read a
# u32 key length, validate the key bytes and the null terminator, then look the
# key up in the map. Record: [u32 nsLen][ns+null][u32 keyLen][key+null][u32 valLen][val+null]
param([string]$Work, [switch]$DryRun)

. "$PSScriptRoot\config.ps1"
$tsv = Join-Path $SfData 'sf_all_nl.tsv'
$en  = Join-Path $SfData 'sf_all_en.tsv'
# Import-Csv would strip quote characters that are part of the actual text, so
# parse the tab-separated rows by hand (ns \t key \t value, one row per line).
function Get-Rows($path){
  foreach($line in [System.IO.File]::ReadAllLines($path,[System.Text.Encoding]::UTF8)){
    $i1=$line.IndexOf("`t"); if($i1 -lt 0){ continue }
    $i2=$line.IndexOf("`t",$i1+1); if($i2 -lt 0){ continue }
    [pscustomobject]@{ ns=$line.Substring(0,$i1); key=$line.Substring($i1+1,$i2-$i1-1); val=$line.Substring($i2+1) }
  }
}
$rows = Get-Rows $tsv
# Some keys (e.g. "None", or long/short keyboard labels) appear under several
# namespaces with different text, so resolution prefers namespace+key and only
# falls back to a bare key when that key is unambiguous.
$nsMap=@{}; $map=@{}; $ambiguous=@{}; $conflict=0
foreach($r in $rows){
  $v = $r.val -replace '\\n',[char]10
  $nk = $r.ns + [char]0 + $r.key
  if(-not $nsMap.ContainsKey($nk)){ $nsMap[$nk]=$v }
  if($map.ContainsKey($r.key)){ if($map[$r.key] -ne $v){ $ambiguous[$r.key]=$true; $conflict++ } } else { $map[$r.key]=$v }
}
if($conflict -gt 0){ Write-Host "NOTE: $conflict rows have keys that are ambiguous without a namespace ($($ambiguous.Count) keys)" }
# English source values: a record is only rewritten when its current value matches
# this exactly, which rules out name-table look-alikes and keeps the run idempotent.
$emap2=@{}; $enNs=@{}
foreach($r in (Get-Rows $en)){
  $v = $r.val -replace '\\n',[char]10
  $nk = $r.ns + [char]0 + $r.key
  if(-not $enNs.ContainsKey($nk)){ $enNs[$nk]=$v }
  if(-not $emap2.ContainsKey($r.key)){ $emap2[$r.key]=$v }
}
function Get-Nl($ns,$key){
  $nk=$ns+[char]0+$key
  if($nsMap.ContainsKey($nk)){ return $nsMap[$nk] }
  if($ambiguous.ContainsKey($key)){ return $null }
  if($map.ContainsKey($key)){ return $map[$key] }
  return $null
}
function Test-Val($cur,$ns,$key){
  $nk=$ns+[char]0+$key
  if($enNs.ContainsKey($nk)){ return ($cur -eq $enNs[$nk]) }
  if($ambiguous.ContainsKey($key)){ return $false }
  if($emap2.ContainsKey($key)){ return ($cur -eq $emap2[$key]) }
  return $false
}
function Get-Ns($b,$p,$ds){
  # walk back over the namespace field: [u32 nsLen][ns+null] ends at p-1
  if($p-1 -lt $ds -or $b[$p-1] -ne 0){ return '' }
  for($L=1; $L -le 250; $L++){
    $q=$p-1-$L
    if($q -lt $ds){ break }
    $sl2=[BitConverter]::ToUInt32($b,$q)
    if($sl2 -ne [uint32]($L+1)){ continue }
    $okc=$true
    for($k=$q+4;$k -lt $q+4+$L-1;$k++){ $c=$b[$k]; if(-not (($c -ge 48 -and $c -le 57) -or ($c -ge 65 -and $c -le 90) -or ($c -ge 97 -and $c -le 122) -or $c -eq 95)){$okc=$false;break} }
    if(-not $okc){ continue }
    return $lat.GetString($b,$q+4,$L-1)
  }
  return ''
}

$lat=[System.Text.Encoding]::GetEncoding(28591)
$assets=0; $vals=0; $wide=0; $fixed=0; $nosize=0
$skippedChunks=New-Object System.Collections.Generic.List[object]
$byGroup=@{}

foreach($f in (Get-ChildItem "$Work\chunks" -File)){
  $b=[System.IO.File]::ReadAllBytes($f.FullName)
  if($b.Length -lt 64){ continue }
  $hdr=[BitConverter]::ToUInt32($b,4); $emap=[BitConverter]::ToUInt32($b,32)
  if($emap+16 -gt $b.Length -or $hdr+4 -ge $b.Length -or $emap -ge $hdr){ continue }
  $ds=[int]$hdr+4

  $hits=New-Object System.Collections.Generic.List[object]
  $max=$b.Length-4
  for($p=$ds; $p -le $max; $p++){
    $sl=[BitConverter]::ToUInt32($b,$p)          # stored length INCLUDES the null
    if($sl -lt 5 -or $sl -gt 201){ continue }
    $kl=[int]$sl-1
    $nullPos=$p+4+$kl
    if($nullPos -ge $b.Length){ continue }
    if($b[$nullPos] -ne 0){ continue }
    $ok=$true
    for($k=$p+4;$k -lt $nullPos;$k++){
      $c=$b[$k]
      if(-not (($c -ge 48 -and $c -le 57) -or ($c -ge 65 -and $c -le 90) -or ($c -ge 97 -and $c -le 122) -or $c -eq 95 -or $c -eq 45 -or $c -eq 46)){ $ok=$false; break }
    }
    if(-not $ok){ continue }
    $key=$lat.GetString($b,$p+4,$kl)
    if(-not ($map.ContainsKey($key) -or $ambiguous.ContainsKey($key))){ continue }
    $ns=Get-Ns $b $p $ds
    $nlv=Get-Nl $ns $key
    if($null -eq $nlv){ continue }
    $vlp=$nullPos+1
    if($vlp+4 -gt $b.Length){ continue }
    $vlu=[uint64][BitConverter]::ToUInt32($b,$vlp)
    if($vlu -gt 0x7FFFFFFF){
      $nch=[int](0x100000000-$vlu); $blen=$nch*2
      if($nch -lt 2 -or ($vlp+4+$blen) -gt $b.Length -or $b[$vlp+4+$blen-1] -ne 0 -or $b[$vlp+4+$blen-2] -ne 0){ continue }
      $cur=[System.Text.Encoding]::Unicode.GetString($b,$vlp+4,$blen-2)
      if(-not (Test-Val $cur $ns $key)){ continue }
      $hits.Add([pscustomobject]@{pos=$vlp; len=$blen; key=$key; nl=$nlv; wide=$true})
      $p=$vlp+3
    } else {
      $vl=[int]$vlu
      if($vl -lt 1 -or ($vlp+4+$vl) -gt $b.Length -or $b[$vlp+4+$vl-1] -ne 0){ continue }
      $cur=[System.Text.Encoding]::UTF8.GetString($b,$vlp+4,$vl-1)
      if(-not (Test-Val $cur $ns $key)){ continue }
      $hits.Add([pscustomobject]@{pos=$vlp; len=$vl; key=$key; nl=$nlv; wide=$false})
      $p=$vlp+3
    }
  }
  if($hits.Count -eq 0){ continue }

  if([BitConverter]::ToUInt64($b,[int]$emap+8) -ne [uint64]($b.Length-$ds)){
    # multi-export package: its cooked_serial_size is not at emap+8, and shifting
    # bytes here would leave stale serial offsets for the other exports -> refuse.
    $skippedChunks.Add([pscustomobject]@{chunk=$f.Name; hits=$hits.Count; len=$b.Length})
    continue
  }

  $out=New-Object System.Collections.Generic.List[byte]
  $prev=0
  foreach($t in $hits){
    $val=$t.nl
    if($prev -gt $t.pos){ continue }
    for($k2=$prev;$k2 -lt $t.pos;$k2++){ $out.Add($b[$k2]) }
    if($t.wide){
      $vb=[System.Text.Encoding]::Unicode.GetBytes($val)
      $lb=[BitConverter]::GetBytes([int](-($vb.Length/2+1)))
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
    $g = if($t.key -like 'SEQ_*'){'SEQ'} elseif($t.key -like 'VO_*'){'VO'} else{'OTH'}
    if(-not $byGroup.ContainsKey($g)){$byGroup[$g]=0}
    $byGroup[$g]++
  }
  for($k2=$prev;$k2 -lt $b.Length;$k2++){ $out.Add($b[$k2]) }
  $nb=[byte[]]$out
  $gb=[BitConverter]::GetBytes([uint32]($nb.Length-$ds))
  for($k2=0;$k2 -lt 4;$k2++){ $nb[[int]$emap+8+$k2]=$gb[$k2] }
  $fixed++
  $assets++
  if(-not $DryRun){ [System.IO.File]::WriteAllBytes($f.FullName,$nb) }
}
foreach($sc in $skippedChunks){ Write-Host ("SKIP-MULTIEXPORT "+$sc.chunk+" hits="+$sc.hits+" len="+$sc.len) }
$gsum = ($byGroup.Keys | Sort-Object | ForEach-Object { "$_=$($byGroup[$_])" }) -join ' '
Write-Host ("$Work assets=$assets values=$vals wideVals=$wide sizeFixed=$fixed skippedMultiExport=$($skippedChunks.Count) groups: $gsum")
