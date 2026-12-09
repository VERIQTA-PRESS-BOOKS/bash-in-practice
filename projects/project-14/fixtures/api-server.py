#!/usr/bin/env python3
"""Serve predictable HTTP outcomes for the apimon lab on loopback."""

import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

COUNTS = {}
LOCK = threading.Lock()
HEALTHY = {"status": "healthy", "service": "inventory"}


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, body, content_type="application/json", headers=()):
        if isinstance(body, dict):
            body = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        for key, value in headers:
            self.send_header(key, value)
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            # The timeout exercise intentionally closes its connection early.
            pass

    def do_GET(self):
        route = self.path.partition("?")[0]
        if route == "/healthy":
            self.reply(200, HEALTHY)
        elif route == "/unhealthy":
            self.reply(200, {"status": "unhealthy", "service": "orders"})
        elif route == "/slow":
            time.sleep(1.5)
            self.reply(200, {"status": "healthy", "service": "catalog"})
        elif route == "/protected":
            if self.headers.get("Authorization") == "Bearer lab-demo-token":
                self.reply(200, {"status": "healthy", "service": "authentication"})
            else:
                self.reply(401, {"status": "unauthorized"})
        elif route == "/unavailable":
            self.reply(503, {"status": "unavailable"})
        elif route == "/rate-limited":
            self.reply(429, {"status": "rate-limited"}, headers=(("Retry-After", "1"),))
        elif route == "/invalid-json":
            self.reply(200, b'{"status":')
        elif route == "/wrong-schema":
            self.reply(200, {"state": "healthy"})
        elif route == "/wrong-content-type":
            self.reply(200, b'{"status":"healthy"}', "text/plain")
        elif route == "/redirect":
            self.reply(302, b"", headers=(("Location", "/healthy"),))
        elif route == "/flaky":
            with LOCK:
                COUNTS[self.path] = COUNTS.get(self.path, 0) + 1
                attempt = COUNTS[self.path]
            if attempt == 1:
                self.reply(503, {"status": "unavailable"})
            else:
                self.reply(200, HEALTHY)
        elif route == "/timeout":
            time.sleep(5)
            self.reply(200, HEALTHY)
        elif route == "/large":
            self.reply(200, {"status": "healthy", "padding": "x" * 131072})
        else:
            self.reply(404, {"status": "not-found"})


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1", 8080), Handler) as server:
        print("Fixture API listening on http://127.0.0.1:8080", flush=True)
        server.serve_forever()
