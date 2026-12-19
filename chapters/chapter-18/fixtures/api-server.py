#!/usr/bin/env python3
"""Serve the Chapter 18 HTTP status examples on loopback."""

import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        route = self.path.partition("?")[0]
        status, label = {
            "/healthy": (200, "healthy"),
            "/unavailable": (503, "unavailable"),
        }.get(route, (404, "not-found"))
        body = json.dumps({"status": label}).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1", 8080), Handler) as server:
        print("Chapter 18 fixture listening on http://127.0.0.1:8080", flush=True)
        server.serve_forever()
