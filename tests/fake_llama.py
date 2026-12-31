#!/usr/bin/env python3
"""Stands in for llama-server: same socket, same stream, no model."""

import json
import os
import re
import sys
from http.server import BaseHTTPRequestHandler
from socketserver import UnixStreamServer

args = sys.argv[1:]
if os.environ.get("FAKE") == "crash":
    sys.exit(1)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def address_string(self):
        return "socket"

    def do_GET(self):
        self.send_response(200)
        self.end_headers()

    def do_POST(self):
        d = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        with open(os.environ["FAKE_LOG"], "a") as f:
            f.write(json.dumps({"args": args, "ask": d, "pid": os.getpid()}) + "\n")
        self.send_response(500 if os.environ.get("FAKE") == "refuse" else 200)
        self.end_headers()
        last = d["messages"][-1]["content"]
        words = re.findall(r"\S+", last if isinstance(last, str) else last[0]["text"])[:3]
        while os.environ.get("FAKE") == "forever":
            self.event({"delta": {"content": "more "}})
        for w in words:
            self.event({"delta": {"content": w + " "}})
        self.event({"delta": {}, "finish_reason": "length" if os.environ.get("FAKE") == "long" else "stop"})
        self.wfile.write(b"data: [DONE]\n\n")

    def event(self, choice):
        self.wfile.write(b"data: " + json.dumps({"choices": [choice]}).encode() + b"\n\n")
        self.wfile.flush()


UnixStreamServer(args[args.index("--host") + 1], Handler).serve_forever()
