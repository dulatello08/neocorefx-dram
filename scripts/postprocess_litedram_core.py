#!/usr/bin/env python3
"""Post-process generated LiteDRAM standalone core for CPU-less operation.

Patches applied:
  1. sdram_dq  input → inout  (tristate data bus)
  2. Remove `& litedramcore` gating on user-port handshake signals.
     The wrapper now writes init_done through CSR, but leaving the user-port
     path ungated keeps the generated core usable during hardware bring-up.
  3. Force the DFI injector to reset in CSR mode.  The wrapper's hardware CSR
     sequencer runs LiteDRAM's own SDR init sequence, then switches DFII back
     to the controller with DFII_CONTROL_SEL.
  4. Keep the single native-port write payload continuously visible to the
     controller instead of gating it with the generated wdata_ready pulse.
  5. Expose the SDR PHY DFI command/address signals for hardware diagnostics.
"""
from __future__ import annotations

import re
import os
import sys
from pathlib import Path


def read_latency_override(argv: list[str]) -> int | None:
    raw = os.environ.get("LITEDRAM_READ_LATENCY")
    if raw is None and len(argv) >= 3:
        cfg_text = Path(argv[2]).read_text()
        match = re.search(r"^\s*sdram_phy_read_latency\s*:\s*([0-9]+)\s*$", cfg_text, re.M)
        if match is not None:
            raw = match.group(1)
    if raw is None or raw == "":
        return None
    value = int(raw, 0)
    if value < 1:
        raise ValueError("LITEDRAM_READ_LATENCY/sdram_phy_read_latency must be >= 1")
    return value


