# Clean LiteDRAM 25 MHz Scaffold (ULX3S-85F)

This branch is intentionally pruned to a minimal SDR SDRAM bring-up scaffold at 25 MHz with UART diagnostics and BIST.

## What Is Included

- `rtl/top_litedram_clean_25.v`: ULX3S top using direct `clk_25mhz` (no PLL)
- `rtl/litedram_native_wrapper_clean.v`: thin wrapper around `litedram_core`
- `rtl/litedram_core_stub.v`: temporary core stub with datasheet-style init/refresh sequencing
- `rtl/litedram_bist.v`: native-port BIST write/read checker
- `rtl/uart_diag_bist.v`: 115200 UART status stream on `ftdi_rxd`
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

## Datasheet Alignment (W9825G6KH A04)

The scaffold init sequence in `litedram_core_stub.v` follows section 7.1 flow:

- 200 us power-up wait
- PRECHARGE ALL
- 8x AUTO REFRESH
- MODE REGISTER SET (BL=1, sequential, CL=2)
- tMRD wait before normal operation

Refresh cadence is set to 8K refresh commands per 64 ms (for TA <= 85C).

## UART + BIST

UART line format (every ~0.5 s at 25 MHz):

`ID=<0|1> IE=<0|1> BD=<0|1> BF=<0|1> EC=<hex32> A=<hex24> G=<hex16> E=<hex16> H=<0|1>`

- `ID`: init done
- `IE`: init error
- `BD`: bist done
- `BF`: bist fail
- `EC`: error count
- `A/G/E`: first failing address/data/expected
- `H`: heartbeat bit

Current scaffold BIST depth is 64 words for fast FPGA iteration.
