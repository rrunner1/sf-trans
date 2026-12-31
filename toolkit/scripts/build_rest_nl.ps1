. ""$PSScriptRoot\config.ps1""
$ErrorActionPreference='Stop'
$enc=New-Object System.Text.UTF8Encoding($false)
# value -> dutch map
$vm=@{}
foreach($l in [System.IO.File]::ReadAllLines("$SfData\sf_rest_vmap.tsv",$enc)){
  $i=$l.IndexOf("`t"); if($i -lt 0){continue}
  $vm[$l.Substring(0,$i)]=$l.Substring($i+1)
}
$rows=[System.IO.File]::ReadAllLines("$SfData\sf_rest_en.tsv",$enc)
$out=New-Object System.IO.StreamWriter("$SfData\sf_rest_nl.tsv",$false,$enc)
$n=0;$same=0;$nottr=0
$groups=@{}
foreach($l in $rows){
  $p=$l -split "`t"; $ns=$p[0]; $key=$p[1]; $val=(($p[2..($p.Count-1)]) -join "`t")
  if($vm.ContainsKey($val)){ $nl=$vm[$val] } else { $nl=$val; $nottr++ }
  if($nl -eq $val){ $same++ }
  $g = if($ns -like 'SEQ_*'){'SEQ'} elseif($ns -like 'VO_*'){'VO'} else{'OTH'}
  if(-not $groups.ContainsKey($g)){$groups[$g]=@{rows=0;changed=0}}
  $groups[$g].rows++
  if($nl -ne $val){ $groups[$g].changed++ }
  $out.WriteLine(($ns,$key,$nl) -join "`t")
  $n++
}
$out.Close()
Write-Host "rows=$n untranslated(no map entry)=$nottr identical=$same"
foreach($k in $groups.Keys){ Write-Host ("{0}: rows={1} changed={2}" -f $k,$groups[$k].rows,$groups[$k].changed) }

# combined map file: SEQ (already installed) + rest
$all=New-Object System.IO.StreamWriter("$SfData\sf_all_nl.tsv",$false,$enc)
foreach($f in "$SfData\sf_seq_nl.tsv","$SfData\sf_rest_nl.tsv"){
  foreach($l in [System.IO.File]::ReadAllLines($f,$enc)){ $all.WriteLine($l) }
}
$all.Close()
Write-Host ("combined lines=" + ([System.IO.File]::ReadAllLines("$SfData\sf_all_nl.tsv",$enc)).Count)
