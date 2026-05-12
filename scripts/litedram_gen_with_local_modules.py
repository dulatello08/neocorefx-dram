#!/usr/bin/env python3
"""LiteDRAM generator wrapper with repo-local SDRAM module/PHY variants."""

import os
import sys
import yaml

from migen import Cat, If, ResetInserter, Signal, log2_int
from migen.fhdl.bitcontainer import value_bits_sign
from migen.fhdl.module import Module
from migen.fhdl.specials import Instance, Tristate

from litex.build.generic_platform import Pins, Subsignal
from litex.build.lattice import common as lattice_common

from litedram.common import PHYPadsCombiner, PhySettings, get_default_cl
from litedram import modules as litedram_modules
from litedram import phy as litedram_phys
from litedram.modules import _SpeedgradeTimings, _TechnologyTimings
from litedram.phy.dfi import Interface


class LatticeECP5TrellisTristateInOutImpl(Module):
    """ECP5 Trellis tristate with the pad marked as a Verilog inout."""

    def __init__(self, io, o, oe, i):
        nbits, _ = value_bits_sign(io)
        for bit in range(nbits):
            self.specials += Instance(
                "TRELLIS_IO",
                p_DIR="BIDIR",
                io_B=io[bit] if nbits > 1 else io,
                i_I=o[bit] if nbits > 1 else o,
                o_O=i[bit] if nbits > 1 else i,
                i_T=~oe,
            )


class LatticeECP5TrellisTristateInOut:
    @staticmethod
    def lower(dr):
        return LatticeECP5TrellisTristateInOutImpl(dr.target, dr.o, dr.oe, dr.i)


lattice_common.lattice_ecp5_trellis_special_overrides[Tristate] = LatticeECP5TrellisTristateInOut


class W9825G6KH6_25MHzSafe(litedram_modules.W9825G6KH6):
    """W9825G6KH6 with conservative whole-cycle timings for 25 MHz SDR."""

    technology_timings = _TechnologyTimings(
        tREFI=64e6 / 8192,
        tWTR=(2, None),
        tCCD=(2, None),
        tRRD=(2, None),
    )
    speedgrade_timings = {
        "default": _SpeedgradeTimings(
            tRP=(2, None),
            tRCD=(2, None),
            tWR=(2, None),
            tRFC=(4, None),
            tFAW=None,
            tRAS=(2, 42),
        )
    }


litedram_modules.W9825G6KH6_25MHzSafe = W9825G6KH6_25MHzSafe


class W9825G6KH6_25MHzUltraSafe(litedram_modules.W9825G6KH6):
    """W9825G6KH6 with intentionally loose SDR timings for diagnosis."""

    technology_timings = _TechnologyTimings(
        tREFI=64e6 / 8192,
        tWTR=(4, None),
        tCCD=(4, None),
        tRRD=(4, None),
    )
    speedgrade_timings = {
        "default": _SpeedgradeTimings(
            tRP=(4, None),
            tRCD=(4, None),
            tWR=(4, None),
            tRFC=(8, None),
            tFAW=None,
            tRAS=(4, 80),
        )
    }


litedram_modules.W9825G6KH6_25MHzUltraSafe = W9825G6KH6_25MHzUltraSafe


