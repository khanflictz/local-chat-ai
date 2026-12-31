# Security

## Reporting a problem

Please use **Security > Report a vulnerability** on GitHub, not a public issue. Only the latest release gets fixes.

## What is protected, and how

| Risk | Answer |
|---|---|
| Another program or website reaches the model on this Mac | It has no network port. It uses a socket file inside a folder only you can open, and stops after each answer |
| Chats leave the Mac by accident | The app only contacts a PC whose address you typed in Settings. The line under the message box shows where the next message goes |
| Somebody listens in on the way to the PC | The app sends plain HTTP. A private network such as Tailscale encrypts it on the way. **Without one, anybody on the network path can read it** |
| Other accounts on this Mac read your chats | The data folder is open to your account only |
| Deleted chats can be recovered from the database | SQLite's `secure_delete` overwrites them. Backups and snapshots of your disk are not covered |
| An attached file tries to steer the model | It is marked as data. The model has no tools, so the worst result is a wrong answer |
| A harmful Excel file | Size limits, no macros, no outside links, and XML with a DTD is refused |
| A changed model download | SHA-256 values are written in `scripts/fetch_models.py`; a mismatch is deleted |
| Command injection | Helper programs are started with argument lists, never through a shell |

## What is not protected

- Chat history is not encrypted by the app. Turn on FileVault.
- Ollama has no password of its own. Anybody who can reach its port can use it, so only open it to your private network.
- Programs running under your own account can read the same files you can.
- The app is signed for the Mac it was built on, and is not notarized by Apple. It is not sandboxed.
- Homebrew's llama.cpp is not pinned by this project.
