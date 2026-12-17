#!/usr/bin/env python3
"""Telemetry against a local listener only, with a throwaway HOME. usage: telemetry.py BINARY"""
import http.server, json, os, socket, subprocess, sys, tempfile, threading, time

B = sys.argv[1]
got, fail = [], 0


class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        got.append(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))
        self.send_response(204)
        self.end_headers()

    def log_message(self, *a):
        pass


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
url = "http://127.0.0.1:%d/t" % srv.server_port
clean = {k: v for k, v in os.environ.items() if k not in (
    "TERROIR_TELEMETRY", "DO_NOT_TRACK", "CI", "CONTINUOUS_INTEGRATION", "GITHUB_ACTIONS", "GITLAB_CI",
    "BUILDKITE", "JENKINS_URL", "TF_BUILD", "CIRCLECI", "XDG_CONFIG_HOME")}


def run(args, home, **env):
    e = dict(clean, HOME=home, TERROIR_TELEMETRY_URL=url)
    e.update(env)
    return subprocess.run([B] + args, capture_output=True, text=True, env=e, cwd=home, timeout=30)


def ok(name, cond):
    global fail
    print(("ok   " if cond else "FAIL ") + "telemetry " + name)
    fail |= not cond


h = tempfile.mkdtemp()
pass
BAKE = ["gen", "--size", "4", "--iterations", "2", "--out", "o"]
a = run(BAKE, h)
b = run(BAKE, h)
c = run(["gen", "--size", "4", "--iterations", "1", "--out", "/proc/nope"], h)
time.sleep(0.3)
ok("events", [(x["event"], x["verb"], x["exit_class"]) for x in got] == [("install", "gen", 0), ("run", "gen", 0), ("error", "gen", 90)])
ok("allow-list only", all(set(x) == {"tool", "version", "event", "verb", "os", "arch", "exit_class", "ts"} for x in got))
ok("notice once, on stderr", "[telemetry]" in a.stderr and "[telemetry]" not in b.stderr and "[telemetry]" not in a.stdout)
ok("stdout is one JSON line", json.loads(a.stdout)["ok"])
got.clear()
for env in ({"DO_NOT_TRACK": "1"}, {"TERROIR_TELEMETRY": "0"}, {"CI": "true"}):
    run(BAKE, h, **env)
for args in (["version"], ["guide"], ["help-json"], ["frob"], ["telemetry"]):
    run(args, h)
run(["telemetry", "--off"], h)
run(BAKE, h)
time.sleep(0.3)
ok("off switches and quiet verbs send nothing", got == [])
d = json.loads(run(["telemetry"], h).stdout)["data"]
ok("command shows state", d["enabled"] is False and d["install_id"] is None and d["next_payload"]["tool"] == "terroir")
run(["telemetry", "--on"], h)
silent = socket.socket()
silent.bind(("127.0.0.1", 0))
silent.listen()
t = time.time()
r = run(BAKE, h, TERROIR_TELEMETRY_URL="http://127.0.0.1:%d/t" % silent.getsockname()[1])
ok("a silent collector costs at most ~2 s (%.1f)" % (time.time() - t), r.returncode == 0 and time.time() - t < 3)
sys.exit(fail)
