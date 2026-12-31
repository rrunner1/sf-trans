# Patches the subtitle text records inside a Zen package chunk.
# Layout per entry: [u32 len][namespace string + null][u32 len][key string + null][u32 len][value string + null]
# Values are replaced with the Dutch text from the TSV; lengths are rewritten.
param(
    [string]$ChunkFile,
    [string]$TsvFile,
    [string]$OutFile
)

$rows = Import-Csv $TsvFile -Delimiter "`t" -Header ns, key, val
$map = @{}
foreach ($r in $rows) { $map[$r.key] = $r.val }

$b = [System.IO.File]::ReadAllBytes($ChunkFile)
$ascii = [System.Text.Encoding]::ASCII.GetString($b)

# Collect (valueRecordStart, key) pairs by walking the length-prefixed records.
$targets = @()
foreach ($r in $rows) {
    $nsBytes = [System.Text.Encoding]::UTF8.GetBytes($r.ns)
    $keyBytes = [System.Text.Encoding]::UTF8.GetBytes($r.key)
    $i = $ascii.IndexOf($r.ns)
    while ($i -ge 0) {
        # record start for namespace must be preceded by its length (len includes null)
        if ($i -ge 4 -and [BitConverter]::ToUInt32($b, $i - 4) -eq $nsBytes.Length + 1) {
            $keyStart = $i + $nsBytes.Length + 1
            if ($keyStart + 4 -le $b.Length -and [BitConverter]::ToUInt32($b, $keyStart - 4) -eq $keyBytes.Length + 1) {
                $valStart = $keyStart + $keyBytes.Length + 1
                if ($valStart + 4 -le $b.Length) {
                    $targets += [pscustomobject]@{ pos = $valStart; len = [BitConverter]::ToUInt32($b, $valStart - 4); key = $r.key }
                }
            }
        }
        $i = $ascii.IndexOf($r.ns, $i + 1)
    }
}

$targets = $targets | Sort-Object pos
"found $($targets.Count) value records"

$out = New-Object System.Collections.Generic.List[byte]
$prev = 0
foreach ($t in $targets) {
    $dutch = $map[$t.key]
    if (-not $dutch) { continue }
    $dbytes = [System.Text.Encoding]::UTF8.GetBytes($dutch)
    # bytes before the value record stay untouched
    for ($k = $prev; $k -lt $t.pos; $k++) { $out.Add($b[$k]) }
    $len = $dbytes.Length + 1
    foreach ($x in [BitConverter]::GetBytes([uint32]$len)) { $out.Add($x) }
    foreach ($x in $dbytes) { $out.Add($x) }
    $out.Add([byte]0)
    $prev = $t.pos + $t.len
}
for ($k = $prev; $k -lt $b.Length; $k++) { $out.Add($b[$k]) }

[System.IO.File]::WriteAllBytes($OutFile, [byte[]]$out)
"orig $($b.Length) bytes -> patched $($out.Count) bytes"
