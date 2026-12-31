"""Downloads one chat model, and the file that lets it see pictures. Checks both against a pinned SHA-256.

python3 scripts/fetch_models.py           download what is missing (about 3.4 GB)
python3 scripts/fetch_models.py --check   only check what is already here
"""

import hashlib
import os
import sys
import urllib.request
from pathlib import Path

DATA = Path(os.environ.get("LOCALCHAT_DATA") or Path.home() / "Library/Application Support/LocalChatAI")
MODELS = Path(os.environ.get("LOCALCHAT_MODELS") or DATA / "Models/Qwen3.5-4B")
ADDRESS = "https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/e87f176479d0855a907a41277aca2f8ee7a09523"
FILES = [
    ("Qwen3.5-4B-Q4_K_M.gguf", "00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4"),
    ("mmproj-F16.gguf", "cd88edcf8d031894960bb0c9c5b9b7e1fea6ebee02b9f7ce925a00d12891f864"),
]


def digest(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while block := f.read(1 << 20):
            h.update(block)
    return h.hexdigest()


def fetch(dest, url, want):
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    with urllib.request.urlopen(url, timeout=60) as r, open(part, "wb") as f:  # nosec B310 # noqa: S310 - the address above is https
        while block := r.read(1 << 20):
            f.write(block)
    if digest(part) != want:
        part.unlink()
        raise SystemExit(f"{dest.name}: the download does not match its checksum and was removed")
    part.replace(dest)


def main():
    bad = 0
    for name, want in FILES:
        dest = MODELS / name
        if dest.exists() and digest(dest) == want:
            continue
        if "--check" in sys.argv:
            print("Missing or changed:", name)
            bad = 1
        else:
            print("Downloading", name, flush=True)
            fetch(dest, f"{ADDRESS}/{name}", want)
    print("Some files need a download." if bad else "All model files are here and match.")
    return bad


if __name__ == "__main__":
    sys.exit(main())
