# Clean SDRAM 25 MHz Scaffold (ULX3S-85F)

This branch is intentionally pruned to a minimal SDR SDRAM bring-up flow at 25 MHz with:

- source-level SDR SDRAM native controller
- generated LiteDRAM SDR controller path
- UART diagnostics
- native-port BIST

## What Is Included

- `rtl/top_litedram_clean_25.v`: ULX3S top using direct `clk_25mhz` (no PLL)
- `rtl/sdram_native_controller.v`: direct x16 SDR SDRAM controller, default CL=3
- `rtl/litedram_native_wrapper_clean.v`: native-port wrapper with optional LiteDRAM fallback
- `configs/litedram_ulx3s_sdr_25_w9825.yml`: 25 MHz LiteDRAM generator config
- `configs/litedram_ulx3s_sdr_25_w9825_safe_native16.yml`: verified 25 MHz LiteDRAM x16 config
- `scripts/gen_litedram_clean25.sh`: generates `litedram_core.v`
- `scripts/litedram_gen_with_local_modules.py`: local W9825G6KH safe timing module for generation
- `rtl/litedram_core_stub.v`: fallback stub core (`make bit-stub`) for quick RTL iteration
- `rtl/litedram_bist.v`: native-port BIST write/read checker
- `rtl/uart_diag_bist.v`: 115200 UART status stream on `ftdi_rxd`
- `ulx3s-85f-min.lpf`: board constraints
- `Makefile`: single flow for this clean scaffold

## Build

```bash
make bit
```

By default this builds the source-level SDRAM controller (`RTL_DEFINES=-DUSE_CUSTOM_SDRAM`)
and does not include a generated LiteDRAM core in synthesis.

Default synthesis uses `SYNTH_FLAGS=-noabc9`. Do not add `-retime` for the
verified LiteDRAM path; retiming changed the generated controller behavior on
hardware.

Artifacts:

- `build/fpga/top_litedram_clean_25.bit`
- `build/fpga/top_litedram_clean_25.svf`

## Verified LiteDRAM Flow

Generate the core from the checked-in config. This is generator-only: do not
post-process `build/litedram/gateware/litedram_core.v`.

```bash
env LITEDRAM_LOCAL_MODULES=1 \
  LITEDRAM_CFG=configs/litedram_ulx3s_sdr_25_w9825_safe_native16.yml \
  ./scripts/gen_litedram_clean25.sh
```

Build the generated LiteDRAM controller with the native x16 CPU path:

```bash
make bit \
  RTL_DEFINES="-DCPU_NATIVE_16" \
  CLEAN25_CORE=build/litedram/gateware/litedram_core.v \
  BUILD_DIR=build/fpga_litedram_rd4_full_noretime
```

Run the exhaustive full-memory variant:

```bash
make bit \
  RTL_DEFINES="-DCPU_NATIVE_16 -DFULL_MEM_BIST" \
  CLEAN25_CORE=build/litedram/gateware/litedram_core.v \
  BUILD_DIR=build/fpga_litedram_rd4_fullmem_noretime
```

## Datasheet Notes

The SDRAM path targets W9825G6KH-class behavior. The verified LiteDRAM config
uses:

- `sdram_module: W9825G6KH6_25MHzSafe`
- `sdram_phy: GENSDRPHY`
- `sdram_phy_cl: 3`
- `sdram_phy_read_latency: 4`
- `sdram_phy_write_latency: 0`
- native user port width: 16 bits

The local safe timing module uses conservative whole-cycle timings at 25 MHz:
`tRP=2`, `tRCD=2`, `tWR=2`, `tRFC=4`, `tRAS=2`, and `tREFI=64ms/8192`.
This matches the datasheet direction for CL3 operation, 8192 refreshes per
64 ms, and the required power-up/precharge/mode-register/auto-refresh sequence.
Build the source-level SDRAM controller with
`RTL_DEFINES="-DUSE_CUSTOM_SDRAM -DSDRAM_CL2"` only for an explicit CL2
experiment.

## UART + BIST

UART line format (every ~0.5 s at 25 MHz):

`ID=<0|1> IE=<0|1> BD=<0|1> BF=<0|1> PH=<hex8> EC=<hex32> A=<hex24> G=<hex32> E=<hex32> H=<0|1> WC=<hex32> RC=<hex32> BC=<hex32> BW=<hex32> BR=<hex32> BS=<hex4> CR=<0|1> WR=<0|1>`

- `ID`: init done
- `IE`: init error
- `BD`: bist done
- `BF`: bist fail
- `EC`: error count
- `A/G/E`: first failing address/data/expected
- `H`: heartbeat bit
- `WC/RC`: CPU-facing native write/read command counts
- `BC/BW/BR`: native command/write-data/read-data handshake counters
- `BS`: bridge state
- `CR/WR`: native command/write-data ready flags

Default BIST uses 4096-word edge sweeps, cache-line-sized burst windows,
address-alias probes across the 32 MiB space, byte-enable checks, stress
write/read checks, and a short soak. Build with `RTL_DEFINES=-DFULL_MEM_BIST`
to run the exhaustive full-memory sequential sweeps.

Phase values:

- `PH=01`: sequential low-range write/read
- `PH=02`: sequential high-range or full-memory write/read
- `PH=03`: burst-window write/read
- `PH=04`: alias probes
- `PH=05`: byte-enable checks
- `PH=06`: LFSR stress
- `PH=07`: soak/retention
- `PH=08`: done

## Verified Hardware Results

All results below used the generated LiteDRAM core from
`configs/litedram_ulx3s_sdr_25_w9825_safe_native16.yml`, no post-processing,
and no synthesis retiming.

Full-feature BIST:

- bitstream: `build/fpga_litedram_rd4_full_noretime/top_litedram_clean_25.bit`
- result: `BD=1 BF=0 PH=08 EC=00000000`
- counters: `WC=00006913 RC=00006864 BC=0000D177 BW=00006913 BR=00006864`

Full-memory BIST:

- bitstream: `build/fpga_litedram_rd4_fullmem_noretime/top_litedram_clean_25.bit`
- timing: nextpnr max clock `79.09 MHz`, pass at `25.00 MHz`
- result: `BD=1 BF=0 PH=08 EC=00000000`
- counters: `WC=01009113 RC=01009064 BC=02012177 BW=01009113 BR=01009064`

## Program + UART Summary Tool

Use:

```bash
python3 scripts/program_and_listen.py --bit build/fpga/top_litedram_clean_25.bit
```

Verified LiteDRAM runs:

```bash
python3 scripts/program_and_listen.py \
  --bit build/fpga_litedram_rd4_full_noretime/top_litedram_clean_25.bit \
  --seconds 30

python3 scripts/program_and_listen.py \
  --bit build/fpga_litedram_rd4_fullmem_noretime/top_litedram_clean_25.bit \
  --seconds 300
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
