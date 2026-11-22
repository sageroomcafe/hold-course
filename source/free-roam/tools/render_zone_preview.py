#!/usr/bin/env python3
"""FREE ROAM zone sound-mood preview (2026-11-22): open sky -> nebula -> ring field -> the quiet,
with the per-zone drone/wind shifts (ZONE_SOUND_MOOD) applied. Based on the v2 portal preview renderer.
Original header: Listening preview of the Hold Course portal tones (2026-11-01, v2 "fluffy" pass).
Recreated after the box reset. Uses the GAME'S OWN synthesis: Godot headless runs
build/tools/preview_dump.gd, which builds game/scripts/portal_tones.gd exactly as at startup,
simulates a run (portal every 1.3 s, combo rising, 2 misses, drone underneath) in record mode
and writes every buffer + the event log. This script mixes those events the way the web build
plays them (pitch_scale = resampling, volume_db, steal fades, drone volume automation).

  python3 build/tools/render_portal_preview.py OUT_BASENAME [--old OLD_portal_tones.gd]
writes OUT_BASENAME.wav + .mp3 and prints EBU R128 loudness / true peak (ffmpeg ebur128).
Needs: godot (/home/box/bin/godot), numpy, ffmpeg."""
import sys, os, json, subprocess, wave, re, tempfile
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.normpath(os.path.join(HERE, "..", "..", "game-freeroam"))
GODOT = os.environ.get("GODOT", "/home/box/bin/godot")
SR = 48000

def read_wav(p):
    with wave.open(p) as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32767.0
        x = x.reshape(-1, w.getnchannels())
        if x.shape[1] == 1:
            x = np.repeat(x, 2, axis=1)   # mono buffers play centred
        return x, w.getframerate()

def place(out, buf, rate, t0, pitch, gain_fn, t_stop=None, loop=False):
    """resample buf (linear, like Web Audio playbackRate) into out starting at t0 seconds"""
    i0 = int(round(t0 * SR))
    length = len(buf) / (rate * pitch)
    i1 = len(out) if loop else min(len(out), i0 + int(length * SR))
    if t_stop is not None:
        i1 = min(i1, int(t_stop * SR))
    if i1 <= i0:
        return
    t = (np.arange(i0, i1) - i0) / SR
    pos = t * rate * pitch
    if loop:
        pos = np.mod(pos, len(buf))
        ext = np.vstack([buf, buf[:1]])
    else:
        ext = np.vstack([buf, np.zeros((1, buf.shape[1]))])
        pos = np.minimum(pos, len(buf) - 1)
    k = np.floor(pos).astype(int); f = (pos - k)[:, None]
    out[i0:i1] += (ext[k] * (1 - f) + ext[k + 1] * f) * gain_fn(t0 + t)[:, None]

def db2(x):
    return 10.0 ** (np.asarray(x) / 20.0)

def render_new(tmp):
    subprocess.run([GODOT, "--headless", "--fixed-fps", "60", "--disable-vsync", "--path", GAME,
                    "-s", "../build-freeroam/tools/preview_zones_dump.gd", "--", tmp], check=True, capture_output=True)
    meta = json.load(open(os.path.join(tmp, "events.json")))
    bufs = {k: read_wav(os.path.join(tmp, k + ".wav")) for k in meta["buffers"]}
    out = np.zeros((int(meta["length"] * SR), 2))
    ev = meta["events"]
    # per player: list of (start, buf, pitch, db, fade_t, fade_dur, stop_t)
    voices = []; cur = {}
    for e in ev:
        if e["type"] == "play":
            p = int(e["p"])
            if p in cur: cur[p]["stop"] = min(cur[p]["stop"] or 1e9, e["t"])
            v = {"t": e["t"], "buf": e["buf"], "pitch": e["pitch"], "db": e["db"], "fade": None, "stop": None}
            cur[p] = v; voices.append(v)
        elif e["type"] == "fade":
            v = cur.get(int(e["p"]))
            if v and v["fade"] is None:
                v["fade"] = (e["t"], e["dur"]); v["stop"] = e["t"] + e["dur"]
    only = os.environ.get("HC_PREVIEW_ONLY", "")   # "tones" / "drone": render one part (analysis)
    # "sfx" = pass-through SFX only, "music" = melody tones only, "tones" = both
    sel = {"drone": lambda b: False, "sfx": lambda b: b.startswith("sfx"), "music": lambda b: not b.startswith("sfx")}.get(only, lambda b: True)
    for v in [v for v in voices if sel(v["buf"])]:
        b, r = bufs[v["buf"]]
        def g(t, v=v):
            d = np.full_like(t, v["db"])
            if v["fade"]:
                ft, fd = v["fade"]
                d = np.where(t > ft, v["db"] + (-60.0 - v["db"]) * np.clip((t - ft) / fd, 0, 1), d)
            return db2(d)
        place(out, b, r, v["t"], v["pitch"], g, v["stop"])
    dr = [e for e in ev if e["type"] == "drone"]
    if dr and only not in ("tones", "sfx", "music"):
        tt = np.array([e["t"] for e in dr]); bd = np.array([e["body"] for e in dr]); od = np.array([e["over"] for e in dr])
        t_on = [e["t"] for e in ev if e["type"] == "drone_start"][0]
        for name, arr in (("drone_body", bd), ("drone_over", od)):
            b, r = bufs[name]
            place(out, b, r, t_on, 1.0, lambda t, arr=arr: db2(np.interp(t, tt, arr, left=-80)), loop=True)
    wd = [e for e in ev if e["type"] == "wind"]
    if wd:
        # wind rush: same recipe as main.gd _make_noise_wav (low-passed noise loop), -24 dB + zone offset
        rng = np.random.default_rng(7); n = 2 * 22050; white = rng.uniform(-1, 1, n)
        lp = lp2 = hp = 0.0; w = np.zeros(n)
        for i in range(n):
            lp += (white[i] - lp) * 0.08; lp2 += (lp - lp2) * 0.3; hp += (lp2 - hp) * 0.017
            tt_ = i / n; env = min(1.0, min(tt_ * 20, (1 - tt_) * 20)) * 0.6 + 0.4
            w[i] = (lp2 - hp) * env * 3.2
        wb = np.repeat(np.clip(w, -1, 1)[:, None], 2, axis=1)
        tw = np.array([e["t"] for e in wd]); dbw = np.array([e["db"] for e in wd])
        place(out, wb, 22050, wd[0]["t"], 1.0, lambda t: db2(np.interp(t, tw, dbw)), loop=True)
    print("kinds:", " ".join(k[0] for k in meta.get("kinds", [])), "| melody (pentatonic steps from D4):", meta["notes"], " startup synth ms (headless desktop):", round(meta["synth_ms"], 1))
    return out