class RepoFabricSDRPHY(Module):
    """Single-rate SDR PHY using fabric flops instead of LiteX SDR IO cells."""

    def __init__(self, pads, sys_clk_freq=100e6, cl=None, read_latency=None, write_latency=None,
                 write_oe_hold=False, write_data_delay=0):
        pads        = PHYPadsCombiner(pads)
        addressbits = len(pads.a)
        bankbits    = len(pads.ba)
        nranks      = 1 if not hasattr(pads, "cs_n") else len(pads.cs_n)
        split_dq    = hasattr(pads, "dq_i")
        databits    = len(pads.dq_i) if split_dq else len(pads.dq)
        assert databits % 8 == 0

        cl = get_default_cl(memtype="SDR", tck=1/sys_clk_freq) if cl is None else cl
        read_latency = cl + 1 if read_latency is None else read_latency
        write_latency = 0 if write_latency is None else write_latency

        self.settings = PhySettings(
            phytype       = type(self).__name__,
            memtype       = "SDR",
            databits      = databits,
            dfi_databits  = databits,
            nranks        = nranks,
            nphases       = 1,
            rdphase       = 0,
            wrphase       = 0,
            cl            = cl,
            read_latency  = read_latency,
            write_latency = write_latency,
        )

        self.dfi = dfi = Interface(addressbits, bankbits, nranks, databits)

        for pads_group in range(len(pads.groups)):
            pads.sel_group(pads_group)
            commands = {
                "cs_n"  : ("cs_n",    "optional", None),
                "a"     : ("address", "required", 0),
                "ba"    : ("bank",    "required", 0),
                "ras_n" : ("ras_n",   "required", None),
                "cas_n" : ("cas_n",   "required", None),
                "we_n"  : ("we_n",    "required", None),
                "cke"   : ("cke",     "optional", 0),
            }
            for pad_name, (dfi_name, pad_type, reset) in commands.items():
                pad = getattr(pads, pad_name, None)
                if pad is None:
                    if pad_type == "required":
                        raise ValueError(f"DRAM pad {pad_name} required but not found in pads.")
                    continue
                if reset is None:
                    reset = (1 << len(pad)) - 1
                cmd_q = Signal(len(pad), reset=reset)
                self.sync += cmd_q.eq(getattr(dfi.p0, dfi_name))
                self.comb += pad.eq(cmd_q)

        dq_o  = Signal(databits)
        dq_oe = Signal()
        dq_i  = Signal(databits)
        dq_i_q = Signal(databits)
        if write_data_delay:
            dq_o_d = Signal(databits)
            dq_oe_d = Signal()
            self.sync += [
                dq_o_d.eq(dfi.p0.wrdata),
                dq_oe_d.eq(dfi.p0.wrdata_en),
                dq_o.eq(dq_o_d),
                dq_oe.eq(dq_oe_d),
            ]
        elif write_oe_hold:
            dq_oe_hold = Signal()
            self.sync += [
                If(dfi.p0.wrdata_en, dq_o.eq(dfi.p0.wrdata)),
                dq_oe_hold.eq(dfi.p0.wrdata_en),
                dq_oe.eq(dfi.p0.wrdata_en | dq_oe_hold),
            ]
        else:
            self.sync += [
                dq_o.eq(dfi.p0.wrdata),
                dq_oe.eq(dfi.p0.wrdata_en),
            ]
        if split_dq:
            self.comb += [
                pads.dq_o.eq(dq_o),
                pads.dq_oe.eq(dq_oe),
            ]
            self.sync += dq_i_q.eq(pads.dq_i)
        else:
            self.sync += dq_i_q.eq(dq_i)
            for i in range(databits):
                self.specials += Tristate(pads.dq[i], dq_o[i], dq_oe, dq_i[i])
        self.comb += dfi.p0.rddata.eq(dq_i_q)

        if hasattr(pads, "dm"):
            dm = Signal(len(pads.dm))
            if write_data_delay:
                dm_d = Signal(len(pads.dm))
                self.sync += [
                    dm_d.eq(dfi.p0.wrdata_en & dfi.p0.wrdata_mask),
                    dm.eq(dm_d),
                ]
            else:
                self.sync += dm.eq(dfi.p0.wrdata_en & dfi.p0.wrdata_mask)
            for i in range(len(pads.dm)):
                self.comb += pads.dm[i].eq(dm[i])

        rddata_en = Signal(self.settings.read_latency)
        self.sync += [
            rddata_en.eq(Cat(dfi.p0.rddata_en, rddata_en)),
            dfi.p0.rddata_valid.eq(rddata_en[-1]),
        ]


litedram_phys.RepoFabricSDRPHY = RepoFabricSDRPHY


class RepoSplitDQSDRPHY(RepoFabricSDRPHY):
    """RepoFabricSDRPHY with split DQ ports for wrapper-level inferred tristate."""


litedram_phys.RepoSplitDQSDRPHY = RepoSplitDQSDRPHY


class RepoSplitDQHoldSDRPHY(RepoFabricSDRPHY):
    """Split-DQ fabric PHY that keeps DQ output-enable high for one extra cycle."""

    def __init__(self, pads, sys_clk_freq=100e6, cl=None, read_latency=None, write_latency=None):
        super().__init__(
            pads,
            sys_clk_freq=sys_clk_freq,
            cl=cl,
            read_latency=read_latency,
            write_latency=write_latency,
            write_oe_hold=True,
        )


litedram_phys.RepoSplitDQHoldSDRPHY = RepoSplitDQHoldSDRPHY


class RepoSplitDQDelayedWriteSDRPHY(RepoFabricSDRPHY):
    """Split-DQ fabric PHY with DQ/DM/OE delayed one cycle after write commands."""

    def __init__(self, pads, sys_clk_freq=100e6, cl=None, read_latency=None, write_latency=None):
        super().__init__(
            pads,
            sys_clk_freq=sys_clk_freq,
            cl=cl,
            read_latency=read_latency,
            write_latency=write_latency,
            write_data_delay=1,
        )


