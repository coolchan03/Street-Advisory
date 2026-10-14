#!/usr/bin/env python3
"""Fault-injecting Ollama-compatible stub for exercising Street's HTTP/stream handling without a GPU.

Serves /api/tags, /api/ps, /api/version, /api/generate and /api/chat (streaming NDJSON). Faults are chosen per request from
--fault-rate with a seeded RNG, so a run is reproducible:  http500, reset, truncate, stall, slow, garbage.
Usage:  python fake_ollama.py --port 11500 --seed 7 --fault-rate 0.15 --model deepseek:latest
Point a client at it with  OLLAMA_HOST=127.0.0.1:11500.  Stdlib only.
"""
import argparse
import json
import random
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

FAULTS = ("http500", "reset", "truncate", "stall", "slow", "garbage")


class State:
    def __init__(self, args):
        self.args = args
        self.rng = random.Random(args.seed)
        self.lock = threading.Lock()
        self.counts = {"requests": 0, **{f: 0 for f in FAULTS}}

    def pick_fault(self):
        with self.lock:
            self.counts["requests"] += 1
            if self.rng.random() >= self.args.fault_rate:
                return None
            fault = self.rng.choice(FAULTS)
            self.counts[fault] += 1
            return fault


def make_handler(state):
    args = state.args

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *_):
            pass

        def _json(self, code, obj):
            body = json.dumps(obj).encode()
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path == "/__stats":
                return self._json(200, state.counts)
            if self.path.startswith("/api/tags"):
                return self._json(200, {"models": [{"name": args.model, "model": args.model, "size": 1, "digest": "fake"}]})
            if self.path.startswith("/api/ps"):
                return self._json(200, {"models": [{"name": args.model, "model": args.model, "size_vram": 1, "size": 1, "context_length": 16384}]})
            if self.path.startswith("/api/version"):
                return self._json(200, {"version": "0.0.0-fake"})
            self._json(404, {"error": "not found"})

        def do_POST(self):
            length = int(self.headers.get("Content-Length") or 0)
            if length:
                self.rfile.read(length)
            if not (self.path.startswith("/api/chat") or self.path.startswith("/api/generate")):
                return self._json(404, {"error": "not found"})
            fault = state.pick_fault()
            if fault == "http500":
                return self._json(500, {"error": "injected internal error"})
            if fault == "reset":
                self.connection.close()
                return
            if fault == "stall":
                time.sleep(args.stall_seconds)
                return self._json(504, {"error": "injected stall"})
            chat = self.path.startswith("/api/chat")
            words = ["Fake", "streamed", "answer", "for", "soak", "testing."]
            self.send_response(200)
            self.send_header("Content-Type", "application/x-ndjson")
            self.send_header("Transfer-Encoding", "chunked")
            self.end_headers()

            def chunk(data):
                self.wfile.write(("%x\r\n" % len(data)).encode() + data + b"\r\n")
                self.wfile.flush()

            try:
                for i, w in enumerate(words):
                    piece = {"model": args.model, "done": False}
                    piece["message" if chat else "response"] = {"role": "assistant", "content": w + " "} if chat else w + " "
                    chunk((json.dumps(piece) + "\n").encode())
                    if fault == "slow":
                        time.sleep(args.slow_seconds)
                    if fault == "truncate" and i == 2:
                        self.connection.close()
                        return
                    if fault == "garbage" and i == 1:
                        chunk(b"{not json\n")
                final = {"model": args.model, "done": True, "done_reason": "stop", "total_duration": 1, "eval_count": len(words)}
                if chat:
                    final["message"] = {"role": "assistant", "content": ""}
                else:
                    final["response"] = ""
                chunk((json.dumps(final) + "\n").encode())
                self.wfile.write(b"0\r\n\r\n")
                self.wfile.flush()
            except (BrokenPipeError, ConnectionResetError):
                pass

    return Handler


def serve(args):
    state = State(args)
    server = ThreadingHTTPServer((args.host, args.port), make_handler(state))
    server.daemon_threads = True
    return server, state


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--host", default="127.0.0.1")
    p.add_argument("--port", type=int, default=11500)
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--fault-rate", type=float, default=0.1)
    p.add_argument("--model", default="deepseek:latest")
    p.add_argument("--stall-seconds", type=float, default=30.0)
    p.add_argument("--slow-seconds", type=float, default=0.5)
    server, _ = serve(p.parse_args())
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
