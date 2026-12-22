#!/usr/bin/env python3
"""Drives terroir-view with REAL X input (XTEST key, button and pointer events) on a private virtual display (Xvfb) and checks what it did through --state.
usage: test_controls.py WORLD_DIR [path/to/terroir-view]      needs Xvfb and python-xlib. Never touches the real display."""
import json, math, os, signal, subprocess, sys, tempfile, time
from Xlib import X, XK, display
from Xlib.ext import xtest

world = sys.argv[1]
viewer = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "terroir-view")
DISP = ":97"
tmp = tempfile.mkdtemp()
state = os.path.join(tmp, "state.json")
xv = subprocess.Popen(["Xvfb", DISP, "-screen", "0", "1280x720x24", "-nolisten", "tcp"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
fails, rows = 0, []
def check(name, ok, detail=""):
    global fails
    rows.append(("ok  " if ok else "FAIL") + " " + name + (("  " + detail) if detail else ""))
    if not ok: fails += 1
proc = None
try:
    for _ in range(50):
        try: d = display.Display(DISP); break
        except Exception: time.sleep(0.1)
    else: raise SystemExit("no virtual display")
    env = dict(os.environ, DISPLAY=DISP, LIBGL_ALWAYS_SOFTWARE="1")
    proc = subprocess.Popen([viewer, world, "--size", "1280x720", "--state", state, "--mid-range", "300", "--far-range", "600"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    root = d.screen().root
    def find():
        for w in root.query_tree().children:
            try:
                n = w.get_wm_name()
                if n and "terroir-view" in n: return w
            except Exception: pass
    win = None
    for _ in range(300):
        win = find()
        if win: break
        time.sleep(0.1)
    if not win: raise SystemExit("the viewer window did not appear")
    win.set_input_focus(X.RevertToParent, X.CurrentTime); d.sync()
    def st():
        for _ in range(20):
            try: return json.load(open(state))
            except Exception: time.sleep(0.05)
        raise SystemExit("no state file")
    def wait_frames(n=12):
        f = st()["frame"]
        for _ in range(400):
            if st()["frame"] >= f + n: return st()
            time.sleep(0.02)
        return st()
    def key(sym, down):
        kc = d.keysym_to_keycode(sym)
        xtest.fake_input(d, X.KeyPress if down else X.KeyRelease, kc); d.sync()
    def hold(syms, secs):
        # a key is held until the viewer has drawn at least 6 frames (and secs have passed): on a loaded machine one frame can outlast a fixed hold,
        # and a press and release inside one frame are never seen. The time is the viewer's own clock ("t").
        s0 = wait_frames(); f0 = s0["frame"]
        for s in syms: key(s, True)
        t0 = time.time()
        while True:
            s1 = st()
            if time.time() - t0 >= secs and s1["frame"] >= f0 + 6: break
            time.sleep(0.02)
        for s in reversed(syms): key(s, False)
        time.sleep(0.15)
        return s0, s1, s1["t"] - s0["t"]
    def tap(sym):
        key(sym, True); time.sleep(0.06); key(sym, False); wait_frames(8)
    def move(s0, s1): return math.hypot(s1["x"] - s0["x"], s1["y"] - s0["y"])
    time.sleep(1.0); s = wait_frames(20)
    check("the window renders frames", s["frame"] > 20, "frame %d" % s["frame"])
    check("the viewer owns the keyboard focus", d.get_input_focus().focus.id == win.id)

    # moving: yaw is pi at the start, so forward is north (map y decreasing) and the camera pitches down
    a, b, dt = hold([XK.XK_w], 0.6)
    fwd = move(a, b)
    check("W moves forward (north) and down along the pitch", b["y"] < a["y"] - 50 and b["alt"] < a["alt"], "moved %.0f m in %.2f s, alt %.0f -> %.0f" % (fwd, dt, a["alt"], b["alt"]))
    a2, b2, _ = hold([XK.XK_s], 0.6)
    check("S moves back", b2["y"] > a2["y"] + 50)
    a, b, _ = hold([XK.XK_d], 0.5)
    check("D strafes east", b["x"] > a["x"] + 50 and abs(b["y"] - a["y"]) < 0.3 * abs(b["x"] - a["x"]) + 5)
    a, b, _ = hold([XK.XK_a], 0.5)
    check("A strafes west", b["x"] < a["x"] - 50)
    a, b, _ = hold([XK.XK_e], 0.4)
    check("E goes up", b["alt"] > a["alt"] + 30, "%.0f -> %.0f" % (a["alt"], b["alt"]))
    a, b, _ = hold([XK.XK_q], 0.4)
    check("Q goes down", b["alt"] < a["alt"] - 30)

    # speed modifiers over the same time
    tap(XK.XK_o); time.sleep(0.2)   # overview: from 52 km, so nothing clamps against the ground
    ov = wait_frames()
    check("O jumps to the overview", ov["alt"] > 0.9 * json.load(open(os.path.join(world, "world.json")))["size_m"] and ov["pitch"] < -1.3, "alt %.0f pitch %.2f" % (ov["alt"], ov["pitch"]))
    a, b, t1 = hold([XK.XK_a], 0.5); base = move(a, b) / t1
    a, b, t2 = hold([XK.XK_Shift_L, XK.XK_a], 0.5); fast = move(a, b) / t2
    a, b, t3 = hold([XK.XK_Control_L, XK.XK_a], 0.4); ludicrous = move(a, b) / t3
    check("Shift is about 8 times faster", 5.0 < fast / max(base, 1e-6) < 11.0, "x%.1f (%.0f -> %.0f m/s)" % (fast / max(base, 1e-6), base, fast))
    check("Ctrl is about 40 times faster", 25.0 < ludicrous / max(base, 1e-6) < 55.0, "x%.1f" % (ludicrous / max(base, 1e-6)))

    # wheel: buttons 4 (up) and 5 (down), 1.25 per notch
    s0 = wait_frames()
    for _ in range(3):
        xtest.fake_input(d, X.ButtonPress, 4); xtest.fake_input(d, X.ButtonRelease, 4); d.sync(); time.sleep(0.12)
    s1 = wait_frames()
    check("wheel up raises the speed by 1.25 a notch", abs(s1["speed"] / s0["speed"] - 1.25 ** 3) < 0.25, "%.0f -> %.0f" % (s0["speed"], s1["speed"]))
    for _ in range(6):
        xtest.fake_input(d, X.ButtonPress, 5); xtest.fake_input(d, X.ButtonRelease, 5); d.sync(); time.sleep(0.12)
    s2 = wait_frames()
    check("wheel down lowers it", s2["speed"] < s1["speed"])

    # mouse look: relative pointer motion is 0.0025 rad a pixel (cursor is disabled, so GLFW reads raw deltas)
    y0 = wait_frames()["yaw"]
    for _ in range(10):
        xtest.fake_input(d, X.MotionNotify, True, x=20, y=0); d.sync(); time.sleep(0.03)
    y1 = wait_frames()["yaw"]
    check("mouse right turns the camera right (yaw decreases)", y1 < y0 - 0.1, "yaw %.2f -> %.2f for 200 px (expect about -0.5)" % (y0, y1))
    p0 = wait_frames()["pitch"]
    for _ in range(10):
        xtest.fake_input(d, X.MotionNotify, True, x=0, y=-20); d.sync(); time.sleep(0.03)
    p1 = wait_frames()["pitch"]
    check("mouse up looks up", p1 > p0 + 0.1, "pitch %.2f -> %.2f" % (p0, p1))
    for _ in range(40):
        xtest.fake_input(d, X.MotionNotify, True, x=0, y=-40); d.sync(); time.sleep(0.01)
    check("pitch stops short of straight up", wait_frames()["pitch"] <= 1.56)

    # toggles
    base = wait_frames()
    for name, sym, field in [("N names", XK.XK_n, "names"), ("L lots", XK.XK_l, "lots"), ("P props", XK.XK_p, "props"), ("H help", XK.XK_h, "help"), ("G stay above ground", XK.XK_g, "stay_up")]:
        v0 = st()[field]; tap(sym); v1 = wait_frames(10)[field]; tap(sym); v2 = wait_frames(10)[field]
        check(name + " toggles and toggles back", v1 != v0 and v2 == v0, "%s -> %s -> %s" % (v0, v1, v2))

    # Esc quits
    key(XK.XK_Escape, True); time.sleep(0.05); key(XK.XK_Escape, False)
    for _ in range(100):
        if proc.poll() is not None: break
        time.sleep(0.1)
    check("Esc quits the viewer", proc.poll() is not None)
finally:
    if proc and proc.poll() is None: proc.terminate()
    xv.terminate()
print("\n".join(rows))
print("%d checks, %d failed" % (len(rows), fails))
sys.exit(1 if fails else 0)
