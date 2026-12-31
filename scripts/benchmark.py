"""Times real answers with a real model, about one minute. Every text and picture in it is made up.

python3 scripts/benchmark.py            print a table
python3 scripts/benchmark.py --demo     also save the answers as chats in build/demo, for the pictures in the docs
"""

import base64
import json
import os
import sqlite3
import statistics
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEMO = ROOT / "build/demo"
ENV = {**os.environ, "LOCALCHAT_DATA": str(DEMO)}
ASK = [
    "Explain what a load balancer does, like I'm new to it. Two short paragraphs.",
    "Write a bash loop that prints the numbers 1 to 5. Just the code.",
]
GUIDE = "".join(
    f"Section {i}. Shelf {i} holds box {i * 7}. Check the label, note the date, and close the lid before moving on. "
    + ("The spare key for the storage room is in the blue tin on shelf 90. " if i == 90 else "")
    + "\n"
    for i in range(1, 181)
)


def run(model, messages, attachment="", images=()):
    d = {"model": model, "messages": messages, "attachment": attachment, "images": list(images)}
    start, first, out = time.monotonic(), None, b""
    with subprocess.Popen([sys.executable, str(ROOT / "engine/engine.py")], stdin=subprocess.PIPE, stdout=subprocess.PIPE, env=ENV) as p:
        p.stdin.write(json.dumps(d).encode())
        p.stdin.close()
        while piece := p.stdout.read1(4096):
            first = first or time.monotonic() - start
            out += piece
    if p.returncode:
        raise SystemExit("The engine stopped with an error.")
    return first, time.monotonic() - start, out.decode()


def main():
    found = subprocess.run([sys.executable, str(ROOT / "engine/engine.py"), "list", "mac"], capture_output=True, env=ENV, check=True).stdout
    model = next(iter(json.loads(found)), None)
    if not model:
        raise SystemExit("No model found. Run scripts/fetch_models.py first.")
    user = lambda text: [{"role": "user", "content": text}]  # noqa: E731
    rows, chats = [], []
    short = [
        (ASK[0], *run(model["id"], user(ASK[0]))),
        (ASK[1], *run(model["id"], user(ASK[1]))),
        (ASK[1], *run(model["id"], user(ASK[1]))),
    ]
    rows.append(("Short question (middle of 3)", statistics.median(s[1] for s in short), statistics.median(s[2] for s in short)))
    chats += [(q, answer, None) for q, _, _, answer in short[:2]]
    q = "Where is the spare key?"
    first, total, answer = run(model["id"], user(q), GUIDE)
    rows.append((f"Question about a {len(GUIDE):,}-letter file", first, total))
    print("Found the key in the file:", "blue tin" in answer.lower())
    chats.append((q, answer, "storage-guide.txt"))
    icon = ROOT / "build/icon.iconset/icon_256x256.png"
    if model["vision"] and icon.exists():
        first, total, answer = run(
            model["id"], user("What is in this picture? One sentence."), "", [base64.b64encode(icon.read_bytes()).decode()]
        )
        rows.append(("Question about a picture", first, total))
        chats.append(("What is in this picture? One sentence.", answer, "icon.png"))
    print(f"\nModel: {model['name']}\n\n| Test | First word | Whole answer |\n|---|---|---|")
    for name, first, total in rows:
        print(f"| {name} | {first:.1f} s | {total:.1f} s |")
    if "--demo" in sys.argv:
        save(model["name"], chats)


def save(model, chats):
    db = DEMO / "history.sqlite"
    db.unlink(missing_ok=True)
    c = sqlite3.connect(db)
    c.execute("CREATE TABLE chat(id TEXT PRIMARY KEY,title TEXT,body TEXT,stamp REAL)")
    for i, (q, answer, file) in enumerate(reversed(chats)):
        body = [{"id": f"{i}q", "role": "user", "text": q}, {"id": f"{i}a", "role": "assistant", "text": answer, "model": model}]
        if file:
            body[0]["files"] = [file]
        c.execute("INSERT INTO chat VALUES(?,?,?,?)", (str(i), q[:55], json.dumps(body), time.time() - 1000 + i))
    c.commit()
    c.close()


if __name__ == "__main__":
    main()
