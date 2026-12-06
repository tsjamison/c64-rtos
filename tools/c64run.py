#!/usr/bin/env python3
"""Run a program from release/ in headless VICE and print the C64 screen.

VICE runs as x64sc (PAL) in warp mode with a 1MB REU, with release/ as
drive 8, so `load"rtos",8,1` inside a program works. The screen is read
through VICE's remote monitor about once a second; the run ends when the
--until text appears on screen (or at --timeout).

usage:
  tools/c64run.py test1                     run one program, print the screen
  tools/c64run.py knownbugs --keys '4\\n'     type extra keys after RUN
  tools/c64run.py --all                     run test1..test16, print a summary
options:
  --until TEXT    stop when TEXT is on screen (default: "passed,")
  --timeout SECS  give up after SECS real seconds (default 180)
  --ntsc          run an NTSC C64 instead of PAL
  --drive DIR     use DIR as drive 8 instead of release/
  --regs          print the CPU registers at the end (I flag = interrupts off)
  --mon CMD       run a VICE monitor command at the end, e.g. --mon "m d011 d011"

Run tools/setup-vice.sh once per session first: it unpacks 64tass and VICE
into ~/opt, and copies the ROMs from tools/roms.
"""
import argparse
import os
import re
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
OPT = Path.home() / "opt"
X64SC = OPT / "root/usr/bin/x64sc"
VICEDATA = OPT / "vicedata"
LIBS = [OPT / "root/usr/lib/x86_64-linux-gnu", OPT / "root/lib/x86_64-linux-gnu"]


def screen_text(data, reverse_marks=True):
    """C64 screen codes (uppercase/graphics set) to 25 lines of text."""
    rows = []
    for r in range(25):
        line = ""
        for b in data[r * 40:(r + 1) * 40]:
            rev, c = b & 0x80, b & 0x7F
            if c == 0:
                ch = "@"
            elif c <= 26:
                ch = chr(c + 96)          # letters, shown lowercase
            elif c < 32:
                ch = "[£]^<"[c - 27]
            elif c < 64:
                ch = chr(c)
            else:
                ch = "#"                  # graphics character
            line += ch.upper() if (rev and reverse_marks and ch.isalpha()) else ch
        rows.append(line.rstrip())
    while rows and not rows[-1]:
        rows.pop()
    return "\n".join(rows)


