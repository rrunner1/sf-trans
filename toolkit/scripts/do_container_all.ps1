# One-container pipeline with the generalized (all-keys) patcher.
param([int]$N, [switch]$DryRun, [switch]$NoInstall)
. "$PSScriptRoot\config.ps1"
$retoc=$SfRetoc
$ws="$SfWork\containers"          # work dirs; backups live in "$SfWork\backupN"
$pk=$SfPaks
$name="pakchunk$N-Windows"
$work="$ws\a$N"
$packdir="$ws\a${N}pack"

if(Get-Process SplitFiction -ErrorAction SilentlyContinue){ Write-Host "ABORT: game running"; exit 1 }
if(Test-Path $work){ Remove-Item $work -Recurse -Force }
if(Test-Path $packdir){ Remove-Item $packdir -Recurse -Force }

& $retoc unpack-raw "$ws\backup$N\$name.utoc" $work 2>&1 | Select-Object -Last 1
if(-not (Test-Path "$ws\backup$N")){ Write-Host "ABORT: no backup at $ws\backup$N - copy the original .utoc/.ucas there first (see README)"; exit 1 }
if($DryRun){
  & "$PSScriptRoot\patcher_all.ps1" -Work $work -DryRun 2>&1 | Select-Object -Last 3
  Remove-Item $work -Recurse -Force
  Write-Host "DRYRUN chunk$N done"
  exit 0
}
& "$PSScriptRoot\patcher_all.ps1" -Work $work 2>&1 | Select-Object -Last 4
& "$PSScriptRoot\verify_all.ps1"  -Work $work 2>&1 | Select-Object -Last 5
New-Item -ItemType Directory -Path $packdir | Out-Null
& $retoc pack-raw $work "$packdir\$name.utoc" 2>&1 | Select-Object -Last 2
& $retoc verify "$packdir\$name.utoc" 2>&1 | Select-Object -Last 2
if(-not $NoInstall){
  if(Get-Process SplitFiction -ErrorAction SilentlyContinue){ Write-Host "ABORT: game running before install"; exit 1 }
  Copy-Item "$packdir\$name.utoc"  "$pk\$name.utoc"  -Force
  Copy-Item "$packdir\$name.ucas" "$pk\$name.ucas" -Force
  Write-Host "INSTALLED chunk$N"
}
Remove-Item $work,$packdir -Recurse -Force
Get-PSDrive C | ForEach-Object { Write-Host ("free GB: "+[math]::Round($_.Free/1GB,1)) }
