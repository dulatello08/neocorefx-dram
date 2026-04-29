TOP           := top_litedram_standalone
BUILD_DIR     := build/fpga
LPF           := ulx3s-85f-min.lpf
DEVICE        := 85k
PACKAGE       := CABGA381
FREQ_MHZ      ?= 60.000
SEED          ?= 1

LITEDRAM_CFG  ?= configs/litedram_ulx3s_sdr_60_mt48lc.yml
CORE_V        := build/litedram/gateware/litedram_core.v
PLL_SRC       ?= rtl/pll_25_to_60.v
RTL_SRCS      := $(PLL_SRC) rtl/rv_regslice.v rtl/litedram_csr_init.v rtl/litedram_native_wrapper.v rtl/litedram_test_master.v rtl/uart_diag_tx.v rtl/top_litedram_standalone.v $(CORE_V)
SMOKE_TOP     := top_sdram_smoke
SMOKE_SRCS    := $(PLL_SRC) rtl/uart_diag_tx.v rtl/uart_smoke_tx.v rtl/sdram_smoke_controller.v rtl/top_sdram_smoke.v
NATIVE_TOP    := top_sdram_native_standalone
NATIVE_SRCS   := $(PLL_SRC) rtl/litedram_test_master.v rtl/uart_diag_tx.v rtl/sdram_native_controller.v rtl/top_sdram_native_standalone.v
CLEAN25_TOP   := top_litedram_clean_25
CLEAN25_CORE  ?= rtl/litedram_core_stub.v
CLEAN25_SRCS  := rtl/litedram_native_wrapper_clean.v rtl/top_litedram_clean_25.v $(CLEAN25_CORE)

YOSYS         ?= yosys
NEXTPNR       ?= nextpnr-ecp5
ECPPACK       ?= ecppack
SYNTH_FLAGS   ?= -noabc9 -retime
NEXTPNR_FLAGS ?= --tmg-ripup
RTL_DEFINES   ?=

JSON          := $(BUILD_DIR)/$(TOP).json
CFG           := $(BUILD_DIR)/$(TOP).config
BIT           := $(BUILD_DIR)/$(TOP).bit
SVF           := $(BUILD_DIR)/$(TOP).svf
SMOKE_JSON    := $(BUILD_DIR)/$(SMOKE_TOP).json
SMOKE_CFG     := $(BUILD_DIR)/$(SMOKE_TOP).config
SMOKE_BIT     := $(BUILD_DIR)/$(SMOKE_TOP).bit
SMOKE_SVF     := $(BUILD_DIR)/$(SMOKE_TOP).svf
NATIVE_JSON   := $(BUILD_DIR)/$(NATIVE_TOP).json
NATIVE_CFG    := $(BUILD_DIR)/$(NATIVE_TOP).config
NATIVE_BIT    := $(BUILD_DIR)/$(NATIVE_TOP).bit
NATIVE_SVF    := $(BUILD_DIR)/$(NATIVE_TOP).svf
CLEAN25_JSON  := $(BUILD_DIR)/$(CLEAN25_TOP).json
CLEAN25_CFG   := $(BUILD_DIR)/$(CLEAN25_TOP).config
CLEAN25_BIT   := $(BUILD_DIR)/$(CLEAN25_TOP).bit
CLEAN25_SVF   := $(BUILD_DIR)/$(CLEAN25_TOP).svf

.PHONY: all gen synth pnr bit bit-src bit-smoke bit-native bit-clean25 prog prog-smoke prog-native clean

all: bit

gen:
	LITEDRAM_CFG=$(LITEDRAM_CFG) ./scripts/gen_litedram.sh

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

synth: gen | $(BUILD_DIR)
	$(YOSYS) -p "read_verilog $(RTL_DEFINES) $(RTL_SRCS); synth_ecp5 -top $(TOP) -json $(JSON) $(SYNTH_FLAGS)"

pnr: synth
	$(NEXTPNR) --$(DEVICE) --package $(PACKAGE) --json $(JSON) --lpf $(LPF) --textcfg $(CFG) --freq $(FREQ_MHZ) --seed $(SEED) $(NEXTPNR_FLAGS)

bit: bit-src

bit-src: pnr
	$(ECPPACK) --compress --svf $(SVF) $(CFG) $(BIT)

bit-smoke: | $(BUILD_DIR)
	$(YOSYS) -p "read_verilog $(SMOKE_SRCS); synth_ecp5 -top $(SMOKE_TOP) -json $(SMOKE_JSON) $(SYNTH_FLAGS)"
	$(NEXTPNR) --$(DEVICE) --package $(PACKAGE) --json $(SMOKE_JSON) --lpf $(LPF) --textcfg $(SMOKE_CFG) --freq 60.000 --seed $(SEED) $(NEXTPNR_FLAGS)
	$(ECPPACK) --compress --svf $(SMOKE_SVF) $(SMOKE_CFG) $(SMOKE_BIT)

bit-native: | $(BUILD_DIR)
	$(YOSYS) -p "read_verilog $(NATIVE_SRCS); synth_ecp5 -top $(NATIVE_TOP) -json $(NATIVE_JSON) $(SYNTH_FLAGS)"
	$(NEXTPNR) --$(DEVICE) --package $(PACKAGE) --json $(NATIVE_JSON) --lpf $(LPF) --textcfg $(NATIVE_CFG) --freq 60.000 --seed $(SEED) $(NEXTPNR_FLAGS)
	$(ECPPACK) --compress --svf $(NATIVE_SVF) $(NATIVE_CFG) $(NATIVE_BIT)

bit-clean25: | $(BUILD_DIR)
	$(YOSYS) -p "read_verilog $(CLEAN25_SRCS); synth_ecp5 -top $(CLEAN25_TOP) -json $(CLEAN25_JSON) $(SYNTH_FLAGS)"
	$(NEXTPNR) --$(DEVICE) --package $(PACKAGE) --json $(CLEAN25_JSON) --lpf $(LPF) --textcfg $(CLEAN25_CFG) --freq 25.000 --seed $(SEED) $(NEXTPNR_FLAGS)
	$(ECPPACK) --compress --svf $(CLEAN25_SVF) $(CLEAN25_CFG) $(CLEAN25_BIT)

prog: bit-src
	fujprog $(BIT)

prog-smoke: bit-smoke
	fujprog $(SMOKE_BIT)

prog-native: bit-native
	fujprog $(NATIVE_BIT)

clean:
	rm -rf $(BUILD_DIR)
