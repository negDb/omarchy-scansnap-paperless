#!/usr/bin/env python3
"""Tiny Paperless-ngx stand-in for uploader tests.

Endpoints:
  GET  /api/
  GET  /api/tags/?name__iexact=
  GET  /api/correspondents/?name__iexact=
  GET  /api/document_types/?name__iexact=
  POST /api/documents/post_document/
  GET  /api/tasks/?task_id=
"""
from __future__ import annotations

import json
import os
import threading
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse


TAGS = {"inbox": 11, "scan": 12}
CORRESPONDENTS = {"fujitsu": 21}
DOCUMENT_TYPES = {"letter": 31}


class State:
    def __init__(self) -> None:
        self.lock = threading.Lock()
        self.token = os.environ.get("MOCK_TOKEN", "testtoken123")
        self.post_status = int(os.environ.get("MOCK_POST_STATUS", "200"))
        self.post_body = os.environ.get("MOCK_POST_BODY", "")
        self.task_status = os.environ.get("MOCK_TASK_STATUS", "SUCCESS")
        self.task_result = os.environ.get("MOCK_TASK_RESULT", "Success.")
        self.api_shape = os.environ.get("MOCK_API_SHAPE", "2").strip()
        self.uploads: list[dict] = []
        self.last_auth = ""
        self.tasks: dict[str, dict] = {}


STATE = State()


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt: str, *args) -> None:  # noqa: A003
        return

    def _auth_ok(self) -> bool:
        header = self.headers.get("Authorization", "")
        STATE.last_auth = header
        return header == f"Token {STATE.token}"

    def _send(self, code: int, body, content_type: str = "application/json") -> None:
        data = body if isinstance(body, (bytes, bytearray)) else (
            body.encode() if isinstance(body, str) else json.dumps(body).encode()
        )
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self) -> None:  # noqa: N802
        parsed = urlparse(self.path)
        if not self._auth_ok():
            self._send(401, {"detail": "Invalid token."})
            return
        if parsed.path.rstrip("/") == "/api":
            self._send(200, {"documents": "/api/documents/"})
            return
        qs = parse_qs(parsed.query)
        name = (qs.get("name__iexact") or [""])[0].strip().lower()
        if parsed.path.rstrip("/") == "/api/tags":
            self._list(TAGS, name)
            return
        if parsed.path.rstrip("/") == "/api/correspondents":
            self._list(CORRESPONDENTS, name)
            return
        if parsed.path.rstrip("/") == "/api/document_types":
            self._list(DOCUMENT_TYPES, name)
            return
        if parsed.path.rstrip("/") == "/api/tasks":
            task_id = (qs.get("task_id") or [""])[0]
            with STATE.lock:
                task = STATE.tasks.get(task_id)
            if not task:
                if STATE.api_shape == "3":
                    self._send(200, {"count": 0, "next": None, "previous": None, "results": []})
                else:
                    self._send(200, [])
                return
            if STATE.api_shape == "3":
                self._send(200, {"count": 1, "next": None, "previous": None, "results": [task]})
            else:
                self._send(200, [task])
            return
        self._send(404, {"detail": "not found"})

    def _list(self, table: dict, name: str) -> None:
        if name and name in table:
            self._send(200, {"count": 1, "results": [{"id": table[name], "name": name}]})
        else:
            self._send(200, {"count": 0, "results": []})

    def do_POST(self) -> None:  # noqa: N802
        parsed = urlparse(self.path)
        length = int(self.headers.get("Content-Length", "0") or 0)
        body = self.rfile.read(length) if length else b""
        if parsed.path.rstrip("/") != "/api/documents/post_document":
            self._send(404, {"detail": "not found"})
            return
        if not self._auth_ok():
            self._send(401, {"detail": "Invalid token."})
            return
        if STATE.post_status != 200:
            payload = STATE.post_body or json.dumps({"detail": "error"})
            self._send(STATE.post_status, payload)
            return
        task_id = str(uuid.uuid4())
        with STATE.lock:
            STATE.uploads.append(
                {
                    "content_type": self.headers.get("Content-Type", ""),
                    "body": body.decode("latin1", "replace"),
                    "task_id": task_id,
                }
            )
            if STATE.api_shape == "3":
                result_data = {"document_id": 4058}
                if STATE.task_result and STATE.task_result != "Success.":
                    result_data = {"error": STATE.task_result, "message": STATE.task_result}
                STATE.tasks[task_id] = {
                    "id": 5449,
                    "task_id": task_id,
                    "task_type": "consume_file",
                    "trigger_source": "api_upload",
                    "status": STATE.task_status,
                    "status_display": STATE.task_status.title(),
                    "result_data": result_data,
                    "related_document_ids": [4058] if STATE.task_status.lower() in {"success", "successful"} else [],
                    "acknowledged": False,
                    "owner": 6,
                }
            else:
                STATE.tasks[task_id] = {
                    "task_id": task_id,
                    "status": STATE.task_status,
                    "result": STATE.task_result,
                    "related_document": "99",
                }
        self._send(200, json.dumps(task_id))


def main() -> None:
    host = os.environ.get("MOCK_HOST", "127.0.0.1")
    port = int(os.environ.get("MOCK_PORT", "0"))
    server = ThreadingHTTPServer((host, port), Handler)
    actual_port = server.server_address[1]
    port_file = os.environ.get("MOCK_PORT_FILE")
    if port_file:
        with open(port_file, "w", encoding="utf-8") as fh:
            fh.write(str(actual_port))
    print(actual_port, flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
