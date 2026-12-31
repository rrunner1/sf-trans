. ""$PSScriptRoot\config.ps1""
$ErrorActionPreference='Stop'
$src="$SfData\sf_rest_values_en.txt"
$dir="$SfData\sfloc\out\restbatches"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$vals=[System.IO.File]::ReadAllLines($src,[System.Text.Encoding]::UTF8)
$size=400
$enc=New-Object System.Text.UTF8Encoding($false)
$n=0
for($i=0;$i -lt $vals.Count;$i+=$size){
  $end=[Math]::Min($i+$size,$vals.Count)-1
  $f=Join-Path $dir ('vb_{0:D2}.tsv' -f $n)
  $sw=New-Object System.IO.StreamWriter($f,$false,$enc)
  for($j=$i;$j -le $end;$j++){ $sw.WriteLine(('{0}' -f $j) + "`t" + $vals[$j]) }
  $sw.Close()
  Write-Host "$f lines=$($end-$i+1) idx=$i..$end"
  $n++
}
Write-Host "total values=$($vals.Count) batches=$n"
