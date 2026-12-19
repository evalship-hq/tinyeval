"""For test.sh: an HTTP server that keeps each POST as a line of JSON in argv[1] and writes its port to argv[2]."""
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"])).decode("utf-8")
        seen = {"path": self.path, "auth": self.headers.get("Authorization"), "ua": self.headers.get("User-Agent"),
                "type": self.headers.get("Content-Type"), "body": json.loads(body)}
        with open(sys.argv[1], "a", encoding="utf-8") as f:
            f.write(json.dumps(seen, ensure_ascii=False) + "\n")
        denied = self.path == "/denied"
        self.send_response(401 if denied else 200)
        self.end_headers()
        self.wfile.write(b"no key" if denied else b"ok")

    def log_message(self, *args):
        pass


server = HTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[2], "w") as f:
    f.write(str(server.server_port))
server.serve_forever()
