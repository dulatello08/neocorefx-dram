# Clean LiteDRAM 25 MHz Scaffold (ULX3S-85F)

This branch is intentionally pruned to a minimal scaffold for SDR SDRAM bring-up at 25 MHz.

## What Is Included

- `rtl/top_litedram_clean_25.v`: ULX3S top using direct `clk_25mhz` (no PLL)
- `rtl/litedram_native_wrapper_clean.v`: thin wrapper around `litedram_core`
- `rtl/litedram_core_stub.v`: temporary core stub so bitstream builds now
- `ulx3s-85f-min.lpf`: board constraints
- `Makefile`: single flow for this clean scaffold

## Build

```bash
make bit
```

Artifacts:

- `build/fpga/top_litedram_clean_25.bit`
- `build/fpga/top_litedram_clean_25.svf`

## Core Replacement

When you have a real LiteDRAM core file, point the build at it:

```bash
make clean
make bit CLEAN25_CORE=build/litedram/gateware/litedram_core.v
```
