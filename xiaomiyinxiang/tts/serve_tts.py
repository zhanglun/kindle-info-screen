import http.server
import socketserver
from datetime import datetime
from pathlib import Path

LOG = Path(__file__).parent / "server_log.txt"


class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):
        try:
            with open(LOG, "a", encoding="utf-8") as f:
                f.write(f"{datetime.now():%H:%M:%S} {fmt % args}\n")
        except Exception:
            pass


socketserver.TCPServer.allow_reuse_address = True
with socketserver.TCPServer(("192.168.1.4", 8999), H) as httpd:
    httpd.serve_forever()
