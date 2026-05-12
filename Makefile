TOP           := top_litedram_clean_25
BUILD_DIR     := build/fpga
LPF           := ulx3s-85f-min.lpf
DEVICE        := 85k
PACKAGE       := CABGA381
FREQ_MHZ      ?= 25.000
SEED          ?= 1

LITEDRAM_CFG  ?= configs/litedram_ulx3s_sdr_25_w9825.yml
CORE_V        := build/litedram/gateware/litedram_core.v
CLEAN25_CORE  ?=
CLEAN25_SRCS  = rtl/litedram_test_master.v rtl/litedram_bist.v rtl/litedram_csr_init.v rtl/uart_diag_bist.v rtl/litedram_native_bridge_32to16.v rtl/sdram_native_controller.v rtl/litedram_native_wrapper_clean.v rtl/top_litedram_clean_25.v $(CLEAN25_CORE)

YOSYS         ?= yosys
NEXTPNR       ?= nextpnr-ecp5
ECPPACK       ?= ecppack
SYNTH_FLAGS   ?= -noabc9
NEXTPNR_FLAGS ?= --tmg-ripup
RTL_DEFINES   ?= -DUSE_CUSTOM_SDRAM

JSON          := $(BUILD_DIR)/$(TOP).json
CFG           := $(BUILD_DIR)/$(TOP).config
BIT           := $(BUILD_DIR)/$(TOP).bit
SVF           := $(BUILD_DIR)/$(TOP).svf

.PHONY: all gen synth pnr bit bit-stub prog clean

all: bit

$(CORE_V): $(LITEDRAM_CFG) scripts/gen_litedram_clean25.sh
	LITEDRAM_CFG=$(LITEDRAM_CFG) ./scripts/gen_litedram_clean25.sh

gen: $(CORE_V)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

synth: $(CLEAN25_CORE) | $(BUILD_DIR)
	$(YOSYS) -p "read_verilog $(RTL_DEFINES) $(CLEAN25_SRCS); synth_ecp5 -top $(TOP) -json $(JSON) $(SYNTH_FLAGS)"

pnr: synth
	$(NEXTPNR) --$(DEVICE) --package $(PACKAGE) --json $(JSON) --lpf $(LPF) --textcfg $(CFG) --freq $(FREQ_MHZ) --seed $(SEED) $(NEXTPNR_FLAGS)

bit: pnr
	$(ECPPACK) --compress --svf $(SVF) $(CFG) $(BIT)

bit-stub: CLEAN25_CORE=rtl/litedram_core_stub.v
bit-stub: bit

prog: bit
	fujprog $(BIT)

clean:
	rm -rf $(BUILD_DIR)