litedram_phys.RepoSplitDQDelayedWriteSDRPHY = RepoSplitDQDelayedWriteSDRPHY


def _selected_sdram_phy_name():
    for arg in sys.argv[1:]:
        if arg.startswith("-") or not os.path.exists(arg):
            continue
        with open(arg, "r", encoding="utf-8") as config_file:
            config = yaml.load(config_file.read(), Loader=yaml.Loader)
        return config.get("sdram_phy")
    return None


_selected_phy_name = _selected_sdram_phy_name()
if _selected_phy_name in ["RepoFabricSDRPHY", "RepoSplitDQSDRPHY", "RepoSplitDQHoldSDRPHY", "RepoSplitDQDelayedWriteSDRPHY"]:
    litedram_phys.GENSDRPHY = getattr(litedram_phys, _selected_phy_name)

from litedram import gen as litedram_gen  # noqa: E402


_original_get_dram_ios = litedram_gen.get_dram_ios


def _get_dram_ios_with_optional_split_dq(core_config):
    if core_config.get("sdram_split_dq", False):
        assert core_config["memtype"] == "SDR"
        dq_width = 8 * core_config["sdram_module_nb"]
        return [
            ("sdram", 0,
                Subsignal("a",     Pins(log2_int(core_config["sdram_module"].nrows))),
                Subsignal("ba",    Pins(log2_int(core_config["sdram_module"].nbanks))),
                Subsignal("ras_n", Pins(1)),
                Subsignal("cas_n", Pins(1)),
                Subsignal("we_n",  Pins(1)),
                Subsignal("cs_n",  Pins(1)),
                Subsignal("dm",    Pins(core_config["sdram_module_nb"])),
                Subsignal("dq_i",  Pins(dq_width)),
                Subsignal("dq_o",  Pins(dq_width)),
                Subsignal("dq_oe", Pins(1)),
                Subsignal("cke",   Pins(1)),
            ),
        ]
    return _original_get_dram_ios(core_config)


litedram_gen.get_dram_ios = _get_dram_ios_with_optional_split_dq


_original_litedram_core_init = litedram_gen.LiteDRAMCore.__init__


def _litedram_core_init_with_optional_dfi_debug(self, platform, core_config, **kwargs):
    _original_litedram_core_init(self, platform, core_config, **kwargs)

    if core_config.get("hold_controller_reset_until_init", False):
        controller = ResetInserter()(self.sdram.controller)
        self.sdram.submodules.controller = controller
        self.comb += controller.reset.eq(~self.ddrctrl.init_done.storage | self.ddrctrl.init_error.storage)

    if not core_config.get("with_dfi_debug", False):
        return

    platform.add_extension([
        ("dfi_debug", 0,
            Subsignal("cs_n",        Pins(1)),
            Subsignal("ras_n",       Pins(1)),
            Subsignal("cas_n",       Pins(1)),
            Subsignal("we_n",        Pins(1)),
            Subsignal("cke",         Pins(1)),
            Subsignal("wrdata_en",   Pins(1)),
            Subsignal("rddata_en",   Pins(1)),
            Subsignal("rddata_valid", Pins(1)),
            Subsignal("address",     Pins(13)),
            Subsignal("bank",        Pins(2)),
            Subsignal("wrdata",      Pins(16)),
            Subsignal("wrdata_mask", Pins(2)),
            Subsignal("rddata",      Pins(16)),
        ),
    ])
    pads = platform.request("dfi_debug")
    phase = self.sdram.dfii.master.phases[0]
    self.comb += [
        pads.cs_n.eq(phase.cs_n),
        pads.ras_n.eq(phase.ras_n),
        pads.cas_n.eq(phase.cas_n),
        pads.we_n.eq(phase.we_n),
        pads.cke.eq(phase.cke),
        pads.wrdata_en.eq(phase.wrdata_en),
        pads.rddata_en.eq(phase.rddata_en),
        pads.rddata_valid.eq(phase.rddata_valid),
        pads.address.eq(phase.address),
        pads.bank.eq(phase.bank),
        pads.wrdata.eq(phase.wrdata),
        pads.wrdata_mask.eq(phase.wrdata_mask),
        pads.rddata.eq(phase.rddata),
    ]


litedram_gen.LiteDRAMCore.__init__ = _litedram_core_init_with_optional_dfi_debug


if __name__ == "__main__":
    litedram_gen.main()
