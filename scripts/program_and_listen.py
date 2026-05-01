#!/usr/bin/env python3
from __future__ import annotations

import argparse
import glob
import re
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path

try:
    import serial  # type: ignore
except Exception as exc:  # pragma: no cover
    print(f"error: pyserial not available: {exc}", file=sys.stderr)
    print("hint: use a venv with pyserial (e.g. .venv311/bin/python ...)", file=sys.stderr)
    raise SystemExit(1)


STATUS_RE = re.compile(
    r"\bI[D]?=(?P<ID>[01])\s+I[E]?=(?P<IE>[01])\s+B[D]?=(?P<BD>[01])\s+B[F]?=(?P<BF>[01])\s+"
    r"P[H]?=(?P<PH>[0-9A-Fa-f]{1,2})\s+E[C]?=(?P<EC>[0-9A-Fa-f]{4,8})\s+A=(?P<A>[0-9A-Fa-f]{4,6})\s+"
    r"G=(?P<G>[0-9A-Fa-f]{4,8})\s+E=(?P<E>[0-9A-Fa-f]{4,8})(?:\s+H=?(?P<H>[01]))?"
)


@dataclass
class Status:
    init_done: int
    init_error: int
    bist_done: int
    bist_fail: int
    phase: int
    error_count: int
    first_addr: int
    first_got: int
    first_expected: int
    heartbeat: int
    raw: str


def run(cmd: list[str], cwd: Path) -> None:
    print(f"+ {' '.join(cmd)}")
    subprocess.run(cmd, cwd=str(cwd), check=True)


def detect_port() -> str | None:
    patterns = [
        "/dev/tty.usbserial*",
        "/dev/tty.usbmodem*",
        "/dev/ttyUSB*",
        "/dev/ttyACM*",
    ]
    matches: list[str] = []
    for pat in patterns:
        matches.extend(sorted(glob.glob(pat)))
    return matches[0] if matches else None


def parse_status(line: str) -> Status | None:
    m = STATUS_RE.search(line)
    if m:
        g = m.groupdict()
        return Status(
            init_done=int(g["ID"]),
            init_error=int(g["IE"]),
            bist_done=int(g["BD"]),
            bist_fail=int(g["BF"]),
            phase=int(g["PH"], 16),
            error_count=int(g["EC"], 16),
            first_addr=int(g["A"], 16),
            first_got=int(g["G"], 16),
            first_expected=int(g["E"], 16),
            heartbeat=int(g["H"] or "0"),
            raw=line.strip(),
        )

    # Fallback parser for compact/legacy lines: KEY=VALUE token scan.
    tokens: dict[str, str] = {}
    for key, val in re.findall(r"([A-Z]{1,2})=([0-9A-Fa-f]+)", line):
        tokens[key] = val

    req = ("ID", "IE", "BD", "BF", "EC", "A", "G", "E")
    if not all(k in tokens for k in req):
        return None

    return Status(
        init_done=int(tokens["ID"], 16),
        init_error=int(tokens["IE"], 16),
        bist_done=int(tokens["BD"], 16),
        bist_fail=int(tokens["BF"], 16),
        phase=int(tokens.get("PH", "0"), 16),
        error_count=int(tokens["EC"], 16),
        first_addr=int(tokens["A"], 16),
        first_got=int(tokens["G"], 16),
        first_expected=int(tokens["E"], 16),
        heartbeat=int(tokens.get("H", "0"), 16),
        raw=line.strip(),
    )


def main() -> int:
    ap = argparse.ArgumentParser(description="Build/program FPGA and summarize UART BIST output.")
    ap.add_argument("--cwd", default=".", help="Project root")
    ap.add_argument("--bit", default="build/fpga/top_litedram_clean_25.bit", help="Bitstream path")
    ap.add_argument("--baud", type=int, default=115200, help="UART baud rate")
    ap.add_argument("--port", default=None, help="Serial port (autodetect if omitted)")
    ap.add_argument("--seconds", type=float, default=12.0, help="Listen duration")
    ap.add_argument("--keep-listening", action="store_true", help="Do not shorten capture window after bist_done")
    ap.add_argument("--build", action="store_true", help="Run `make bit` before programming")
    ap.add_argument("--skip-program", action="store_true", help="Do not call fujprog")
    ap.add_argument(
        "--fujprog",
        default="/Users/dulat/Downloads/oss-cad-suite/bin/fujprog",
        help="fujprog executable",
    )
    args = ap.parse_args()

    cwd = Path(args.cwd).resolve()
    bit = (cwd / args.bit).resolve()

    if args.build:
        run(["make", "bit"], cwd)
    if not bit.exists():
        print(f"error: bitstream not found: {bit}", file=sys.stderr)
        return 1

    if not args.skip_program:
        run([args.fujprog, str(bit)], cwd)

    port = args.port or detect_port()
    if port is None:
        print("error: no UART port found (set --port)", file=sys.stderr)
        return 1

    print(f"Listening on {port} @ {args.baud} for {args.seconds:.1f}s")
    statuses: list[Status] = []
    lines_seen = 0
    t_end = time.time() + args.seconds
    with serial.Serial(port, args.baud, timeout=0.2) as ser:
        while time.time() < t_end:
            raw = ser.readline()
            if not raw:
                continue
            line = raw.decode(errors="replace").strip()
            lines_seen += 1
            st = parse_status(line)
            if st is not None:
                statuses.append(st)
                print(f"[status] {st.raw}")
                if st.bist_done and not args.keep_listening:
                    # Let a few extra lines arrive for stable summary.
                    t_end = min(t_end, time.time() + 0.8)
            else:
                print(f"[uart] {line}")

    if not statuses:
        print("Summary: no parseable status lines captured.")
        print("Verdict: UNKNOWN (UART format mismatch or baud mismatch)")
        return 3

    last = statuses[-1]
    print("\nSummary")
    print(f"- Lines read: {lines_seen}")
    print(f"- Status frames: {len(statuses)}")
    print(f"- init_done={last.init_done} init_error={last.init_error}")
    print(f"- bist_done={last.bist_done} bist_fail={last.bist_fail} phase=0x{last.phase:02X}")
    print(f"- error_count=0x{last.error_count:08X}")
    print(f"- first_error_addr=0x{last.first_addr:06X}")
    print(f"- first_error_got=0x{last.first_got:08X}")
    print(f"- first_error_expected=0x{last.first_expected:08X}")
    if last.init_error or last.bist_fail:
        print("Verdict: BIST FAIL")
        return 2
    if not last.bist_done:
        print("Verdict: BIST INCOMPLETE")
        return 4
    if last.error_count != 0:
        print("Verdict: BIST FAIL (non-zero error_count)")
        return 2
    print("Verdict: BIST PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
