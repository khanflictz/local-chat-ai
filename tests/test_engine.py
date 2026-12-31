"""Runs the real engine against a stand-in for llama.cpp and a stand-in for Ollama. No AI model is needed."""

import fcntl
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "engine"))
import engine  # noqa: E402
import sheet  # noqa: E402


def m(role, content):
    return {"role": role, "content": content}


class Fitting(unittest.TestCase):
    def test_names(self):
        for stem, want in [("Qwen3.5-4B-Q4_K_M", "Qwen 3.5 4B"), ("Some_Model-7B-F16", "Some Model 7B"), ("tiny", "tiny")]:
            self.assertEqual(engine.nice(stem), want)

    def test_old_messages_drop_first(self):
        past = [m("user", "a" * 50), m("assistant", "b" * 50), m("user", "c" * 50), m("assistant", "d" * 50), m("user", "now")]
        self.assertEqual([x["content"][0] for x in engine.fit(past, 120)], ["c", "d", "n"])

    def test_the_question_always_stays(self):
        self.assertEqual(engine.fit([m("user", "old"), m("user", "x" * 500)], 10), [m("user", "x" * 500)])

    def test_two_in_a_row_are_joined(self):
        self.assertEqual(engine.fit([m("user", "one"), m("user", "two")], 100), [m("user", "one\n\ntwo")])

    def test_a_cut_never_starts_with_an_answer(self):
        self.assertEqual(engine.fit([m("user", "q" * 50), m("assistant", "short"), m("user", "now")], 20), [m("user", "now")])

    def test_parts_are_cut_between_words(self):
        self.assertEqual(engine.split("aaaa bbbb cccc", 10), ["aaaa bbbb ", "cccc"])
        self.assertEqual(engine.split("x" * 25, 10), ["x" * 10, "x" * 10, "x" * 5])
        self.assertEqual(engine.split("", 10), [""])

    def test_other_scripts_get_less_room(self):
        plain, urdu = {"messages": [m("user", "hello there")]}, {"messages": [m("user", "سلام دنیا")]}
        self.assertGreater(engine.letters(plain, 1000), engine.letters(urdu, 1000))


class FakeOllama(BaseHTTPRequestHandler):
    asked = []
    fail = False

    def log_message(self, *a):
        pass

    def send(self, code, *rows):
        self.send_response(code)
        self.end_headers()
        for r in rows:
            self.wfile.write(json.dumps(r).encode() + b"\n")

    def do_GET(self):
        self.send(
            200,
            {
                "models": [
                    {"name": "b-chat:latest", "size": 5, "capabilities": ["completion", "vision"]},
                    {"name": "a-chat:7b", "size": 4},
                    {"name": "nomic-embed-text:latest", "size": 1},
                    {"name": "other", "size": 1, "capabilities": ["embedding"]},
                ]
            },
        )

    def do_POST(self):
        FakeOllama.asked.append(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))
        if FakeOllama.fail:
            return self.send(404, {"error": "model not found"})
        self.send(200, {"message": {"content": "Hello "}}, {"message": {"content": "from the PC"}, "done": True, "done_reason": "stop"})


