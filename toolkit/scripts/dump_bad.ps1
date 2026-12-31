# Dump records that are neither the Dutch nor the English expected value.
param([string]$Work,[int]$Max=25)
. "$PSScriptRoot\config.ps1"
$rows = Import-Csv (Join-Path $SfData 'sf_all_nl.tsv') -Delimiter "`t" -Header ns,key,val
$rowsEn = Import-Csv (Join-Path $SfData 'sf_all_en.tsv') -Delimiter "`t" -Header ns,key,val
$map=@{}; foreach($r in $rows){ $map[$r.key]=($r.val -replace '\\n',[char]10) }
$enMap=@{}; foreach($r in $rowsEn){ if(-not $enMap.ContainsKey($r.key)){ $enMap[$r.key]=($r.val -replace '\\n',[char]10) } }
$lat=[System.Text.Encoding]::GetEncoding(28591)
$n=0
foreach($f in (Get-ChildItem "$Work\chunks" -File)){
  $b=[System.IO.File]::ReadAllBytes($f.FullName)
  if($b.Length -lt 64){ continue }
  $hdr=[BitConverter]::ToUInt32($b,4); $emap=[BitConverter]::ToUInt32($b,32)
  if($emap+16 -gt $b.Length -or $hdr+4 -ge $b.Length -or $emap -ge $hdr){ continue }
  $ds=[int]$hdr+4
  $max=$b.Length-4
  for($p=$ds; $p -le $max; $p++){
    $sl=[BitConverter]::ToUInt32($b,$p)
    if($sl -lt 5 -or $sl -gt 201){ continue }
    $kl=[int]$sl-1; $nullPos=$p+4+$kl
    if($nullPos -ge $b.Length -or $b[$nullPos] -ne 0){ continue }
    $key=$lat.GetString($b,$p+4,$kl)
    if(-not $map.ContainsKey($key)){ continue }
    $vlp=$nullPos+1
    if($vlp+4 -gt $b.Length){ continue }
    $vlu=[uint64][BitConverter]::ToUInt32($b,$vlp)
    if($vlu -gt 0x7FFFFFFF){
      $nch=[int](0x100000000-$vlu); $blen=$nch*2
      if($nch -lt 2 -or ($vlp+4+$blen) -gt $b.Length -or $b[$vlp+4+$blen-1] -ne 0 -or $b[$vlp+4+$blen-2] -ne 0){ continue }
      $val=[System.Text.Encoding]::Unicode.GetString($b,$vlp+4,$blen-2); $p=$vlp+3
    } else {
      $vl=[int]$vlu
      if($vl -lt 1 -or ($vlp+4+$vl) -gt $b.Length -or $b[$vlp+4+$vl-1] -ne 0){ continue }
      $val=[System.Text.Encoding]::UTF8.GetString($b,$vlp+4,$vl-1); $p=$vlp+3
    }
    if($val -eq $map[$key]){ continue }
    if($enMap.ContainsKey($key) -and $val -eq $enMap[$key]){ continue }
    $n++
    if($n -le $Max){
      Write-Host ("{0} key={1}`n   cur=<{2}>`n   expNL=<{3}>`n   expEN=<{4}>" -f $f.Name,$key,$val,$map[$key],$enMap[$key])
    }
  }
}
Write-Host "total mismatched: $n"
