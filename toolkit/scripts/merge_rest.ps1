. ""$PSScriptRoot\config.ps1""
$ErrorActionPreference='Stop'
$dir="$SfData\sfloc\out\restbatches"
$enc=New-Object System.Text.UTF8Encoding($false)
$srcVals=[System.IO.File]::ReadAllLines("$SfData\sf_rest_values_en.txt",$enc)
$map=New-Object 'System.Collections.Generic.Dictionary[string,string]'
$bad=0
Get-ChildItem $dir -Filter 'vn_*.tsv' | Sort-Object Name | ForEach-Object {
  $lines=[System.IO.File]::ReadAllLines($_.FullName,$enc)
  foreach($l in $lines){
    $i=$l.IndexOf("`t"); if($l -eq '' ){ continue }
    if($i -lt 0){ Write-Host "NOFIELD $($_.Name): $l"; $bad++; continue }
    $idx=[int]$l.Substring(0,$i)
    $val=$l.Substring($i+1)
    if($idx -lt 0 -or $idx -ge $srcVals.Count){ Write-Host "IDXOOB $idx"; $bad++; continue }
    $key=$srcVals[$idx]
    if($map.ContainsKey($key)){
      if($map[$key] -ne $val){ Write-Host "CONFLICT for [$key]: '$($map[$key])' vs '$val'"; $bad++ }
    } else { $map[$key]=$val }
  }
}
Write-Host "distinct source values=$($srcVals.Count) mapped=$($map.Count) problems=$bad"
$missing=@(); $same=0
foreach($v in $srcVals){
  if($v -eq '' -or $v -eq '[]' -or $v -eq '\n'){ continue }
  if(-not $map.ContainsKey($v)){ $missing+=$v }
  elseif($map[$v] -eq $v){ $same++ }
}
Write-Host "missing=$($missing.Count) identical-to-english=$same"
if($missing.Count -gt 0){ $missing | Select-Object -First 20 | ForEach-Object { Write-Host "MISS: $_" } }
# backslash-n count check
$nlbad=0
foreach($k in $map.Keys){
  $a=([regex]::Matches($k,'\\n')).Count; $b=([regex]::Matches($map[$k],'\\n')).Count
  if($a -ne $b){ $nlbad++; if($nlbad -le 10){ Write-Host "NLMISMATCH ($a vs $b): $k" } }
}
Write-Host "backslash-n mismatches=$nlbad"
# save map
$out=New-Object System.IO.StreamWriter("$SfData\sf_rest_vmap.tsv",$false,$enc)
foreach($k in $srcVals){ if($map.ContainsKey($k)){ $out.WriteLine($k+"`t"+$map[$k]) } }
$out.Close()
Write-Host 'vmap written'
