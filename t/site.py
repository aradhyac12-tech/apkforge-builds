# Stands in for APKForge: gives the keys for encrypting, like the real address does.
import http.server, json, os, sys
N = sys.argv[1]; K = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "keys.json")))[N]
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(s):
        b = json.loads(s.rfile.read(int(s.headers["content-length"]))); open("/home/runner/site.log", "a").write(json.dumps({**b, "token": "-"}) + "\n")
        o = {"ok": True, "uploads": {}, "seal": {f: K[f] for f in b["files"]}} if b.get("action") == "sign" else {"ok": True, "status": "in_progress"}
        d = json.dumps(o).encode(); s.send_response(200); s.send_header("content-length", str(len(d))); s.end_headers(); s.wfile.write(d)
    def log_message(s, *a): pass
http.server.HTTPServer(("127.0.0.1", 8099), H).serve_forever()