def render_old(tmp, old_script):
    """previous portal_tones.gd (fixed 32-step melody, 3 voices, pool-24 echoes, D2 drone)"""
    r = subprocess.run([GODOT, "--headless", "--path", GAME, "-s", os.path.join(HERE, "preview_dump_old.gd"), "--",
                        old_script, tmp], check=True, capture_output=True, text=True)
    print(r.stdout.strip().splitlines()[-1])
    src = open(old_script).read()
    melody = [int(x) for x in re.search(r"const MELODY := \[([^\]]*)\]", src, re.S).group(1).replace("\n", " ").replace("\t", "").split(",")]
    bufs = [read_wav(os.path.join(tmp, f"old_v{v}.wav")) for v in range(3)]
    drone, drate = read_wav(os.path.join(tmp, "old_drone.wav"))
    PENT = [0, 2, 4, 7, 9]
    def ratio(k):
        o = k // 5; return 2 ** ((PENT[k - o * 5] + 12 * o) / 12)
    out = np.zeros((30 * SR, 2))
    fires = []  # (t, voice, k, db)
    combo = 0; step = 0
    for i in range(21):
        t = 1.0 + 1.3 * i
        if i in (8, 15): combo = 0; continue
        combo += 1; mult = min(combo, 8)
        k = melody[step % 32]; v = step % 3; step += 1
        def layer(v, k, db, n):
            fires.append((t, v, k, db))
            for e, (dt, edb) in enumerate([(0.43, -10.0), (0.86, -17.0)][:n]):
                fires.append((t + dt, v, k, db + edb))
        layer(v, k, -6.0, 2)
        if mult >= 3: layer(1, k - 2, -15.0, 1)
        if mult >= 6: layer(0, k + 5, -21.0, 1)
    fires.sort()
    pl = {}
    for n, f in enumerate(fires):
        pl.setdefault(n % 24, []).append(f)
    for p, lst in pl.items():
        for j, (t, v, k, db) in enumerate(lst):
            stop = lst[j + 1][0] if j + 1 < len(lst) else None
            b, rr = bufs[v]
            place(out, b, rr, t, ratio(k), lambda tt, db=db: db2(np.full_like(tt, db)), stop)
    place(out, drone, drate, 0.0, 1.0, lambda t: db2(np.where(t < 3, -60 + 33 * t / 3, -27.0)), loop=True)
    return out

def write(out, base):
    pcm = (np.clip(out, -1, 1) * 32767).astype("<i2")
    st = pcm
    with wave.open(base + ".wav", "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(st.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", base + ".wav", "-codec:a", "libmp3lame", "-b:a", "192k", base + ".mp3"], check=True)
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", base + ".wav", "-af", "ebur128=peak=true+sample", "-f", "null", "-"],
                       capture_output=True, text=True)
    summ = r.stderr[r.stderr.rfind("Summary:"):]
    I = re.search(r"I:\s+(-?[\d.]+) LUFS", summ).group(1)
    LRA = re.search(r"LRA:\s+(-?[\d.]+) LU", summ).group(1)
    TP = re.search(r"True peak:\s+Peak:\s+(-?[\d.]+|-inf) dBFS", summ).group(1)
    SP = re.search(r"Sample peak:\s+Peak:\s+(-?[\d.]+|-inf) dBFS", summ).group(1)
    print(f"{base}: integrated {I} LUFS, LRA {LRA} LU, true peak {TP} dBTP, sample peak {SP} dBFS, raw max {20*np.log10(np.abs(out).max()):.2f} dBFS")

if __name__ == "__main__":
    base = sys.argv[1] if len(sys.argv) > 1 else "/workspace/hc-v2-fluffy-preview"
    tmp = tempfile.mkdtemp(prefix="hc_preview_")
    if "--old" in sys.argv:
        write(render_old(tmp, os.path.abspath(sys.argv[sys.argv.index("--old") + 1])), base)
    else:
        write(render_new(tmp), base)
