#!/usr/bin/env python3
from __future__ import annotations

import argparse
import re
import subprocess
import sys
import time
from pathlib import Path

import serial


REPORT_RE = re.compile(r"(NCSDRAM60.*?)(?=\r?\n\r?\n|\Z)", re.S)


def capture_serial(port: str, baud: int, seconds: float) -> str:
    with serial.Serial(port, baud, timeout=0.2) as ser:
        end = time.time() + seconds
        chunks: list[bytes] = []
        while time.time() < end:
            data = ser.read(4096)
            if data:
                chunks.append(data)
    return b"".join(chunks).decode("ascii", "replace")


def summarize(text: str) -> str:
    reports = REPORT_RE.findall(text)
    if not reports:
        return text.strip()
    last = reports[-1].strip()
    fields = {}
    for key in ["pll", "rst", "phy", "ierr", "done", "fail", "pass"]:
        match = re.search(rf"\b{key}=([0-9A-Fa-f]+)", last)
        if match:
            fields[key] = match.group(1)
    got = re.search(r"\bgot=([0-9A-Fa-f]+)", last)
    exp = re.search(r"\bexp=([0-9A-Fa-f]+)", last)
    r0 = re.search(r"\br0=([0-9A-Fa-f]+)", last)
    r1 = re.search(r"\br1=([0-9A-Fa-f]+)", last)
    r2 = re.search(r"\br2=([0-9A-Fa-f]+)", last)
    r3 = re.search(r"\br3=([0-9A-Fa-f]+)", last)

    status = " ".join(f"{key}={fields[key]}" for key in fields)
    lines = [f"reports={len(reports)} {status}".strip()]
    if got and exp:
        lines.append(f"got={got.group(1)} exp={exp.group(1)}")
    if r0 and r1 and r2 and r3:
        lines.append(f"r0={r0.group(1)} r1={r1.group(1)} r2={r2.group(1)} r3={r3.group(1)}")
    lines.append("")
    lines.append(last)
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="Program ULX3S with fujprog and capture SDRAM UART diagnostics.")
    parser.add_argument("bitstream", nargs="?", default="build/fpga/top_litedram_standalone.bit")
    parser.add_argument("--port", default="/dev/cu.usbserial-D00805")
    parser.add_argument("--baud", type=int, default=115200)
    parser.add_argument("--seconds", type=float, default=8.0)
    parser.add_argument("--raw", action="store_true", help="print raw serial capture instead of compact summary")
    args = parser.parse_args()

    bitstream = Path(args.bitstream)
    if not bitstream.exists():
        print(f"missing bitstream: {bitstream}", file=sys.stderr)
        return 2

    subprocess.run(["fujprog", str(bitstream)], check=True)
    text = capture_serial(args.port, args.baud, args.seconds)
    print(text.strip() if args.raw else summarize(text))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
