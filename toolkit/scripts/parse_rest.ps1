. ""$PSScriptRoot\config.ps1""
# Parse sf_en.tsv robustly: values may contain real newlines, so any physical
# line without 2 tabs is a continuation of the previous row's value.
$ErrorActionPreference = 'Stop'
$src = "$SfData\sf_en.tsv"
$rows = New-Object System.Collections.Generic.List[object]
$cur = $null
$cont = 0
foreach ($line in [System.IO.File]::ReadLines($src, [System.Text.Encoding]::UTF8)) {
    $p = $line -split "`t"
    if ($p.Count -ge 3) {
        if ($cur) { $rows.Add($cur) }
        $cur = [pscustomobject]@{ ns = $p[0]; key = $p[1]; val = (($p[2..($p.Count-1)]) -join "`t") }
    }
    elseif ($cur) {
        $cont++
        # re-join a value that was split by a real newline, using the same
        # literal \n marker the rest of the dataset uses
        $cur.val = $cur.val + '\n' + $line
    }
}
if ($cur) { $rows.Add($cur) }
Write-Host "logical rows = $($rows.Count)  continuation lines = $cont"

$enc = New-Object System.Text.UTF8Encoding($false)
# non-SEQ rows only (SEQ is already installed)
$rest = $rows | Where-Object { $_.ns -notlike 'SEQ_*' }
Write-Host "non-SEQ rows = $($rest.Count)"
$seq  = $rows | Where-Object { $_.ns -like 'SEQ_*' }
Write-Host "SEQ rows = $($seq.Count)"

$sw = New-Object System.IO.StreamWriter("$SfData\sf_rest_en.tsv", $false, $enc)
foreach ($r in $rest) { $sw.WriteLine(($r.ns, $r.key, $r.val) -join "`t") }
$sw.Close()

# distinct values, with the marker/no-text ones excluded from translation
$distinct = @{}
foreach ($r in $rest) {
    $v = $r.val
    if ($v -eq '' -or $v -eq '[]' -or $v -eq '\n') { continue }
    if (-not $distinct.ContainsKey($v)) { $distinct[$v] = 1 }
}
Write-Host "distinct translatable values = $($distinct.Count)"
$dl = New-Object System.IO.StreamWriter("$SfData\sf_rest_values_en.txt", $false, $enc)
foreach ($k in $distinct.Keys) { $dl.WriteLine($k) }
$dl.Close()