class Answering(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.model = self.tmp / "models/plain/Test-1B-Q4_K_M.gguf"
        self.seeing = self.tmp / "models/seeing/Eyes-2B-Q4_K_M.gguf"
        for f, size in [(self.model, 100_000_001), (self.seeing, 100_000_002), (self.seeing.parent / "mmproj-F16.gguf", 10)]:
            f.parent.mkdir(parents=True, exist_ok=True)
            with open(f, "wb") as out:
                out.truncate(size)  # takes no real space
        self.log = self.tmp / "asked"
        self.env = {
            "PATH": os.environ["PATH"],
            "HOME": str(self.tmp),
            "LOCALCHAT_DATA": str(self.tmp / "data"),
            "LOCALCHAT_MODELS": str(self.tmp / "models"),
            "LLAMA_SERVER": str(ROOT / "tests/fake_llama.py"),
            "FAKE_LOG": str(self.log),
            **{k: v for k, v in os.environ.items() if k.startswith("COVERAGE")},  # so the engine is counted too
        }

    def start(self, *args, **env):
        command = [sys.executable, "-B", str(ROOT / "engine/engine.py"), *args]
        pipe = subprocess.PIPE
        return subprocess.Popen(command, stdin=pipe, stdout=pipe, stderr=pipe, text=True, env={**self.env, **env})

    def ask(self, d, **env):
        p = self.start(**env)
        out, err = p.communicate(json.dumps(d), timeout=60)
        return p.returncode, out, err

    def question(self, text="One two three four", model=None, **more):
        return {"model": f"mac:{model or self.model}", "messages": [m("user", text)], **more}

    def asked(self):
        return [json.loads(x) for x in self.log.read_text().splitlines()]

    def test_list(self):
        out, _ = self.start("list", "mac").communicate(timeout=30)
        self.assertEqual([(x["name"], x["vision"]) for x in json.loads(out)], [("Test 1B", False), ("Eyes 2B", True)])

    def test_an_answer_and_nothing_left_behind(self):
        self.assertEqual(self.ask(self.question()), (0, "One two three ", ""))
        call = self.asked()[0]
        self.assertEqual(call["ask"]["messages"][0]["role"], "system")
        self.assertIn("--offline", call["args"])
        sock = Path(call["args"][call["args"].index("--host") + 1])
        self.assertFalse(sock.parent.exists())
        with self.assertRaises(ProcessLookupError):
            os.kill(call["pid"], 0)
        self.assertEqual((self.tmp / "data").stat().st_mode & 0o777, 0o700)

    def test_a_long_file_is_read_in_parts(self):
        code, out, _ = self.ask(self.question(attachment="word " * 14000))
        self.assertEqual(code, 0)
        self.assertIn("**Part 3 of 3**", out)
        sent = [c["ask"]["messages"][-1]["content"] for c in self.asked()]
        self.assertEqual(sum(s.count("word") for s in sent), 14000)

    def test_pictures(self):
        self.assertEqual(self.ask(self.question(model=self.seeing, images=["QUJD"]))[0], 0)
        self.assertEqual(self.asked()[0]["ask"]["messages"][-1]["content"][1]["image_url"]["url"], "data:image/jpeg;base64,QUJD")
        self.assertIn("can't see pictures", self.ask(self.question(images=["QUJD"]))[2])

    def test_problems_are_explained(self):
        self.assertIn("couldn't load", self.ask(self.question(), FAKE="crash")[2])
        self.assertIn("shorter message", self.ask(self.question(), FAKE="refuse")[2])
        self.assertIn("length limit", self.ask(self.question(), FAKE="long")[1])
        self.assertIn("missing", self.ask(self.question(model="/etc/hosts"))[2])
        self.assertEqual(self.ask({"nonsense": "private words"})[2], "Something went wrong: KeyError")

    def test_one_model_at_a_time(self):
        (self.tmp / "data").mkdir()
        with open(self.tmp / "data/model.lock", "a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            self.assertIn("Another chat", self.ask(self.question())[2])

    def test_stopping_also_stops_the_model(self):
        p = self.start(FAKE="forever")
        p.stdin.write(json.dumps(self.question()))
        p.stdin.close()
        p.stdout.read(5)
        p.terminate()
        p.stdout.read()
        p.wait(20)
        p.stdout.close()
        p.stderr.close()
        with self.assertRaises(ProcessLookupError):
            for _ in range(50):
                os.kill(self.asked()[0]["pid"], 0)
                time.sleep(0.1)

    def test_the_pc(self):
        http = ThreadingHTTPServer(("127.0.0.1", 0), FakeOllama)
        self.addCleanup(http.server_close)
        self.addCleanup(http.shutdown)
        threading.Thread(target=http.serve_forever, daemon=True).start()
        FakeOllama.asked, FakeOllama.fail = [], False
        env = {"LOCALCHAT_PC": f"127.0.0.1:{http.server_address[1]}"}
        out, _ = self.start("list", "pc", **env).communicate(timeout=30)
        self.assertEqual(
            [(x["id"], x["name"], x["vision"]) for x in json.loads(out)],
            [("pc:a-chat:7b", "a-chat:7b", False), ("pc:b-chat:latest", "b-chat", True)],
        )
        d = {"model": "pc:b-chat:latest", "messages": [m("user", "Hi")], "images": ["QUJD"]}
        self.assertEqual(self.ask(d, **env), (0, "Hello from the PC", ""))
        self.assertEqual((FakeOllama.asked[0]["model"], FakeOllama.asked[0]["messages"][-1]["images"]), ("b-chat:latest", ["QUJD"]))
        FakeOllama.fail = True
        self.assertIn("model not found", self.ask(d, **env)[2])

    def test_no_pc_without_an_address(self):
        d = {"model": "pc:x", "messages": [m("user", "Hi")]}
        for address in ("", "http://evil.example/x", "a b", "pc:99999"):
            self.assertIn("Settings", self.ask(d, LOCALCHAT_PC=address)[2], address)
        self.assertIn("isn't answering", self.ask(d, LOCALCHAT_PC="127.0.0.1:1")[2])


class Sheets(unittest.TestCase):
    def book(self, page, shared=None):
        f = tempfile.NamedTemporaryFile(suffix=".xlsx")
        self.addCleanup(f.close)
        with ZipFile(f.name, "w") as z:
            z.writestr("xl/worksheets/sheet1.xml", page)
            if shared:
                z.writestr("xl/sharedStrings.xml", shared)
        return f.name

    def test_cells(self):
        ns = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
        page = (
            f'<worksheet {ns}><sheetData><row><c r="A1" t="s"><v>0</v></c><c r="B1"><v>42</v></c><c r="C1" t="inlineStr"><is><t>note</t></is></c>'
            '<c r="D1"><f>SUM(B1)</f></c></row><row/></sheetData></worksheet>'
        )
        got = list(sheet.lines(self.book(page, f"<sst {ns}><si><t>Lamp</t></si></sst>")))
        self.assertEqual(got, ["Sheet 1", "A1=Lamp | B1=42 | C1=note | D1=SUM(B1)"])

    def test_tricky_xml_is_refused(self):
        bad = '<!DOCTYPE x [<!ENTITY a "aaa">]><x>&a;</x>'
        for page in (bad, bad.encode("utf-16")):
            with self.assertRaises(ValueError):
                list(sheet.lines(self.book(page)))


if __name__ == "__main__":
    unittest.main()
