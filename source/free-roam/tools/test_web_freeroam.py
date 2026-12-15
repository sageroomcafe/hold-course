"""Headless Chromium check of the Hold Course FREE ROAM web build (mobile touch, Pixel 7 by default).
Usage: test_web_freeroam.py URL [pixel|iphone|desktop|all]
URL = folder URL ending in / or index.html. Uses window.holdCourse published by the game."""
import sys, time, json, math, os
from playwright.sync_api import sync_playwright

URL = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8061/index.html"
BASE = URL.split("?")[0]
OUT = "/workspace/lumenforge/projects/hold-course/build-freeroam/screens"
ARGS = ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--autoplay-policy=no-user-gesture-required"]
CHROME = "/usr/bin/google-chrome"

def state(page):
    return page.evaluate("window.holdCourse || null")

def wait_state(page, pred, timeout=30):
    t0 = time.time()
    while time.time() - t0 < timeout:
        s = state(page)
        if s and pred(s):
            return s
        time.sleep(0.1)
    return state(page)

class Ptr:
    def __init__(self, page, ctx, mobile):
        self.page, self.mobile = page, mobile
        self.cdp = ctx.new_cdp_session(page) if mobile else None
    def down(self, x, y):
        if self.mobile: self.cdp.send("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [{"x": x, "y": y, "id": 1}]})
        else: self.page.mouse.move(x, y); self.page.mouse.down()
    def move(self, x, y):
        if self.mobile: self.cdp.send("Input.dispatchTouchEvent", {"type": "touchMove", "touchPoints": [{"x": x, "y": y, "id": 1}]})
        else: self.page.mouse.move(x, y)
    def up(self):
        if self.mobile: self.cdp.send("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
        else: self.page.mouse.up()

def tap(ptr, fr, vw, vh):
    ptr.down(fr[0] * vw, fr[1] * vh); time.sleep(0.1); ptr.up()

def steer_hold(page, ptr, cx, cy, dx, dy, secs):
    s0 = state(page)
    ptr.down(cx, cy)
    for i in range(1, 6):
        time.sleep(0.05); ptr.move(cx + dx * i / 5, cy + dy * i / 5)
    t0 = time.time(); held = False; peak = {"yawRate": 0.0, "pitchRate": 0.0, "assistYaw": 0.0}; t80 = None
    while time.time() - t0 < secs:
        s = state(page)
        if s:
            held = held or bool(s["holding"])
            for k in peak:
                if abs(s.get(k, 0)) > abs(peak[k]): peak[k] = s.get(k, 0)
        time.sleep(0.1)
    s1 = state(page)
    ptr.up()
    return s0, s1, held, peak

def fly_portals(page, ptr, cx, cy, full, secs, need_hits):
    """closed-loop: steer toward the guided ring using its position in the ship's frame"""
    s = state(page); h0 = s["portalsHit"]; t0 = time.time(); min_lit = s["portalsLit"]
    ptr.down(cx, cy); dbg = [0]
    while time.time() - t0 < secs:
        s = state(page)
        if s: min_lit = min(min_lit, s["portalsLit"])
        if s and s["portalsHit"] - h0 >= need_hits:
            break
        if s and os.environ.get("HC_DEBUG") and time.time() - dbg[0] > 6:
            dbg[0] = time.time(); print(f"  bot t={time.time()-t0:.0f} hits={s['portalsHit']} tgt={s['targetIndex']} d={s['tgtDist']:.0f} lit={s['portalsLit']} pitch={s['pitch']:.2f} yr={s['yawRate']:.2f} r={s['distFromCentre']:.0f} fps={s['fps']}", flush=True)
        if s and s.get("target"):
            lx, ly, lz = s["tgtX"], s["tgtY"], s["tgtZ"]
            ax = math.atan2(lx, -lz); ay = math.atan2(ly, math.hypot(lx, lz))
            if abs(ax) > 1.1 and s["tgtDist"] < 70: ax = 0.0   # ring close beside us: fly on, then loop back
            # 2026-12-15: steering is now 1:1 with the thumb and there is NO aim help / auto-level while
            # touching, so the bot needs a higher gain and less damping than before (yawRate > 0 = turning left)
            sx = ax * 4.0 + s["yawRate"] * 0.3
            sy = ay * 4.0 - s["pitchRate"] * 0.3
            l = math.hypot(sx, sy)
            if l > 0.95: sx, sy = sx / l * 0.95, sy / l * 0.95
            ptr.move(cx + sx * full, cy - sy * full)
        time.sleep(0.05)
    ptr.up()
    s = state(page); s["minLit"] = min_lit
    return s["portalsHit"] - h0, s, time.time() - t0

def watch_view(page, want, timeout=6):
    t0 = time.time(); mids = 0; last = None
    while time.time() - t0 < timeout:
        s = state(page)
        if s:
            last = s
            if 0.02 < s["viewBlend"] < 0.98: mids += 1
            if s["view"] == want and not s["viewTransition"]:
                break
        time.sleep(0.05)
    return last, mids

def fps_probe(page):
    return page.evaluate("""new Promise(r=>{let n=0,t0=performance.now();function f(){n++; if(performance.now()-t0<3000) requestAnimationFrame(f); else r(n/3)} requestAnimationFrame(f)})""")

def run(p, name, device, mobile):
    b = p.chromium.launch(executable_path=CHROME, args=ARGS)
    ctx = b.new_context(**device)
    page = ctx.new_page()
    errors, logs = [], []
    page.on("console", lambda m: (logs.append(f"{m.type}: {m.text}"), errors.append(m.text) if m.type == "error" else None))
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.goto(BASE)
    boot = wait_state(page, lambda s: s["state"] == "attract", 120)
    time.sleep(1.5)
    page.screenshot(path=f"{OUT}/{name}-start.png")
    vw, vh = page.viewport_size["width"], page.viewport_size["height"]
    cx, cy = vw / 2, vh / 2
    full = min(vw, vh) * 0.17 / 1.6
    ptr = Ptr(page, ctx, mobile)
    C, R = {}, {"name": name}
    C["boot (attract state, free-roam build)"] = bool(boot and boot["state"] == "attract" and boot.get("mode") == "freeroam")
    C["20 portals in the sky"] = boot and boot["portalsTotal"] == 20 and boot["portalsLit"] == 20
    s = state(page)
    tap(ptr, s["pickCockpit"], vw, vh); time.sleep(1.2); a = state(page)
    C["start picker: COCKPIT selects cockpit, stays on start screen"] = a["view"] == "cockpit" and a["state"] == "attract"
    tap(ptr, a["pickChase"], vw, vh); time.sleep(1.2); a = state(page)
    C["start picker: CHASE selects chase, stays on start screen"] = a["view"] == "chase" and a["state"] == "attract"
    tap(ptr, [0.5, 0.5], vw, vh)
    s = wait_state(page, lambda s: s["state"] == "flying", 10)
    C["flying after tap"] = s["state"] == "flying"
    z0 = s["z"]; time.sleep(1.0)
    # ---- touch-drag steering: right / left = turn, up / down = climb / dive
    r0, r1, heldR, pr = steer_hold(page, ptr, cx, cy, full * 0.8, 0, 1.5)
    page.screenshot(path=f"{OUT}/{name}-turn.png")
    time.sleep(0.8)
    l0, l1, heldL, pl = steer_hold(page, ptr, cx, cy, -full * 0.8, 0, 1.5)
    time.sleep(0.8)
    u0, u1, _, pu = steer_hold(page, ptr, cx, cy, 0, -full * 0.8, 1.2)
    time.sleep(0.8)
    d0_, d1_, _, pd = steer_hold(page, ptr, cx, cy, 0, full * 0.8, 1.6)
    rel0 = state(page); time.sleep(8.0); rel1 = state(page)
    R["steer"] = {"right_peak": pr, "left_peak": pl, "up_peak": pu, "down_peak": pd,
                  "yaw": [r0["yaw"], r1["yaw"], l0["yaw"], l1["yaw"]], "pitch": [u0["pitch"], u1["pitch"], d0_["pitch"], d1_["pitch"]],
                  "release": [[rel0["yawRate"], rel0["pitch"]], [rel1["yawRate"], rel1["pitch"], rel1.get("assistYaw")]]}
    C["touch hold registered"] = heldR or heldL
    C["no aim help while the finger is down"] = max(abs(x["assistYaw"]) for x in (pr, pl, pu, pd)) < 1e-6
    C["drag right turns right (yaw rate < 0)"] = pr["yawRate"] < -0.2
    C["drag left turns left (yaw rate > 0)"] = pl["yawRate"] > 0.2
    C["drag up climbs (pitch rate > 0)"] = pu["pitchRate"] > 0.15
    C["drag down dives (pitch rate < 0)"] = pd["pitchRate"] < -0.15
    C["release: turn eases out, nose levels"] = abs(rel1["yawRate"] - rel1.get("assistYaw", 0)) < 0.1 and abs(rel1["pitch"]) < 0.12
    C["ship moves through the world"] = math.dist([s["x"], s["y"], z0], [rel1["x"], rel1["y"], rel1["z"]]) > 40
    # ---- fly to rings (closed loop on the guided ring)
    hits, s, took = fly_portals(page, ptr, cx, cy, full, 240, 4)
    page.screenshot(path=f"{OUT}/{name}-portals.png")
    R["portals"] = {"hits": hits, "secs": round(took, 1), "score": s["score"], "combo": s["combo"], "lit": s["portalsLit"], "minLit": s["minLit"],
                    "kindHist": s["kindHist"], "noteHist": s["noteHist"]}
    C["portals reachable by touch steering (4 flown)"] = hits >= 4
    C["score increased"] = s["score"] > 0
    C["flown rings rest (fewer glowing)"] = s["minLit"] < 20
    kh = s["kindHist"]
    C["portal sound: tone + pass-through SFX both play, never 3 of a kind"] = "tone" in kh and "sfx" in kh and all(not (kh[i] == kh[i+1] == kh[i+2]) for i in range(len(kh) - 2))
    nh = s["noteHist"]
    C["portal tones: no note repeats back-to-back"] = len(nh) >= 1 and all(a != b for a, b in zip(nh, nh[1:]))
    C["no fail state (still flying, no crashes)"] = s["state"] == "flying" and s["crashes"] == 0
    # ---- view toggle
    s = state(page)
    tap(ptr, s["viewBtn"], vw, vh); hold_after = state(page)
    v, mids = watch_view(page, "cockpit")
    C["VIEW: chase -> cockpit (smooth)"] = v["view"] == "cockpit" and v["viewInside"] and mids >= 1
    C["VIEW tap does not start a steering drag"] = not hold_after["holding"] and not v["holding"]
    page.screenshot(path=f"{OUT}/{name}-cockpit.png")
    r0, r1, _, pr = steer_hold(page, ptr, cx, cy, full * 0.8, 0, 1.2)
    C["cockpit: drag steers"] = pr["yawRate"] < -0.2
    dc0 = state(page)["distance"]
    hits_c, s, _ = fly_portals(page, ptr, cx, cy, full, 120, 1)
    R["cockpit_hits"] = hits_c; R["cockpit_dist"] = s["distance"] - dc0
    C["cockpit: flight segment flown in cockpit view (ring or 300 m)"] = s["view"] == "cockpit" and s["state"] == "flying" and (hits_c >= 1 or s["distance"] - dc0 > 300)
    s = state(page); tap(ptr, s["viewBtn"], vw, vh)
    v, mids = watch_view(page, "chase")
    C["VIEW: cockpit -> chase (smooth)"] = v["view"] == "chase" and not v["viewInside"] and mids >= 1
    R["fps_flying_raf"] = fps_probe(page); R["fps_flying_godot"] = state(page)["fps"]
    R["tones_built"] = (state(page)["toneBuffers"], state(page)["toneJobs"])
    # ---- soft boundary: start at the edge facing out, hands off
    page.goto(BASE + "?edge"); wait_state(page, lambda s: s["state"] == "attract", 120); time.sleep(1.0)
    tap(ptr, [0.5, 0.5], vw, vh); wait_state(page, lambda s: s["state"] == "flying", 10)
    t0 = time.time(); maxr = 0; tb = False; guide = False; r_end = None
    while time.time() - t0 < 60:
        s = state(page); maxr = max(maxr, s["distFromCentre"]); tb = tb or s["turningBack"]; guide = guide or s["guideShown"]
        if tb and s["distFromCentre"] < maxr - 25: break
        time.sleep(0.2)
    page.screenshot(path=f"{OUT}/{name}-edge.png")
    s = state(page)
    R["edge"] = {"maxDist": round(maxr, 1), "endDist": round(s["distFromCentre"], 1), "area": s["areaRadius"], "secs": round(time.time() - t0, 1)}
    C["soft boundary turns you back (no wall, no fail)"] = tb and maxr < s["areaRadius"] + 40 and s["distFromCentre"] < maxr - 20 and s["state"] == "flying"
    C["off-screen guide arrow shows when ring is behind"] = guide
    # ---- landmarks: start inside each zone
    zones = {}
    for zid, zname in [("nebula", "NEBULA"), ("rings", "RING FIELD"), ("quiet", "THE QUIET")]:
        page.goto(BASE + "?at=" + zid); wait_state(page, lambda s: s["state"] == "attract", 120); time.sleep(0.5)
        tap(ptr, [0.5, 0.5], vw, vh)
        s = wait_state(page, lambda s: s["state"] == "flying" and s["zone"] == zname, 25)
        zones[zid] = s["zone"]
        time.sleep(1.0)
        page.screenshot(path=f"{OUT}/{name}-zone-{zid}.png")
    R["zones"] = zones
    C["landmark zones recognised (nebula, ring field, the quiet)"] = zones == {"nebula": "NEBULA", "rings": "RING FIELD", "quiet": "THE QUIET"}
    # ---- remembered view
    s = state(page); tap(ptr, s["viewBtn"], vw, vh); vv, _ = watch_view(page, "cockpit"); R["view_before_reload"] = vv["view"]
    time.sleep(4.0)
    page.goto(BASE); re = wait_state(page, lambda s: s["state"] == "attract", 120)
    re = wait_state(page, lambda s: s["view"] == "cockpit", 15)
    C["view remembered after reload (cockpit)"] = re["view"] == "cockpit"
    tap(ptr, re["pickChase"], vw, vh); time.sleep(1.5)
    R["fps_start_raf"] = fps_probe(page)
    C["zero console errors"] = len(errors) == 0
    R["errors"] = errors[:10]
    b.close()
    print(json.dumps(R, indent=1))
    print("console tail:", "\n".join(logs[-6:]))
    for k, val in C.items():
        print(("PASS " if val else "FAIL ") + name + ": " + k)
    return all(bool(v) for v in C.values())

with sync_playwright() as p:
    which = sys.argv[2] if len(sys.argv) > 2 else "pixel"
    ok = []
    if which in ("all", "pixel"):
        ok.append(run(p, "mobile-pixel7", {**p.devices["Pixel 7"]}, True))
    if which in ("all", "iphone"):
        ok.append(run(p, "mobile-iphone13", {k: v for k, v in p.devices["iPhone 13"].items() if k != "default_browser_type"}, True))
    if which in ("all", "desktop"):
        ok.append(run(p, "desktop", {"viewport": {"width": 1280, "height": 720}}, False))
    print("OVERALL:", "PASS" if ok and all(ok) else "FAIL")
    sys.exit(0 if ok and all(ok) else 1)
