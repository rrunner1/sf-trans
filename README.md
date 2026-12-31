# Split Fiction — Dutch translation

1st project playing with Strata / Qwen3.8-Flash-Next running locally.  My son and I love playing Split Fiction but he has trouble understanding the whole story as his knowledge of English is still quite limited.  I wanted to try if it was possible to extract the subtitle data, translate it and replace it in the original game files.

It worked: the game starts and shows Dutch subtitles and voice-over text for the
cutscenes **and** the spoken lines.

## What is in this repo

| folder | contents |
|---|---|
| `translations/` | the Dutch text: `sf_all_nl.tsv` (13,529 rows, `ns / key / dutch`) plus the English source used as a safety gate, and the intermediate files showing how the translation was built |
| `toolkit/` | the code that applies it: PowerShell pipeline + the `retoc` IoStore tool, plus `toolkit/README.md` with the full write-up of the file format and the re-apply procedure |

Nothing in here is a game file: no `.utoc` / `.ucas` / `.uasset`, no proprietary
Oodle codec DLL. You patch your own legally purchased copy.

## Applying the patch (short version)

1. Read `toolkit/README.md` first — it explains the format, the backups and the
   caveats.
2. Back up `Split/Content/Paks/pakchunk{0..8}-Windows.{utoc,ucas}` into
   `toolkit/out/containers/backup<N>`.
3. Drop the Oodle codec (`oo2core_9_win64.dll`) next to `toolkit/bin/retoc.exe`.
   retoc is bundled here under its MIT license; the codec is proprietary and not
   redistributed, but retoc needs it to read the containers.
4. Run the pipeline per container (or `toolkit/scripts/run_all.ps1` for all 9):

   ```powershell
   & '<repo>\toolkit\scripts\do_container_all.ps1' -N 0            # real run
   & '<repo>\toolkit\scripts\do_container_all.ps1' -N 0 -DryRun    # check only
   ```

   Paths default to the repo layout; override with `SF_PAKS`, `SF_DATA`,
   `SF_WORK`, `SF_RETOC` if your game lives somewhere else.
5. Start the game. Expect roughly 2 hours for all containers and ~25 GB of free
   disk per container.

Rollback is a plain copy of the backup files back into the game's `Paks` folder.

## Notes

- Split Fiction has no `.locres` files, so the usual localization-override route
  does not work; the text is patched in place inside `HazeSubtitleAsset` records.
- 3 subtitle lines (`SEQ_Sanctuary_Centepede_Door_Wade_Line_1..3`) have no asset
  in any container, so they stay English. ~874 values are intentionally identical
  to English (proper names, credits).
- Packages with **multiple exports** are skipped deliberately (156 of them;
  patching those size fields caused crashes). Details in `toolkit/README.md`.
- This is an unofficial, non-commercial fan translation. The Dutch text is our
  own work; the tooling around it is GPL-3 (see `LICENSE`), and `toolkit/bin/retoc.exe`
  stays under its own MIT license (`toolkit/bin/retoc-LICENSE-MIT.txt`).
