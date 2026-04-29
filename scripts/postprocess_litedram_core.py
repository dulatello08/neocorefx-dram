#!/usr/bin/env python3
"""Post-process LiteDRAM standalone core for this CPU-less wrapper."""

from __future__ import annotations

import re
import sys
from pathlib import Path


def must_replace(text: str, old: str, new: str, label: str) -> str:
    if old in text:
        return text.replace(old, new, 1)
    if new in text:
        return text
    raise RuntimeError(f"postprocess: expected pattern not found: {label}")


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: postprocess_litedram_core.py <litedram_core.v>", file=sys.stderr)
        return 1

    path = Path(sys.argv[1])
    text = path.read_text()
    changed = False

    # 1) SDRAM DQ must be inout for board-level hookup.
    orig = text
    text = must_replace(
        text,
        "    input  wire   [15:0] sdram_dq,\n",
        "    inout  wire   [15:0] sdram_dq,\n",
        "sdram_dq input->inout",
    )
    changed |= (text != orig)

    # 2) Expose DFI debug outputs expected by wrapper.
    if "dbg_dfi_rddata_en" not in text:
        anchor = "    output wire          sdram_we_n,\n"
        inject = (
            "    output wire          sdram_we_n,\n"
            "    output wire   [15:0] dbg_dfi_cmd_addr,\n"
            "    output wire    [3:0] dbg_dfi_cmd_ctrl,\n"
            "    output wire   [15:0] dbg_dfi_rddata,\n"
            "    output wire          dbg_dfi_rddata_valid,\n"
            "    output wire          dbg_dfi_rddata_en,\n"
        )
        text = must_replace(text, anchor, inject, "debug ports")
        changed = True

    # 3) Remove litedramcore init gate from user-port handshake path.
    gated = re.compile(
        r"\((user_port_0_cmd_valid|litedramcore_cmd_ready|"
        r"user_port_0_wdata_valid|litedramcore_wdata_ready|"
        r"litedramcore_rdata_valid|user_port_0_rdata_ready) & litedramcore\)"
    )
    text2 = gated.sub(r"\1", text)
    changed |= (text2 != text)
    text = text2

    # 4) Hold wdata payload continuously on interface instead of gating by ready pulse.
    wdata_block = re.compile(
        r"always @\(\*\) begin\n"
        r"\s*litedramcore_litedramcore_interface_wdata <= 16'd0;\n"
        r"\s*case \(\{.*?\}\)\n"
        r"\s*1'd1: begin\n"
        r"\s*litedramcore_litedramcore_interface_wdata <= litedramcore_wdata_payload_data;\n"
        r"\s*end\n"
        r"\s*default: begin\n"
        r"\s*litedramcore_litedramcore_interface_wdata <= 1'd0;\n"
        r"\s*end\n"
        r"\s*endcase\n"
        r"end",
        re.S,
    )
    repl = (
        "always @(*) begin\n"
        "    litedramcore_litedramcore_interface_wdata <= litedramcore_wdata_payload_data;\n"
        "end"
    )
    text3, n = wdata_block.subn(repl, text, count=1)
    if n == 1:
        changed = True
        text = text3

    # 5) Connect debug outputs before endmodule.
    dbg_assign = (
        "assign dbg_dfi_cmd_addr = {litedramcore_gensdrphy_dfi_p0_bank, litedramcore_gensdrphy_dfi_p0_address, 1'b0};\n"
        "assign dbg_dfi_cmd_ctrl = {litedramcore_gensdrphy_dfi_p0_cs_n, litedramcore_gensdrphy_dfi_p0_ras_n, litedramcore_gensdrphy_dfi_p0_cas_n, litedramcore_gensdrphy_dfi_p0_we_n};\n"
        "assign dbg_dfi_rddata = litedramcore_gensdrphy_dfi_p0_rddata;\n"
        "assign dbg_dfi_rddata_valid = litedramcore_gensdrphy_dfi_p0_rddata_valid;\n"
        "assign dbg_dfi_rddata_en = litedramcore_gensdrphy_dfi_p0_rddata_en;\n"
    )
    if dbg_assign not in text:
        idx = text.rfind("\nendmodule")
        if idx < 0:
            raise RuntimeError("postprocess: endmodule not found")
        text = text[:idx] + "\n" + dbg_assign + text[idx:]
        changed = True

    if changed:
        path.write_text(text)
        print("postprocess: applied patches")
    else:
        print("postprocess: already patched")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
