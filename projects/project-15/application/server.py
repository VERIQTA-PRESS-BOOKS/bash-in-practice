#!/usr/bin/env python3
"""Serve the readiness and version checks used by the deployment lab."""

import argparse
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


def handler_for(version, mode):
    class Handler(BaseHTTPRequestHandler):
        def respond(self, status, payload):
            body = json.dumps(payload).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path == "/healthz":
                self.respond(200, {"status": "alive"})
            elif self.path == "/readyz":
                if mode == "not_ready":
                    self.respond(503, {"status": "not_ready", "version": version})
                else:
                    self.respond(200, {"status": "ready", "version": version})
            elif self.path == "/api/version":
                observed_version = "0.0.0" if mode == "wrong_version" else version
                message = "unexpected-response" if mode == "functional_failure" else "northstar-service"
                self.respond(200, {"version": observed_version, "message": message})
            else:
                self.respond(404, {"status": "not-found"})
    return Handler


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--config", type=Path, required=True)
    args = parser.parse_args()
    config = json.loads(args.config.read_text(encoding="utf-8"))
    version = config["version"]
    mode = config["mode"]
    if mode == "startup_failure":
        raise SystemExit("Simulated application startup failure")
    with ThreadingHTTPServer(("127.0.0.1", args.port), handler_for(version, mode)) as server:
        server.serve_forever()


if __name__ == "__main__":
    main()
