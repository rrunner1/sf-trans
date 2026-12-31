# Split Fiction — Dutch subtitle/voice-over translation patch

Everything needed to rebuild and re-install the Dutch text for **Split Fiction**
(UE5, IoStore containers) from an untouched install.

Split Fiction ships **no `.locres` files**. All subtitle and voice-over text lives
inside `HazeSubtitleAsset` `.uasset` chunks in the game's IoStore containers
(`pakchunkN-Windows.utoc` / `.ucas`), as key/value string records. So the
translation is applied by patching those records in place and repacking the
containers — the usual `.pak` override / locres routes do **not** work for this
build (proven twice, see "Dead ends").

---

## Folder layout

```
toolkit/
  README.md               <- this file
  bin/retoc.exe           <- IoStore reader/writer (MIT, trumank/retoc) used to unpack/repack
  scripts/                <- the pipeline that does the work
    config.ps1            <- shared paths (toolkit/translations/game paks); override with SF_* env vars
    do_container_all.ps1  <- per-container pipeline (unpack -> patch -> verify -> pack -> install)
    run_all.ps1           <- loops the pipeline over containers 8,0..7
    patcher_all.ps1       <- the actual byte patcher (all keys, namespace aware)
    verify_all.ps1        <- verifies a patched container against the Dutch TSV
    dump_bad.ps1          <- diagnostic: dumps records that match neither EN nor NL
    patcher.ps1 / verify.ps1 / do_container.ps1 / patch_asset.ps1   <- earlier SEQ-only versions, kept for reference
    parse_rest.ps1        <- extract non-SEQ rows from the English dump
    make_rest_batches.ps1 <- split distinct values into translation batches
    merge_rest.ps1        <- merge batch translations back into a value map
    build_rest_nl.ps1     <- build the per-row Dutch TSV + combined sf_all_nl.tsv
  probes/                 <- early C# probes (locres writer, pak writer, oodle/zend readers)

translations/
  sf_all_nl.tsv   13,529 rows  ns <TAB> key <TAB> dutch        <- THE file the patcher uses
  sf_all_en.tsv   13,529 rows  ns <TAB> key <TAB> english      <- source text, used as safety gate
  sf_seq_nl.tsv / sf_seq_en.tsv   2,225 SEQ_* rows (cutscenes)
  sf_rest_nl.tsv / sf_rest_en.tsv 11,304 non-SEQ rows (VO_* + UI/credits)
  sf_en.tsv        full original English dump (13,529 logical rows, values may contain newlines)
  sf_rest_vmap.tsv english <TAB> dutch value map (9,011 distinct strings)
  restbatches/     vb_NN.tsv (english input) / vn_NN.tsv (dutch output), 23 batches of 400
  batches/         batch_NN.nl.tsv, the earlier SEQ_* translation batches
```

Row format everywhere: `namespace <TAB> key <TAB> value`. Real newlines inside a
value are stored as the two-character escape `\n`; the scripts turn them back into
newlines before writing.

---

## Prerequisites

