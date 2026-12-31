# Local Chat

**A small Mac app for chatting with AI that runs on your own computers. No account, no cloud, no monthly bill.**

Some questions are too private for somebody else's server: a contract, a medical letter, a half-finished idea. Local Chat answers them with a model on your Mac. If you also own a PC with a strong graphics card, it can borrow a bigger model from there, over your own private network.

![A chat about load balancers, with earlier chats on the left](docs/images/chat.png)

*The chats in these pictures are made up. The answers are real ones from the model.*

## What it does

| | |
|---|---|
| **Chat** | Answers appear while they are written. Stop any time. |
| **Files** | Drop in pictures, PDFs, Word, Excel or text files. Scanned pages are read with Apple's OCR. |
| **Pictures** | Models marked with an eye look at the picture itself. |
| **Long files** | Read in parts when they don't fit at once. |
| **History** | Search, rename and delete. Everything stays in one folder on your Mac. |
| **Your PC** | Use models from Ollama on another computer you own. Off until you set it up. |

![Finding one sentence in a long file](docs/images/file.png)

## How it fits together

```mermaid
flowchart LR
  subgraph Mac["Your Mac"]
    A["App<br/>SwiftUI"] --> H[("Chat history<br/>SQLite")]
    A -- "stdin and stdout" --> E["Engine<br/>Python, no packages"]
    E -- "private socket file" --> L["llama.cpp<br/>runs for one answer"]
  end
  E -. "optional, over Tailscale" .-> O["Ollama<br/>on your PC"]
```

More detail, with the path of one question from start to end: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Technology

Swift and SwiftUI · Python 3.9, standard library only · llama.cpp · Ollama · Tailscale · SQLite · Apple Vision and PDFKit · GitHub Actions

## Install

You need an Apple silicon Mac with macOS 14 or newer, and about 3.4 GB of disk for the model. Xcode is not needed, only Apple's command line tools (`xcode-select --install`).

```bash
brew install llama.cpp
```

```bash
python3 scripts/fetch_models.py
```

```bash
scripts/build.sh
```

```bash
open "build/Local Chat AI.app"
```

Other GGUF chat models work too. Put them in `~/Library/Application Support/LocalChatAI/Models`. Models from LM Studio show up by themselves.

## Use your own PC

1. Install [Ollama](https://ollama.com) on the PC, download a model, and let it listen on your private network (`OLLAMA_HOST`).
2. Install [Tailscale](https://tailscale.com) on both computers and sign in to the same network.
3. In Local Chat, open **Settings** and type the PC's Tailscale name, like `my-pc:11434`.

The app sends plain HTTP, and Tailscale encrypts it on the way. Please don't use this over an open network, and don't forward the port on your router. [SECURITY.md](SECURITY.md) explains why.

## How fast is it?

On an M3 Pro with Qwen 3.5 4B:

| Test | First word | Whole answer |
|---|---|---|
| Short question | 2.3 s | 3.5 s |
| Question about a 19,134-letter file | 20.0 s | 21.0 s |
| Question about a picture | 2.4 s | 3.3 s |

These times include loading the model. How it was measured: [docs/BENCHMARKS.md](docs/BENCHMARKS.md).

## Tests and checks

```bash
python3 tests/test_engine.py
```

```bash
scripts/check_swift.sh
```

18 tests cover the engine and 21 checks cover the app's history, file reading and the way to the engine. They use small stand-ins for llama.cpp and Ollama, so they need no model and never touch your chats.

CI runs them with Ruff, Bandit, pip-audit, Gitleaks, and a script that refuses models, chats and personal paths. Actions are pinned to commits. CodeQL and the macOS build run once the repository is public.

## Choices worth explaining

- **The model stops after every answer.** It costs about two seconds at the start of each question, and gives back gigabytes of memory the rest of the time. On a laptop I prefer that.
- **A socket file and no port.** A local web server can be reached by other programs and sometimes by websites. A file in a private folder can't.
- **The engine is a separate program.** If a model crashes, the window stays open and explains what happened.
- **One model at a time.** Two would not fit in the memory of a normal laptop.

## What it can't do yet

- Attached files are read for one question only. Attach them again to ask more.
- Long files get one answer per part. The parts are not combined.
- A long chat forgets its oldest messages.
- No web search, no tools, no voice.
- The history is not encrypted by the app. Use FileVault.
- The PC part was tested with a stand-in for Ollama. My own PC did not answer when I tried it for this version.
- Tested on one Mac, with my own copy of llama.cpp. The Homebrew version was not tried.

Small models are often wrong. Please check anything important.

## License

[MIT](LICENSE). Models and tools have their own terms, listed in [THIRD_PARTY.md](THIRD_PARTY.md).
