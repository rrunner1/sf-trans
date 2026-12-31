# Process containers 8 then 0..7 sequentially with the all-keys patcher.
foreach($n in 8,0,1,2,3,4,5,6,7){
  Write-Host "===== container $n ====="
  & "$PSScriptRoot\do_container_all.ps1" -N $n
}
