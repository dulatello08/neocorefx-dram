# Clean LiteDRAM 25 MHz Scaffold (ULX3S-85F)

This branch is intentionally pruned to a minimal SDR SDRAM bring-up flow at 25 MHz with:

- generated LiteDRAM core
- UART diagnostics
- native-port BIST

## What Is Included

- `rtl/top_litedram_clean_25.v`: ULX3S top using direct `clk_25mhz` (no PLL)
- `rtl/litedram_native_wrapper_clean.v`: thin wrapper around `litedram_core`
- `configs/litedram_ulx3s_sdr_25_w9825.yml`: 25 MHz LiteDRAM generator config
- `scripts/gen_litedram_clean25.sh`: generates `litedram_core.v`
- `scripts/postprocess_litedram_core.py`: applies CPU-less wrapper compatibility patches
- `rtl/litedram_core_stub.v`: fallback stub core (`make bit-stub`) for quick RTL iteration
- `rtl/litedram_bist.v`: native-port BIST write/read checker
- `rtl/uart_diag_bist.v`: 115200 UART status stream on `ftdi_rxd`
- `ulx3s-85f-min.lpf`: board constraints
- `Makefile`: single flow for this clean scaffold

## Build

```bash
make bit
```

This runs LiteDRAM generation automatically (default core path:
`build/litedram/gateware/litedram_core.v`) before synthesis.

Use the stub path only when needed:

```bash
make bit-stub
```

Artifacts:

- `build/fpga/top_litedram_clean_25.bit`
- `build/fpga/top_litedram_clean_25.svf`

## Core Replacement

To force a specific core file:

```bash
make clean
make bit CLEAN25_CORE=build/litedram/gateware/litedram_core.v
```

## Datasheet Notes

The generator config targets W9825G6KH-class behavior via LiteDRAM's
`MT48LC16M16` SDR profile with CL=2 at 25 MHz.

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

## Program + UART Summary Tool

Use:

```bash
python3 scripts/program_and_listen.py --bit build/fpga/top_litedram_clean_25.bit
```

What it does:

- programs board via fixed `fujprog` path (`/Users/dulat/Downloads/oss-cad-suite/bin/fujprog`)
- auto-detects serial port
- reads UART diagnostics
- summarizes explicit `BIST PASS` / `BIST FAIL` / `BIST INCOMPLETE`

Optional:

```bash
python3 scripts/program_and_listen.py --build --bit build/fpga/top_litedram_clean_25.bit
```