1. **retoc** — `bin/retoc.exe` is the release build used here (v0.1.5, MIT,
   <https://github.com/trumank/retoc>). Rebuild with `cargo build --release` if preferred.
2. **`oo2core_9_win64.dll`** must sit next to `retoc.exe` — retoc needs it for Oodle
   compression. Copy it from any UE game on the machine (it came from Mass Effect LE here).
   It is **not** included in this folder because it is proprietary.
3. **PowerShell 7** (`pwsh`). Note: `pwsh` may not be on `PATH`; invoke scripts with
   a full path, e.g. `& 'C:\path\to\scripts\do_container_all.ps1' -N 0`.
4. Roughly **25 GB free disk** for one container's work copy at a time
   (containers are processed one by one and cleaned up afterwards).
5. **Paths.** `scripts/config.ps1` resolves everything relative to the folder layout:

   | variable | default | meaning |
   |---|---|---|
   | `$SfData` | `../translations` (next to `toolkit/`) | where `sf_all_nl.tsv` / `sf_all_en.tsv` live |
   | `$SfWork` | `<toolkit>\out` | work dirs (`out\containers\a<N>`) and backups (`out\containers\backup<N>`) |
   | `$SfPaks` | `C:\Games\Split Fiction\Split\Content\Paks` | the game's pak folder |
   | `$SfRetoc` | `<toolkit>\bin\retoc.exe` | the retoc binary |

   Override any of them with the environment variables `SF_DATA`, `SF_WORK`,
   `SF_PAKS`, `SF_RETOC` — no need to edit the scripts:

   ```powershell
   $env:SF_PAKS = 'D:\SteamLibrary\steamapps\common\Split Fiction\Split\Content\Paks'
   ```

---

## Re-applying the translation

### 1. Back up the current (or original) containers — mandatory

```powershell
$bk = "$env:SF_WORK\containers\backup0"      # default: <toolkit>\out\containers\backup0
New-Item -ItemType Directory -Path $bk -Force
Copy-Item '<game>\Paks\pakchunk0-Windows.utoc'  $bk
Copy-Item '<game>\Paks\pakchunk0-Windows.ucas'  $bk
# repeat for 1..8
```

The pipeline reads **only** from `out\containers\backupN` (it aborts if that folder
is missing), never from the live game files, so a backup is also what makes the
patch **idempotent**: re-running always starts from the original English text.

### 2. Run the pipeline

```powershell
# one container, without writing anything (safe check of how many records match)
& '...\scripts\do_container_all.ps1' -N 8 -DryRun

# all nine containers, patched + installed into the game folder
& '...\scripts\run_all.ps1'
```

Per container the pipeline does:
`unpack-raw backupN` → `patcher_all.ps1` → `verify_all.ps1` → `pack-raw` →
`retoc verify` → copy `.utoc`/`.ucas` into `Split\Content\Paks` → delete work dirs.

Each container takes roughly 10–15 minutes; the whole set ~2 hours.
It aborts if `SplitFiction` is running.

### 3. Test

Start the game yourself (launching it from scripts is blocked on this machine) and
check a voice-over line, e.g. the gym-bag exchange on Skyline Highway:
`it's good for your joints!` should read `is goed voor je gewrichten!`.

---

## How the patcher works (why it is written the way it is)

Record layout inside a subtitle asset:

```
[u32 nsLen][ns + NUL][u32 keyLen][key + NUL][u32 valLen][val + NUL]
```

* Lengths **include** the NUL terminator.
* A negative `valLen` (e.g. `0xFFFFFFBE` = -66) means UTF-16LE **character** count;
  the wide write path handles those (a handful per container).
* The data region starts at `headerSize + 4` (`u32` at offset 4 of the chunk);
  the export map offset is the `u32` at offset 32.
* **`cooked_serial_size`** (u64 at `export_map + 8`, only the low 4 bytes change)
  must be rewritten to `newLen - (headerSize + 4)`, otherwise the game dies with
  `Serial size mismatch: Expected read size X, Actual read size Y`.
* Offsets are computed on a **Latin-1 (cp1252/28591) byte view**, never on
  UTF-8-decoded text — UTF-8 decoding shifts every offset.
* A record is only rewritten when its current bytes **exactly equal the English
  source** in `sf_all_en.tsv`. This makes runs idempotent and prevents name-table
  look-alikes from being overwritten.
* 22 keys (`None`, `Escape`, `JumpPrompt`, `HoldRT`, the keyboard labels, …) exist in
  several namespaces with different text, so lookup prefers **namespace + key** and
  only falls back to a bare key when that key is unambiguous.
* **Multi-export packages** (156 of them) are skipped on purpose: their
  `cooked_serial_size` is not at `export_map + 8`, and shifting bytes there leaves
  stale serial offsets for the other exports → crash. `SKIP-MULTIEXPORT` lines in the
  log are this guard working, not an error.

## Reading the verify output

```
VO:  nl=1445 stillEnglish=0 bad=0
valuesNl=1615 valuesStillEnglish=17 valuesBad=2 sizeOkChunks=452 sizeBadChunks=0
```

* `bad=0` and `sizeBadChunks=0` in every container is the pass condition.
* `stillEnglish` = records left alone (skipped multi-export packages, credits,
  identifier-like values).
* `BADSIZE` lines that name a chunk also listed under `SKIP-MULTIEXPORT` are the
  untouched originals — expected.
* The final `verified` from `retoc verify` is the container-level integrity check.

## Results achieved

| container | assets patched | values patched |
|---|---|---|
| 0 | 681 | 1888 |
| 1 | 508 | 1748 |
| 2 | 293 | 740 |
| 3 | 480 | 1321 |
| 4 | 671 | 1498 |
| 5 | 502 | 1344 |
| 6 | 419 | 916 |
| 7 | 237 | 658 |
| 8 | 180 | 421 |

10,534 records in 3,471 assets. All SEQ lines patched except
`SEQ_Sanctuary_Centepede_Door_Wade_Line_1..3`, which exist in no asset at all and
therefore cannot be patched.

## Rollback

```powershell
# from the backup you made in step 1 (keep it, it is the only copy of the originals)
Copy-Item '<toolkit>\out\containers\backupN\pakchunkN-Windows.utoc'  '<game>\Paks\' -Force
Copy-Item '<toolkit>\out\containers\backupN\pakchunkN-Windows.ucas'  '<game>\Paks\' -Force
# for N = 0..8
```

The backups are the untouched originals; restoring is a plain copy. The backups
themselves are **not** committed to this repository — they are the game's own
copyrighted container files.

## Dead ends (do not retry)

* **`.locres` override** — the game has no locres files at all, and an added one is ignored.
* **Legacy footer `.pak` override** — this build never mounts `.pak` files without an
  IoStore index; two attempts produced no effect.
* **CUE4Parse** cannot read these containers (`Couldn't find LoaderGlobalNameHashes
  chunk in IoStore global.utoc`).
* Setting the language in `Settings.Split` (`"Language": "pl"`) does not help: there
  is no Polish/Dutch locres to select.
