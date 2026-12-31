# Verifies patched chunks against the combined TSV: each key record must hold the
# exact TSV value, and the export cooked_serial_size must equal len - (headerSize+4).
param([string]$Work)
. "$PSScriptRoot\config.ps1"
function Get-Rows($path){
  foreach($line in [System.IO.File]::ReadAllLines($path,[System.Text.Encoding]::UTF8)){
    $i1=$line.IndexOf("`t"); if($i1 -lt 0){ continue }
    $i2=$line.IndexOf("`t",$i1+1); if($i2 -lt 0){ continue }
    [pscustomobject]@{ ns=$line.Substring(0,$i1); key=$line.Substring($i1+1,$i2-$i1-1); val=$line.Substring($i2+1) }
  }
}
$rows = Get-Rows (Join-Path $SfData 'sf_all_nl.tsv')
$map=@{}; foreach($r in $rows){ $map[$r.key]=($r.val -replace '\\n',[char]10) }
$rowsEn = Get-Rows (Join-Path $SfData 'sf_all_en.tsv')
$enMap=@{}; foreach($r in $rowsEn){ if(-not $enMap.ContainsKey($r.key)){ $enMap[$r.key]=($r.val -replace '\\n',[char]10) } }
$lat=[System.Text.Encoding]::GetEncoding(28591)
$ok=0;$bad=0;$unpatched=0;$sizeOk=0;$sizeBad=0;$g=@{}
foreach($f in (Get-ChildItem "$Work\chunks" -File)){
  $b=[System.IO.File]::ReadAllBytes($f.FullName)
  if($b.Length -lt 64){ continue }
  $hdr=[BitConverter]::ToUInt32($b,4); $emap=[BitConverter]::ToUInt32($b,32)
  if($emap+16 -gt $b.Length -or $hdr+4 -ge $b.Length -or $emap -ge $hdr){ continue }
  $ds=[int]$hdr+4
  $chunkBad=0; $found=0; $patchedFound=0
  $max=$b.Length-4
  for($p=$ds; $p -le $max; $p++){
    $sl=[BitConverter]::ToUInt32($b,$p)          # stored length INCLUDES the null
    if($sl -lt 5 -or $sl -gt 201){ continue }
    $kl=[int]$sl-1
    $nullPos=$p+4+$kl
    if($nullPos -ge $b.Length -or $b[$nullPos] -ne 0){ continue }
    $key=$lat.GetString($b,$p+4,$kl)
    if(-not $map.ContainsKey($key)){ continue }
    $okchars=$true
    for($k=$p+4;$k -lt $nullPos;$k++){ $c=$b[$k]; if(-not (($c -ge 48 -and $c -le 57) -or ($c -ge 65 -and $c -le 90) -or ($c -ge 97 -and $c -le 122) -or $c -eq 95 -or $c -eq 45 -or $c -eq 46)){$okchars=$false;break} }
    if(-not $okchars){ continue }
    $vlp=$nullPos+1
    if($vlp+4 -gt $b.Length){ continue }
    $vlu=[uint64][BitConverter]::ToUInt32($b,$vlp)
    $val=$null
    if($vlu -gt 0x7FFFFFFF){
      $nch=[int](0x100000000-$vlu); $blen=$nch*2
      if($nch -lt 2 -or ($vlp+4+$blen) -gt $b.Length -or $b[$vlp+4+$blen-1] -ne 0 -or $b[$vlp+4+$blen-2] -ne 0){ continue }
      $val=[System.Text.Encoding]::Unicode.GetString($b,$vlp+4,$blen-2)
      $p=$vlp+3
    } else {
      $vl=[int]$vlu
      if($vl -lt 1 -or ($vlp+4+$vl) -gt $b.Length -or $b[$vlp+4+$vl-1] -ne 0){ continue }
      $val=[System.Text.Encoding]::UTF8.GetString($b,$vlp+4,$vl-1)
      $p=$vlp+3
    }
    # name-map style records hold an identifier, not display text: skip them
    if($val -match '^[A-Za-z0-9_.\-]+$' -and $val -notmatch ' '){ continue }
    $found++
    $isNl = ($val -eq $map[$key])
    $isEn = ($enMap.ContainsKey($key) -and $val -eq $enMap[$key])
    if($isNl){ $ok++; $patchedFound++ } elseif($isEn){ $unpatched++ } else { $bad++; $chunkBad++ }
    $grp = if($key -like 'SEQ_*'){'SEQ'} elseif($key -like 'VO_*'){'VO'} else{'OTH'}
    if(-not $g.ContainsKey($grp)){$g[$grp]=@{ok=0;bad=0;en=0}}
    if($isNl){$g[$grp].ok++}elseif($isEn){$g[$grp].en++}else{$g[$grp].bad++}
  }
  if($patchedFound -gt 0){
    if([BitConverter]::ToUInt64($b,[int]$emap+8) -eq [uint64]($b.Length-$ds)){ $sizeOk++ } else { $sizeBad++; $chunkBad++; Write-Host ("BADSIZE "+$f.Name+" got="+[BitConverter]::ToUInt64($b,[int]$emap+8)+" expect="+($b.Length-$ds)) }
  }
}
foreach($k in $g.Keys){ Write-Host ("{0}: nl={1} stillEnglish={2} bad={3}" -f $k,$g[$k].ok,$g[$k].en,$g[$k].bad) }
Write-Host ("$Work valuesNl=$ok valuesStillEnglish=$unpatched valuesBad=$bad sizeOkChunks=$sizeOk sizeBadChunks=$sizeBad")