def main() -> int:
    if len(sys.argv) not in (2, 3):
        print("usage: postprocess_litedram_core.py <litedram_core.v> [litedram.yml]", file=sys.stderr)
        return 1

    path = Path(sys.argv[1])
    text = path.read_text()
    changed = False
    read_latency = read_latency_override(sys.argv)

    # --- Patch 1: sdram_dq direction ---
    dq_old = "    input  wire   [15:0] sdram_dq,\n"
    dq_new = "    inout  wire   [15:0] sdram_dq,\n"
    if dq_new not in text:
        if dq_old not in text:
            print("postprocess: expected sdram_dq declaration not found", file=sys.stderr)
            return 1
        text = text.replace(dq_old, dq_new, 1)
        changed = True

    # --- Patch 1b: expose internal DFI command/address for diagnostics ---
    dbg_ports = (
        "    output wire   [15:0] dbg_dfi_cmd_addr,\n"
        "    output wire    [3:0] dbg_dfi_cmd_ctrl,\n"
        "    output wire   [15:0] dbg_dfi_rddata,\n"
        "    output wire          dbg_dfi_rddata_valid,\n"
        "    output wire          dbg_dfi_rddata_en,\n"
    )
    if "dbg_dfi_rddata" not in text:
        port_anchor = "    output wire          sdram_we_n,\n"
        if port_anchor not in text:
            print("postprocess: expected sdram_we_n declaration not found", file=sys.stderr)
            return 1
        text = text.replace(port_anchor, port_anchor + dbg_ports, 1)
        changed = True
        print("postprocess: exposed DFI command debug ports")

    # --- Patch 2: remove user-port `& litedramcore` gating ---
    # These six lines gate cmd/wdata/rdata valid/ready with the init_done
    # derived register.  Replace `(signal & litedramcore)` with just `signal`.
    gate_pat = re.compile(
        r"\(("
        r"user_port_0_cmd_valid|litedramcore_cmd_ready|"
        r"user_port_0_wdata_valid|litedramcore_wdata_ready|"
        r"litedramcore_rdata_valid|user_port_0_rdata_ready"
        r") & litedramcore\)"
    )
    text_new = gate_pat.sub(r"\1", text)
    if text_new != text:
        changed = True
        text = text_new
        print("postprocess: removed user-port litedramcore gating")

    # --- Revert any previous init_done=1 patch (safety) ---
    init_bad = "        litedramcore_csrstorage00 <= 1'd1;\n"
    init_good = "        litedramcore_csrstorage00 <= 1'd0;\n"
    if init_bad in text:
        text = text.replace(init_bad, init_good, 1)
        changed = True
        print("postprocess: reverted init_done back to 0")

    # --- Patch 3: start DFI in CSR mode for the hardware init sequencer ---
    dfi_decl_bad = "reg     [3:0] litedramcore_litedramcore_dfiinjector_csrstorage0 = 4'd1;\n"
    dfi_decl_good = "reg     [3:0] litedramcore_litedramcore_dfiinjector_csrstorage0 = 4'd0;\n"
    if dfi_decl_bad in text:
        text = text.replace(dfi_decl_bad, dfi_decl_good, 1)
        changed = True
        print("postprocess: defaulted DFI control CSR to CPU/CSR mode")

    dfi_reset_bad = "        litedramcore_litedramcore_dfiinjector_csrstorage0 <= 4'd1;\n"
    dfi_reset_good = "        litedramcore_litedramcore_dfiinjector_csrstorage0 <= 4'd0;\n"
    if dfi_reset_bad in text:
        text = text.replace(dfi_reset_bad, dfi_reset_good, 1)
        changed = True
        print("postprocess: reset DFI control CSR to CPU/CSR mode")

    # The latch enable must be the COMBINATIONAL (pre-registered) version of
    # the bank wdata_ready OR.  litedramcore_litedramcrossbar4 is already
    # registered, so latching on it adds 1 cycle too many.  We inject a
    # combinational wire that mirrors the crossbar4 source expression and
    # use it as the latch enable.
    #
    # Timing chain with combinational enable:
    #   Cycle N:   bank machine fires wdata_ready_comb=1
    #              wdata_payload_data = correct word (user still holding)
    #   Cycle N+1: latch captures → interface_wdata = latched data (stable)
    #              basiclowerer registers wrdata_en
    #   Cycle N+2: OFS1P3BX captures interface_wdata (stable) ✓
    #              OE register captures wrdata_en ✓
    wdata_we_latched = """always @(posedge sys_clk) begin
    if (sys_rst) begin
        litedramcore_litedramcore_interface_wdata_we <= 2'd0;
    end else if (litedramcore_wdata_ready_comb) begin
        litedramcore_litedramcore_interface_wdata_we <= litedramcore_wdata_payload_we;
    end
end"""
    wdata_latched = """always @(posedge sys_clk) begin
    if (sys_rst) begin
        litedramcore_litedramcore_interface_wdata <= 16'd0;
    end else if (litedramcore_wdata_ready_comb) begin
        litedramcore_litedramcore_interface_wdata <= litedramcore_wdata_payload_data;
    end
end"""
    if wdata_latched not in text:
        wdata_we_pat = re.compile(
            r"always @\(\*\) begin\n"
            r"    litedramcore_litedramcore_interface_wdata_we <= 2'd0;\n"
            r"    case \(\{.*?\}\)\n"
            r"        1'd1: begin\n"
            r"            litedramcore_litedramcore_interface_wdata_we <= litedramcore_wdata_payload_we;\n"
            r"        end\n"
            r"        default: begin\n"
            r"            litedramcore_litedramcore_interface_wdata_we <= 1'd0;\n"
            r"        end\n"
            r"    endcase\n"
            r"end",
            re.S,
        )
        text_new, count = wdata_we_pat.subn(wdata_we_latched, text, count=1)
        if count != 1:
            print("postprocess: expected gated native wdata_we block not found", file=sys.stderr)
            return 1
        text = text_new

        wdata_pat = re.compile(
            r"always @\(\*\) begin\n"
            r"    litedramcore_litedramcore_interface_wdata <= 16'd0;\n"
            r"    case \(\{.*?\}\)\n"
            r"        1'd1: begin\n"
            r"            litedramcore_litedramcore_interface_wdata <= litedramcore_wdata_payload_data;\n"
            r"        end\n"
            r"        default: begin\n"
            r"            litedramcore_litedramcore_interface_wdata <= 1'd0;\n"
            r"        end\n"
            r"    endcase\n"
            r"end",
            re.S,
        )
        text_new, count = wdata_pat.subn(wdata_latched, text, count=1)
        if count != 1:
            print("postprocess: expected gated native wdata block not found", file=sys.stderr)
            return 1
        text = text_new
        changed = True
        print("postprocess: replaced gated wdata mux with registered latch")

    # --- Patch 5: optionally override GENSDRPHY's FPGA-side read-valid delay ---
    # The SDRAM mode register CAS latency and the FPGA capture/valid pipeline are
    # not always the same once the board supplies a phase-shifted SDRAM clock.
    if read_latency is not None:
        decl_pat = re.compile(
            r"reg\s+\[[0-9]+:0\]\s+litedramcore_gensdrphy\s*=\s*[0-9]+'d0;"
        )
        reset_pat = re.compile(r"litedramcore_gensdrphy\s*<=\s*[0-9]+'d0;")
        valid_pat = re.compile(
            r"litedramcore_gensdrphy_dfi_p0_rddata_valid\s*<=\s*"
            r"litedramcore_gensdrphy\[[0-9]+\];"
        )
        decl_new = (
            f"reg     [{read_latency - 1}:0] litedramcore_gensdrphy = "
            f"{read_latency}'d0;"
        )
        reset_new = f"litedramcore_gensdrphy <= {read_latency}'d0;"
        valid_new = (
            "litedramcore_gensdrphy_dfi_p0_rddata_valid <= "
            f"litedramcore_gensdrphy[{read_latency - 1}];"
        )
        text_new = decl_pat.sub(decl_new, text, count=1)
        text_new = reset_pat.sub(reset_new, text_new, count=1)
        text_new = valid_pat.sub(valid_new, text_new, count=1)
        if text_new == text:
            if decl_new not in text or reset_new not in text or valid_new not in text:
                print("postprocess: expected GENSDRPHY read-latency logic not found", file=sys.stderr)
                return 1
        else:
            text = text_new
            changed = True
            print(f"postprocess: set GENSDRPHY read latency to {read_latency}")

    # --- Patch 6: connect diagnostic ports after internal DFI wires exist ---
    dbg_assign = """assign dbg_dfi_cmd_addr = {litedramcore_gensdrphy_dfi_p0_bank, litedramcore_gensdrphy_dfi_p0_address, 1'b0};
assign dbg_dfi_cmd_ctrl = {litedramcore_gensdrphy_dfi_p0_cs_n, litedramcore_gensdrphy_dfi_p0_ras_n, litedramcore_gensdrphy_dfi_p0_cas_n, litedramcore_gensdrphy_dfi_p0_we_n};
assign dbg_dfi_rddata = litedramcore_gensdrphy_dfi_p0_rddata;
assign dbg_dfi_rddata_valid = litedramcore_gensdrphy_dfi_p0_rddata_valid;
assign dbg_dfi_rddata_en = litedramcore_gensdrphy_dfi_p0_rddata_en;
"""
    if dbg_assign not in text:
        insert_at = text.rfind("\nendmodule")
        if insert_at < 0:
            print("postprocess: endmodule not found for debug assignment", file=sys.stderr)
            return 1
        text = text[:insert_at] + "\n" + dbg_assign + text[insert_at:]
        changed = True
        print("postprocess: connected DFI command debug ports")

    if changed:
        path.write_text(text)
        print("postprocess: applied standalone patches")
    else:
        print("postprocess: already patched")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
