# Benchmarks

One run on 2026-12-31. Apple M3 Pro, 18 GB of memory, with other apps open. llama.cpp was a copy from another app of mine, not the Homebrew version.

Model: Qwen 3.5 4B

| Test | First word | Whole answer |
|---|---|---|
| Short question (middle of 3) | 2.3 s | 3.5 s |
| Question about a 19,134-letter file | 20.0 s | 21.0 s |
| Question about a picture | 2.4 s | 3.3 s |

"First word" starts when the engine starts, so it includes loading the model. That happens for every question, because the model is stopped after each answer to free its memory.

Repeat it, in about a minute:

```bash
python3 scripts/benchmark.py
```

## What this does not show

- These are a few made-up questions, not a test of how good the answers are. The one check, finding a made-up key in the file, was right.
- The file and picture rows are one try each.
- A longer chat takes longer to start, because the whole chat is read again each time.
- Nothing was timed with a PC.
