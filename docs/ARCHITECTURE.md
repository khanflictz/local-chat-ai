# Architecture

## One question on this Mac

```mermaid
sequenceDiagram
  participant A as App (SwiftUI)
  participant E as engine.py
  participant L as llama-server
  A->>A: read attached files, save the question
  A->>E: start, chat as JSON on stdin
  E->>E: take the lock, or say another chat is busy
  E->>L: start with a private socket file
  loop until ready
    E->>L: health check
  end
  E->>L: newest messages that fit, plus the file
  L-->>E: words, one by one
  E-->>A: plain text on stdout
  E->>L: stop
  E->>E: remove the socket, free the lock
  A->>A: save the answer
```

## One question on your PC

```mermaid
flowchart LR
  subgraph Mac
    A["App"] -- "stdin and stdout" --> E["engine.py"]
    T1["Tailscale"]
  end
  subgraph PC["Your PC"]
    T2["Tailscale"] --> O["Ollama<br/>port 11434"] --> G["Bigger model<br/>on the graphics card"]
  end
  E -- "HTTP" --> T1 -- "encrypted WireGuard tunnel" --> T2
```

Tailscale gives both computers a private address and encrypts everything between them. No port is opened on the router, so the PC can't be reached from the public internet. The app itself knows nothing about Tailscale. It only needs an address, so another VPN works too.

## The parts

| Part | Job |
|---|---|
| `app/ChatView.swift` | Window, chat list, message box, model menu, settings |
| `app/Engine.swift` | Starts the engine, passes text back, stops it |
| `app/Attachments.swift` | Turns pictures, PDFs, Word and text files into text or images |
| `app/Store.swift` | Chat history in SQLite |
| `app/Look.swift` | Colors, message bubbles, simple Markdown |
| `engine/engine.py` | Finds models, fits the chat into the model's room, runs the model or calls the PC |
| `engine/sheet.py` | Reads Excel files |

## Long files

A model can only read so much at once. The engine estimates how many letters fit, with less room for scripts such as Urdu that need more tokens per letter. A longer file is cut between words and the question is asked once for each part. The answers appear under "Part 1 of 3" and so on. They are not merged, so nothing is lost or made up while combining them, but you have to read them all.

If the chat itself gets too long, the oldest messages are left out of what the model sees. They stay in the history.
