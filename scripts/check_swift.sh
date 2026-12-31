#!/bin/bash
# Builds and runs tests/checks.swift. Uses its own folders, a fake model, and never your chats.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/checks build/cache
swiftc -Onone -parse-as-library -swift-version 5 -module-cache-path build/cache -target "$(uname -m)-apple-macosx14.0" \
  $(ls app/*.swift | grep -v App.swift) tests/checks.swift -o build/checks/checks
cp engine/*.py build/checks/
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/models"
mkfile -n 100000001 "$tmp/models/Test-1B-Q4_K_M.gguf"
LOCALCHAT_DATA="$tmp/data" LOCALCHAT_MODELS="$tmp/models" LLAMA_SERVER="$PWD/tests/fake_llama.py" FAKE_LOG="$tmp/log" build/checks/checks
