TOP           := top_litedram_clean_25
BUILD_DIR     := build/fpga
LPF           := ulx3s-85f-min.lpf
DEVICE        := 85k
PACKAGE       := CABGA381
FREQ_MHZ      ?= 25.000
SEED          ?= 1

CLEAN25_CORE  ?= rtl/litedram_core_stub.v
CLEAN25_SRCS  := rtl/litedram_bist.v rtl/uart_diag_bist.v rtl/litedram_native_wrapper_clean.v rtl/top_litedram_clean_25.v $(CLEAN25_CORE)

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

.PHONY: all synth pnr bit prog clean

all: bit

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

synth: | $(BUILD_DIR)
	$(YOSYS) -p "read_verilog $(RTL_DEFINES) $(CLEAN25_SRCS); synth_ecp5 -top $(TOP) -json $(JSON) $(SYNTH_FLAGS)"

pnr: synth
	$(NEXTPNR) --$(DEVICE) --package $(PACKAGE) --json $(JSON) --lpf $(LPF) --textcfg $(CFG) --freq $(FREQ_MHZ) --seed $(SEED) $(NEXTPNR_FLAGS)

bit: pnr
	$(ECPPACK) --compress --svf $(SVF) $(CFG) $(BIT)

prog: bit
	fujprog $(BIT)

clean:
	rm -rf $(BUILD_DIR)
