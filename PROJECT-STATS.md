# Project statistics — local-LLM run evaluation

Wrap-up data for the Split Fiction Dutch translation project (30 Dec 2026 19:36 →
31 Dec 2026 11:41, one continuous agent session, local model).
Numbers come from the local engine log (`Strata/runtime/app-1.server.log`), the
conversation-spill folder, and direct measurement of the files on disk.

## Hardware / model

| item | value |
|---|---|
| CPU | AMD Ryzen 5 7600 (6 cores) |
| RAM | 64 GB |
| GPU | AMD Radeon RX 7700 XT (gfx1101) |
| Model | Qwen3.8-Flash-Next, GSQ-RCO **IQ3_S** quant |
| Weights on disk | 77.9 GB (2 GGUF shards) + 0.85 GB vision mmproj |
| Storage | Lexar NM790 2 TB NVMe (system/game), Samsung 870 QVO 2 TB (H:) |
| Thinking budget | 49,152 tokens (max 65,536) per turn |
| Largest prompt seen | 40,317 tokens |

Weights do not fit in VRAM, so the engine streams experts from RAM/SSD — this is
what the "expert cache" hit rate in the log refers to, and it is the dominant
factor in the speeds below.

## Tokens and speed (project window)

| metric | value |
|---|---|
| Agent turns (completed) | 257 |
| Generated tokens | **419,386** |
| Generation time | 21,948 s = **6.1 h** of pure decode |
| Throughput, mean over turns | **23.9 tok/s** |
| Throughput, throughput-weighted | **19.1 tok/s** |
| Throughput range | 6.4 – 37.7 tok/s |
| Expert-cache hit rate, mean | 35.6 % |
| Turns ending in an engine error | 1 of 257 |
| Longest single turn | 29,771 tokens generated |

Session totals across the whole log (25–31 Dec, several projects): 1,132 turns,
1,493,369 generated tokens.

Prompt-side token counts are only logged for 27–28 Dec in this build, so the
input total for this project is not directly available. Corroboration from the
compaction event: one context compaction summarised 75 history items ≈ **51,290
tokens**, and the conversation snapshot on disk peaked at 1.73 GB.

Elapsed wall-clock 16.1 h, of which ~2 h was the retoc/pipeline batch work that
does not involve the model at all.

## Disk activity (NVMe)

Measured sizes; the write estimate is a sum of the pipeline's stages.

| what | size |
|---|---|
| Original containers backed up (9 × utoc+ucas) | 58.64 GB |
| Container bytes read by the pipeline (≥ once) | 58.64 GB |
| Unpacked chunk output (work dirs, deleted after each container) | ≈ 132 GB (measured ratio 2.26× for container 8) |
| Repacked containers written | 118.60 GB |
| Installed into the game | 118.60 GB |
| Conversation snapshots written (spill) | 19.75 GB over 19 files, max 1.73 GB |
| Repo content (toolkit + translations) | 17.5 MB |
| **Total writes, estimate** | **≈ 0.5 TB**, roughly the same in reads |

Note worth keeping: retoc's repack produced **118.60 GB where the originals were
58.64 GB** — the repacked containers are ~2× larger (weaker compression than the
shipped Oodle settings) while still loading correctly.

## Work performed on the game

| metric | value |
|---|---|
| Containers patched | 9 (chunks 0–8) |
| Assets rewritten | 3,971 |
| String values rewritten | **10,534** |
| Chunks skipped (multi-export, safety) | 156 |
| Rows in the translation table | 13,529 (Dutch ≈ 375,387 chars ≈ 94 k tokens of content) |
| Values intentionally left identical to English | ~874 (names, credits) |
| Lines that could not be patched (no asset anywhere) | 3 |
| Pipeline runtime, all containers | ≈ 2 h (10–15 min per container) |
| Verification | `retoc verify` clean on all 9; in-game check: Dutch subtitles confirmed |

## Per-container patch counts

| container | assets | values |
|---|---|---|
| 8 | 180 | 421 |
| 0 | 681 | 1,888 |
| 1 | 508 | 1,748 |
| 2 | 293 | 740 |
| 3 | 480 | 1,321 |
| 4 | 671 | 1,498 |
| 5 | 502 | 1,344 |
| 6 | 419 | 916 |
| 7 | 237 | 658 |
| **total** | **3,971** | **10,534** |

## Reading of the numbers

- 6.1 h of decoding spread over 257 turns means the average turn was ~1,630
  generated tokens in ~85 s — typical agentic shape: many short tool-call turns,
  a handful of very long analysis/patch-design turns.
- 19–24 tok/s on a 78 GB IQ3_S model with a 12 GB GPU is RAM/PCIe-bound, not
  compute-bound; the 35.6 % expert-cache hit is what keeps it there. A GPU with
  enough VRAM (or a smaller quant) would change these numbers more than any
  prompt change would.
- Of the 16 h of wall-clock time, only ~38 % was model decode; ~2 h was the
  batch retoc pipeline and the rest was waiting on long shell jobs and on
  reading/verifying large files.
- The task itself was byte-precise work: 10,534 in-place string replacements in a
  58 GB container set, with every failure mode caught by verification rather than
  by the model noticing — the size-field rule and the multi-export skip came from
  two crashes early on.
