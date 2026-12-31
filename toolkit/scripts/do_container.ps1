. ""$PSScriptRoot\config.ps1""
# One-container pipeline: unpack -> patch -> verify -> pack -> verify -> install
param([int]$N)
$retoc="$SfRetoc"
$ws="$SfWork\containers"
$pk="$SfPaks"
$name="pakchunk$N-Windows"
$work="$ws\w$N"
$packdir="$ws\w${N}pack"

if(Get-Process SplitFiction -ErrorAction SilentlyContinue){ Write-Host "ABORT: game running"; exit 1 }
if(Test-Path $work){ Remove-Item $work -Recurse -Force }
if(Test-Path $packdir){ Remove-Item $packdir -Recurse -Force }

& $retoc unpack-raw "$ws\backup$N\$name.utoc" $work 2>&1 | Select-Object -Last 1
& "$PSScriptRoot\patcher.ps1" -Work $work 2>&1 | Select-Object -Last 4
& "$PSScriptRoot\verify.ps1"  -Work $work 2>&1 | Select-Object -Last 4
New-Item -ItemType Directory -Path $packdir | Out-Null
& $retoc pack-raw $work "$packdir\$name.utoc" 2>&1 | Select-Object -Last 2
& $retoc verify "$packdir\$name.utoc" 2>&1 | Select-Object -Last 2
if(Get-Process SplitFiction -ErrorAction SilentlyContinue){ Write-Host "ABORT: game running before install"; exit 1 }
Copy-Item "$packdir\$name.utoc"  "$pk\$name.utoc"  -Force
Copy-Item "$packdir\$name.ucas" "$pk\$name.ucas" -Force
Write-Host "INSTALLED chunk$N"
Get-ChildItem "$pk\$name.u*" | Select-Object Name,Length | Format-Table
Remove-Item $work,$packdir -Recurse -Force
Get-PSDrive C | ForEach-Object { Write-Host ("free GB: "+[math]::Round($_.Free/1GB,1)) }
