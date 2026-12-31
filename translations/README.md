# Dutch translations for Split Fiction

Ready-to-reuse text, no tooling needed. All files are tab-separated
`namespace <TAB> key <TAB> value`, one row per line, newlines inside a value stored
as the literal two characters `\n`. UTF-8, no BOM.

| file | rows | what |
|---|---|---|
| `sf_all_nl.tsv` | 13,529 | the complete Dutch set — cutscene (`SEQ_*`), voice-over (`VO_*`) and UI/credits. This is what the patcher consumes. |
| `sf_all_en.tsv` | 13,529 | matching English source, one row per Dutch row; used as the "only rewrite if it still says this" safety gate. |
| `sf_seq_nl.tsv` / `sf_seq_en.tsv` | 2,225 | cutscene/subtitle lines only |
| `sf_rest_nl.tsv` / `sf_rest_en.tsv` | 11,304 | everything else (VO + UI/credits) |
| `sf_rest_vmap.tsv` | 9,011 | english value → dutch value map (deduplicated) |
| `sf_en.tsv` | 13,529 | original English dump as extracted from the game (values may contain real newlines) |
| `restbatches/` | 23×400 | `vb_NN.tsv` english input, `vn_NN.tsv` dutch output — the batches the VO/UI translation was produced in |
| `batches/` | 15 | `batch_NN.nl.tsv` — the earlier SEQ batch outputs |

Coverage notes:
* ~874 values are intentionally identical to English (proper names, credits, tech terms).
* 22 keys (`None`, `Escape`, `JumpPrompt`, keyboard labels, …) appear under several
  namespaces with different text — always key on namespace **and** key together.
* `SEQ_Sanctuary_Centepede_Door_Wade_Line_1..3` have no asset in the game and cannot be patched.

License: the text is a fan translation of copyrighted game text — keep it for
personal use with your own copy of the game.
