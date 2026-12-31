# Guide for AI coding agents

People should start with [README.md](README.md). This page is the short version for an AI helper working in this repository.

## What this is

A native Mac chat app. SwiftUI draws the window, a small Python program runs one model through llama.cpp for each answer, or asks Ollama on a PC the person owns.

## Where things are

| Path | What |
|---|---|
| `app/` | SwiftUI app. `App.swift` starts it, `ChatView.swift` is the window, `Engine.swift` starts the Python side |
| `engine/engine.py` | Finds models, fits the chat into the model, gets the answer |
| `engine/sheet.py` | Reads Excel files |
| `scripts/` | Build, model download, benchmark, pictures, publish check |
| `tests/` | `test_engine.py` (any system), `checks.swift` (macOS), `fake_llama.py` (stand-in for llama.cpp) |

The design is explained in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), the threats in [SECURITY.md](SECURITY.md).

## Set up

Needs an Apple silicon Mac. Run from the project folder.

```bash
brew install llama.cpp                # Apple's command line tools must be there already
python3 scripts/fetch_models.py       # downloads about 3.4 GB; ask first
scripts/build.sh
```

## Run

```bash
open "build/Local Chat AI.app"
echo '{"model": "mac:FULL_PATH_TO.gguf", "messages": [{"role": "user", "content": "Hi"}]}' | python3 engine/engine.py
python3 engine/engine.py list mac     # the models it can find, as JSON
```

## Check your work

Run all of these before you say a change is done. They need no AI model unless a comment says so.

```bash
pip install -r requirements-dev.txt   # in a virtual environment
ruff check . && ruff format --check .
bandit -q -c bandit.yaml -r engine scripts
python3 tests/test_engine.py
scripts/check_swift.sh                # macOS only
scripts/check_publish.sh
```

CI runs the same checks: [.github/workflows/ci.yml](.github/workflows/ci.yml).

## Settings and data

| Name | Meaning |
|---|---|
| `~/Library/Application Support/LocalChatAI` | Chats, models, lock file |
| `LOCALCHAT_DATA` | Another data folder. Use it for every experiment, so real chats are never touched |
| `LOCALCHAT_MODELS` | Look for models only here |
| `LOCALCHAT_PC` | Address of the PC with Ollama. The app sets it from Settings |
| `LLAMA_SERVER` | Path of another llama-server |

## Good to know

- The engine runs on Apple's `/usr/bin/python3`, so it has to work with **Python 3.9** and without packages.
- There is no Xcode project and no XCTest. `scripts/build.sh` calls `swiftc` directly.
- The app and the engine talk over stdin and stdout: one JSON request in, plain text out, an error for the person on stderr with exit code 2.
- The model starts and stops for every answer. That is on purpose, to free memory.
- Format Swift with `swift format -i --configuration .swift-format app/*.swift`.

## Rules

- **Never commit** real chats, model files, or the address of a real computer. `scripts/check_publish.sh` refuses most of them.
- **Ask the person first** before a big download, installing software, or deleting anything outside the project folder.
- **Keep it local.** Don't add accounts, telemetry, cloud calls or a server that listens beyond this Mac.
- **Only claim what was measured.** Numbers in the docs need the machine and the method.
- Start helper programs with argument lists, never through a shell.
