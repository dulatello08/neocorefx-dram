# ULX3S LiteDRAM Wrapper + Standalone Harness

This workspace generates and integrates a LiteDRAM SDR core for ULX3S-85F in two forms:

- `rtl/litedram_native_wrapper.v`: reusable non-standalone wrapper exposing the native LiteDRAM user port
- `rtl/top_litedram_standalone.v`: board harness that instantiates the wrapper plus a tiny HDL traffic generator

## Files

- `configs/litedram_ulx3s_sdr_60_mt48lc.yml`: default 60 MHz MT48LC bring-up config
- `configs/litedram_ulx3s_sdr_150.yml`: strict 150 MHz fallback profile
- `configs/litedram_ulx3s_sdr_166.yml`: experimental 166.666 MHz config
- `scripts/gen_litedram.sh`: create/patch venv + generate core
- `scripts/patch_litedram_env.py`: compatibility patching for current Python/LiteX stack
- `scripts/postprocess_litedram_core.py`: postprocess generated core for CPU-less use
- `rtl/litedram_native_wrapper.v`: reusable wrapper around the generated `litedram_core`
- `rtl/pll_25_to_60.v`: default PLL profile
- `rtl/pll_25_to_150.v`: strict 150 MHz PLL profile
- `rtl/pll_25_to_166.v`: experimental PLL profile
- `rtl/litedram_test_master.v`: standalone harness traffic generator/checker
- `rtl/top_litedram_standalone.v`: standalone ULX3S top that sits on the reusable wrapper
- `ulx3s-85f-min.lpf`: board constraints (provided)

## Build

Default build creates a conservative 60 MHz MT48LC SDRAM bring-up bitstream:

```bash
make bit
```

Useful make targets:

```bash
make prog
make bit-mt48lc60
make bit-strict150
make bit-src-strict150
make bit-experimental166
make replay-strict150
make replay-experimental166
make bit-clean25
```

Artifacts:

- `build/fpga/top_litedram_standalone.bit`
- `build/fpga/top_litedram_standalone.svf`
- `build/fpga/top_litedram_clean_25.bit`
- `build/fpga/top_litedram_clean_25.svf`

## Clean 25 MHz Scaffold

`make bit-clean25` builds a separate, minimal LiteDRAM scaffold path:

- top: `rtl/top_litedram_clean_25.v`
- wrapper: `rtl/litedram_native_wrapper_clean.v`
- default core: `rtl/litedram_core_stub.v`
- system clock target: direct `clk_25mhz` (no PLL), with optional SDRAM clock inversion in ODDR

This target does not depend on `configs/` or `scripts/gen_litedram.sh`.

To try a real generated core later, override the core source at build time:

```bash
make bit-clean25 CLEAN25_CORE=build/litedram/gateware/litedram_core.v
```

## Integration

Instantiate `litedram_native_wrapper` inside a larger top when you do not want the built-in test master. It exposes:

- `clk` / `rst`
- `user_clk` / `user_rst`
- the LiteDRAM native command, write-data, and read-data channels
- ULX3S SDR SDRAM pins

## LED status

- Before failure, `led[0]`: PLL locked
- Before failure, `led[1]`: reset released
- Before failure, `led[2]`: test done
- Before failure, `led[3]`: test pass indicator (`done & ~fail`)
- Before failure, `led[4]`: test fail
- Before failure, `led[5]`: heartbeat
- Before failure, `led[6]`: SDRAM init complete and delayed test start released
- Before failure, `led[7]`: LiteDRAM `init_error` output
- After failure, LEDs use nibble pages: `led[7]` stays on, `led[6:4]` is the page number, and `led[3:0]` is the page value. Pages are status low nibble, status high nibble, got low nibble, got high nibble, expected low nibble, expected high nibble, failing address low nibble, error count low nibble.

## Notes

- `make bit` and `make bit-mt48lc60` rebuild from `configs/litedram_ulx3s_sdr_60_mt48lc.yml`.
- `make prog` builds the 60 MHz image and programs the attached board with `fujprog`.
- The 60 MHz MT48LC profile uses LiteDRAM's `MT48LC16M16` module and a 25 MHz to 60 MHz ECP5 PLL.
- The test master waits about 1 ms after reset before issuing SDRAM traffic.
- `make bit-strict150` copies the proven strict-150 snapshot artifacts into `build/fpga/`.
- `make bit-src-strict150` and `make bit-experimental166` rebuild from the current RTL/generator stack.
- The current LiteDRAM regeneration stack does not reproduce the historical 150 MHz closure point yet, so the frozen strict-150 snapshot is kept as an explicit fallback target.
- The 166.666 MHz profile is kept as an experimental overclock path; it currently reproduces at 158.15 MHz Fmax and requires `--timing-allow-fail`.
- The generated LiteDRAM core still needs the postprocess step so the SDRAM DQ bus is `inout` and the user port is ungated in CPU-less mode.