def monitor(port, commands):
    """Send monitor commands; return what VICE printed. Leaves VICE running."""
    with socket.create_connection(("127.0.0.1", port), timeout=10) as s:
        out = b""
        for cmd in commands:
            s.sendall(cmd.encode() + b"\n")
            time.sleep(0.15)
            s.settimeout(0.5)
            try:
                while True:
                    chunk = s.recv(65536)
                    if not chunk:
                        break
                    out += chunk
            except socket.timeout:
                pass
        return out.decode(errors="replace")


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def run(prog, keys="", until="passed,", timeout=180, ntsc=False, drive=None, regs=False,
        mon=(), after="", after_wait=5, brk=None, brkmon=(), brkarm=""):
    drive = Path(drive) if drive else REPO / "release"
    if not X64SC.exists():
        sys.exit("VICE not found: run tools/setup-vice.sh first")
    if not (drive / prog).exists():
        sys.exit("no such program: %s" % (drive / prog))
    env = dict(os.environ)
    env["LD_LIBRARY_PATH"] = ":".join(map(str, LIBS + [env.get("LD_LIBRARY_PATH", "")]))
    env["GSETTINGS_SCHEMA_DIR"] = str(OPT / "schemas")
    port = free_port()
    tmp = Path(tempfile.mkdtemp(prefix="c64run"))
    scr = tmp / "screen.bin"
    cfg = tmp / "vicerc"
    cfg.write_text("")
    typed = 'load"%s",8\\nrun\\n%s' % (prog, keys)   # VICE wants \n spelled out
    cmd = ["xvfb-run", "-a", str(X64SC), "-config", str(cfg),
           "-directory", str(VICEDATA), "-ntsc" if ntsc else "-pal",
           "-kernal", "kernal-901227-03.bin", "-basic", "basic-901226-01.bin",
           "-chargen", "chargen-901225-01.bin",
           "-sounddev", "dummy", "-warp",
           "-reu", "-reusize", "1024",
           "-fs8", str(drive), "-virtualdev8", "+drive8truedrive",
           "-remotemonitor", "-remotemonitoraddress", "ip4://127.0.0.1:%d" % port,
           "-keybuf", typed]
    proc = subprocess.Popen(cmd, env=env, stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL, start_new_session=True)
    text, start, hits = "", time.time(), 0
    armed = False
    try:
        while time.time() - start < timeout:
            time.sleep(1)
            if proc.poll() is not None:
                text += "\n[VICE exited early]"
                break
            try:
                if brk and not armed and (not brkarm or brkarm.lower() in text.lower()):
                    monitor(port, ["break %s" % brk, "x"])
                    armed = True
                out = monitor(port, ["r", 'bsave "%s" 0 0400 07e7' % scr])
                m = re.search(r"\.;([0-9a-f]{4}) ", out)
                if brk and m and int(m.group(1), 16) == int(brk, 16):
                    # stopped at the breakpoint: dump, and leave VICE there
                    text = (screen_text(scr.read_bytes()) if scr.exists() else "") + \
                        "\n[breakpoint %s hit]\n" % brk + out.strip() + "\n" + \
                        monitor(port, list(brkmon)).strip()
                    break
                monitor(port, ["x"])
                if scr.exists() and scr.stat().st_size >= 1000:
                    text = screen_text(scr.read_bytes())
            except OSError:
                continue
            if scr.exists() and scr.stat().st_size >= 1000:
                text = screen_text(scr.read_bytes())
                if until and until.lower() in text.lower():
                    hits += 1
                    if hits >= 2:          # one more look so the line is complete
                        break
        else:
            text += "\n[timeout after %ds]" % timeout
        if after and "[timeout" not in text:
            # type more keys at the end (VICE's keyboard buffer), then look again
            monitor(port, ['keybuf %s' % after, "x"])
            time.sleep(after_wait)
            monitor(port, ['bsave "%s" 0 0400 07e7' % scr, "x"])
            text += "\n[after typing %s]\n" % after + screen_text(scr.read_bytes())
    finally:
        cmds = (["r"] if regs else []) + list(mon)
        if cmds:
            try:
                text += "\n[monitor]\n" + monitor(port, cmds + ["x"]).strip()
            except OSError:
                pass
        try:
            monitor(port, ["quit"])
        except OSError:
            pass
        try:
            proc.wait(5)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, 9)
    return text, time.time() - start


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("program", nargs="?")
    ap.add_argument("--keys", default="")
    ap.add_argument("--until", default="passed,")
    ap.add_argument("--timeout", type=int, default=180)
    ap.add_argument("--ntsc", action="store_true")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--drive", help="folder to use as drive 8 (default release/)")
    ap.add_argument("--regs", action="store_true", help="print CPU registers at the end")
    ap.add_argument("--after", default="",
                    help="keys to type once --until is seen, then show the screen again")
    ap.add_argument("--after-wait", type=int, default=5,
                    help="seconds to wait after --after keys (default 5)")
    ap.add_argument("--brk", help="address of a breakpoint to set (hex); on a hit, print registers")
    ap.add_argument("--brkarm", default="",
                    help="set the breakpoint only once this text is on screen")
    ap.add_argument("--brkmon", action="append", default=[],
                    help="monitor command to run when the breakpoint hits (repeatable)")
    ap.add_argument("--mon", action="append", default=[],
                    help="VICE monitor command to run at the end (repeatable)")
    a = ap.parse_args()
    keys = a.keys                 # passed to VICE as typed, e.g. "4\\n"
    if a.all:
        summary = []
        for n in range(1, 17):
            prog = "test%d" % n
            text, secs = run(prog, until="passed,", timeout=a.timeout, ntsc=a.ntsc,
                             drive=a.drive)
            print("=" * 40, prog, "(%.0fs)" % secs)
            print(text)
            m = re.search(r"(-?\d+)\s*passed,\s*(-?\d+)\s*failed", text)
            summary.append((prog, m.group(1) if m else "?", m.group(2) if m else "?",
                            [l for l in text.splitlines() if l.startswith("FAIL")]))
        print("=" * 40, "summary")
        for prog, p, f, fails in summary:
            print("%-6s passed %3s  failed %3s" % (prog, p, f))
            for l in fails:
                print("         " + l)
        return
    if not a.program:
        ap.error("give a program name or --all")
    text, secs = run(a.program, keys, a.until, a.timeout, a.ntsc, a.drive, a.regs, a.mon,
                     a.after, a.after_wait, a.brk, a.brkmon, a.brkarm)
    print(text)
    print("[%.0fs]" % secs)


if __name__ == "__main__":
    main()
