`default_nettype none

module top_litedram_clean_25 (
    input  wire         clk_25mhz,
    output wire [7:0]   led,
    output wire         ftdi_rxd,

    output wire         sdram_clk,
    output wire         sdram_cke,
    output wire         sdram_csn,
    output wire         sdram_wen,
    output wire         sdram_rasn,
    output wire         sdram_casn,
    output wire [12:0]  sdram_a,
    output wire [1:0]   sdram_ba,
    output wire [1:0]   sdram_dqm,
    inout  wire [15:0]  sdram_d
);

localparam integer CPU_ADDR_WIDTH = 23;
`ifdef CPU_NATIVE_16
localparam integer CPU_DATA_WIDTH = 16;
`else
localparam integer CPU_DATA_WIDTH = 32;
`endif
`ifdef SDRAM_CLK_NONINVERT
localparam integer SDRAM_CLK_INVERT = 0;
`else
localparam integer SDRAM_CLK_INVERT = 1;
`endif
`ifdef SDRAM_CL2
localparam integer SDRAM_CAS_LATENCY = 2;
`else
localparam integer SDRAM_CAS_LATENCY = 3;
`endif
`ifdef BIST_START_DELAY_OVERRIDE
localparam integer BIST_START_DELAY_CYCLES = `BIST_START_DELAY_OVERRIDE;
`else
localparam integer BIST_START_DELAY_CYCLES = 24'd5000000; // ~200ms @ 25MHz
`endif
`ifdef SIMPLE_TEST_WORDS_OVERRIDE
localparam integer SIMPLE_TEST_WORDS = `SIMPLE_TEST_WORDS_OVERRIDE;
`elsif SIMPLE_TEST_ONE_WORD
localparam integer SIMPLE_TEST_WORDS = 1;
`else
localparam integer SIMPLE_TEST_WORDS = 64;
`endif
`ifdef SIMPLE_WRITE_GAP
localparam integer SIMPLE_WRITE_GAP_CYCLES = `SIMPLE_WRITE_GAP;
`else
localparam integer SIMPLE_WRITE_GAP_CYCLES = 0;
`endif
`ifdef SIMPLE_ADDR_STRIDE_OVERRIDE
localparam integer SIMPLE_ADDR_STRIDE = `SIMPLE_ADDR_STRIDE_OVERRIDE;
`else
localparam integer SIMPLE_ADDR_STRIDE = 1;
`endif
localparam integer FULL_MEM_WORDS = (1 << CPU_ADDR_WIDTH);
`ifdef FULL_MEM_BIST
localparam integer BIST_SEQ_WORDS = FULL_MEM_WORDS;
localparam integer BIST_BURST_WINDOWS = 4096;
localparam integer BIST_STRESS_ITERS = 4096;
localparam integer BIST_SOAK_LOOPS = 2;
`else
localparam integer BIST_SEQ_WORDS = 4096;
localparam integer BIST_BURST_WINDOWS = 2048;
localparam integer BIST_STRESS_ITERS = 2048;
localparam integer BIST_SOAK_LOOPS = 2;
`endif

wire clk_sys = clk_25mhz;

reg [7:0] por_count = 8'd0;
always @(posedge clk_sys) begin
    if (!por_count[7]) begin
        por_count <= por_count + 8'd1;
    end
end

wire sys_rst = ~por_count[7];

wire init_done;
wire init_error;
wire user_clk;
wire user_rst;
reg [23:0] bist_start_delay = 24'd0;
wire core_ready = (bist_start_delay == BIST_START_DELAY_CYCLES);

always @(posedge user_clk) begin
    if (user_rst) begin
        bist_start_delay <= 24'd0;
    end else if (!core_ready) begin
        bist_start_delay <= bist_start_delay + 24'd1;
    end
end

wire [CPU_ADDR_WIDTH-1:0] user_cmd_addr;
wire user_cmd_ready;
wire user_cmd_valid;
wire user_cmd_we;
wire [CPU_DATA_WIDTH-1:0] user_rdata_data;
wire user_rdata_ready;
wire user_rdata_valid;
wire [CPU_DATA_WIDTH-1:0] user_wdata_data;
wire user_wdata_ready;
wire user_wdata_valid;
wire [CPU_DATA_WIDTH/8-1:0] user_wdata_we;
wire [31:0] bridge_dn_cmd_count;
wire [31:0] bridge_dn_wdata_count;
wire [31:0] bridge_dn_rdata_count;
wire [31:0] bridge_dn_cmd_valid_count;
wire [31:0] bridge_dn_wdata_valid_count;
wire [31:0] bridge_dn_wdata_ready_count;
wire [3:0]  bridge_state;
wire bridge_core_init_done;
wire bridge_core_cmd_ready;
wire bridge_core_wdata_ready;
wire [15:0] csr_debug_read_data;
wire [15:0] csr_debug_error_read_data;
wire [15:0] csr_debug_error_expected;
wire [2:0]  csr_debug_error_bl_sel;
wire dbg_dfi_cs_n;
wire dbg_dfi_ras_n;
wire dbg_dfi_cas_n;
wire dbg_dfi_we_n;
wire dbg_dfi_cke;
wire dbg_dfi_wrdata_en;
wire dbg_dfi_rddata_en;
wire dbg_dfi_rddata_valid;
wire dbg_sdram_dq_oe;
wire [12:0] dbg_dfi_address;
wire [1:0] dbg_dfi_bank;
wire [15:0] dbg_dfi_wrdata;
wire [1:0] dbg_dfi_mask;
wire [15:0] dbg_dfi_rddata;

litedram_native_wrapper_clean #(
    .USER_ADDR_WIDTH(CPU_ADDR_WIDTH),
    .USER_DATA_WIDTH(CPU_DATA_WIDTH),
    .CAS_LATENCY(SDRAM_CAS_LATENCY),
    .SDRAM_CLK_INVERT(SDRAM_CLK_INVERT)
) u_litedram (
    .clk             (clk_sys),
    .rst             (sys_rst),
    .init_done       (init_done),
    .init_error      (init_error),
    .user_clk        (user_clk),
    .user_rst        (user_rst),
    .user_cmd_addr   (user_cmd_addr),
    .user_cmd_ready  (user_cmd_ready),
    .user_cmd_valid  (user_cmd_valid),
    .user_cmd_we     (user_cmd_we),
    .user_rdata_data (user_rdata_data),
    .user_rdata_ready(user_rdata_ready),
    .user_rdata_valid(user_rdata_valid),
    .user_wdata_data (user_wdata_data),
    .user_wdata_ready(user_wdata_ready),
    .user_wdata_valid(user_wdata_valid),
    .user_wdata_we   (user_wdata_we),
    .dbg_bridge_dn_cmd_count(bridge_dn_cmd_count),
    .dbg_bridge_dn_wdata_count(bridge_dn_wdata_count),
    .dbg_bridge_dn_rdata_count(bridge_dn_rdata_count),
    .dbg_bridge_dn_cmd_valid_count(bridge_dn_cmd_valid_count),
    .dbg_bridge_dn_wdata_valid_count(bridge_dn_wdata_valid_count),
    .dbg_bridge_dn_wdata_ready_count(bridge_dn_wdata_ready_count),
    .dbg_bridge_state(bridge_state),
    .dbg_core_init_done(bridge_core_init_done),
    .dbg_core_cmd_ready(bridge_core_cmd_ready),
    .dbg_core_wdata_ready(bridge_core_wdata_ready),
    .dbg_csr_read_data(csr_debug_read_data),
    .dbg_csr_error_read_data(csr_debug_error_read_data),
    .dbg_csr_error_expected(csr_debug_error_expected),
    .dbg_csr_error_bl_sel(csr_debug_error_bl_sel),
    .dbg_dfi_cs_n(dbg_dfi_cs_n),
    .dbg_dfi_ras_n(dbg_dfi_ras_n),
    .dbg_dfi_cas_n(dbg_dfi_cas_n),
    .dbg_dfi_we_n(dbg_dfi_we_n),
    .dbg_dfi_cke(dbg_dfi_cke),
    .dbg_dfi_wrdata_en(dbg_dfi_wrdata_en),
    .dbg_dfi_rddata_en(dbg_dfi_rddata_en),
    .dbg_dfi_rddata_valid(dbg_dfi_rddata_valid),
    .dbg_sdram_dq_oe(dbg_sdram_dq_oe),
    .dbg_dfi_address(dbg_dfi_address),
    .dbg_dfi_bank(dbg_dfi_bank),
    .dbg_dfi_wrdata(dbg_dfi_wrdata),
    .dbg_dfi_wrdata_mask(dbg_dfi_mask),
    .dbg_dfi_rddata(dbg_dfi_rddata),
    .sdram_clk       (sdram_clk),
    .sdram_cke       (sdram_cke),
    .sdram_csn       (sdram_csn),
    .sdram_wen       (sdram_wen),
    .sdram_rasn      (sdram_rasn),
    .sdram_casn      (sdram_casn),
    .sdram_a         (sdram_a),
    .sdram_ba        (sdram_ba),
    .sdram_dqm       (sdram_dqm),
    .sdram_d         (sdram_d)
);

wire bist_done;
wire bist_fail;
wire [31:0] bist_error_count;
wire bist_heartbeat;
wire [CPU_ADDR_WIDTH-1:0] bist_first_error_addr;
wire [CPU_DATA_WIDTH-1:0] bist_first_error_got;
wire [CPU_DATA_WIDTH-1:0] bist_first_error_expected;
wire [31:0] bist_write_cmd_count;
wire [31:0] bist_write_data_count;
wire [31:0] bist_read_cmd_count;
wire [31:0] bist_read_data_count;
wire [CPU_DATA_WIDTH-1:0] bist_first_read_got;
wire [CPU_DATA_WIDTH-1:0] bist_first_read_expected;
wire [CPU_ADDR_WIDTH-1:0] bist_first_read_addr;
wire [CPU_DATA_WIDTH-1:0] bist_read_sample0;
wire [CPU_DATA_WIDTH-1:0] bist_read_sample1;
wire [CPU_DATA_WIDTH-1:0] bist_read_sample2;
wire [CPU_DATA_WIDTH-1:0] bist_read_sample3;
wire [7:0] bist_phase;

`ifdef CSR_DFI_BIST_DEBUG
wire [31:0] uart_first_error_got = {13'd0, csr_debug_error_bl_sel, csr_debug_error_read_data};
wire [31:0] uart_first_error_expected = {16'd0, csr_debug_error_expected};
wire [31:0] uart_read_sample0 = {16'd0, csr_debug_read_data};
wire [31:0] uart_read_sample1 = {31'd0, init_error};
wire [31:0] uart_read_sample2 = 32'd0;
wire [31:0] uart_read_sample3 = 32'd0;
`elsif LITEDRAM_DFI_DEBUG
`ifndef LITEDRAM_EXPOSE_DFI_DEBUG
`define LITEDRAM_DFI_DEBUG_NO_PORTS
`endif
`ifdef LITEDRAM_DFI_DEBUG_NO_PORTS
wire [31:0] uart_first_error_got = 32'h0000_C057;
wire [31:0] uart_first_error_expected = 32'h0000_DF1D;
wire [31:0] uart_read_sample0 = 32'd0;
wire [31:0] uart_read_sample1 = 32'd0;
wire [31:0] uart_read_sample2 = 32'd0;
wire [31:0] uart_read_sample3 = 32'd0;
`else
wire dbg_dfi_write_cmd = core_ready && !dbg_dfi_cs_n &&  dbg_dfi_ras_n && !dbg_dfi_cas_n && !dbg_dfi_we_n;
wire dbg_dfi_read_cmd  = core_ready && !dbg_dfi_cs_n &&  dbg_dfi_ras_n && !dbg_dfi_cas_n &&  dbg_dfi_we_n;
wire dbg_dfi_act_cmd   = core_ready && !dbg_dfi_cs_n && !dbg_dfi_ras_n &&  dbg_dfi_cas_n &&  dbg_dfi_we_n;
wire dbg_dfi_ref_cmd   = core_ready && !dbg_dfi_cs_n && !dbg_dfi_ras_n && !dbg_dfi_cas_n &&  dbg_dfi_we_n;
wire dbg_pin_write_cmd = core_ready && !sdram_csn &&  sdram_rasn && !sdram_casn && !sdram_wen;
wire dbg_pin_read_cmd  = core_ready && !sdram_csn &&  sdram_rasn && !sdram_casn &&  sdram_wen;
wire dbg_pin_act_cmd   = core_ready && !sdram_csn && !sdram_rasn &&  sdram_casn &&  sdram_wen;
wire dbg_pin_ref_cmd   = core_ready && !sdram_csn && !sdram_rasn && !sdram_casn &&  sdram_wen;
wire [15:0] dbg_dfi_addr_pack = {1'b0, dbg_dfi_bank, dbg_dfi_address};
wire [15:0] dbg_pin_addr_pack = {1'b0, sdram_ba, sdram_a};
wire [15:0] dbg_dfi_ctrl_pack = {
    5'd0,
    dbg_dfi_mask,
    dbg_dfi_wrdata_en,
    dbg_dfi_rddata_en,
    dbg_dfi_cke,
    dbg_dfi_cs_n,
    dbg_dfi_ras_n,
    dbg_dfi_cas_n,
    dbg_dfi_we_n,
    1'b0
};

reg [31:0] dfi_write_cmd_count = 32'd0;
reg [31:0] dfi_wrdata_en_count = 32'd0;
reg [31:0] dfi_read_cmd_count = 32'd0;
reg [31:0] dfi_rddata_en_count = 32'd0;
reg [31:0] dfi_write_cmd_wdata_count = 32'd0;
reg [31:0] dfi_write_cmd_no_wdata_count = 32'd0;
reg [31:0] dfi_wrdata_no_cmd_count = 32'd0;
reg [31:0] dfi_write_mask0_count = 32'd0;
reg [31:0] dfi_write_masked_count = 32'd0;
reg [31:0] dfi_act_count = 32'd0;
reg [31:0] dfi_ref_count = 32'd0;
reg [15:0] dfi_first_write_cmd_data = 16'd0;
reg [15:0] dfi_first_wrdata_en_data = 16'd0;
reg [15:0] dfi_last_wrdata_en_data = 16'd0;
reg [15:0] dfi_first_nonzero_wrdata = 16'd0;
reg [15:0] dfi_first_nonzero_addr = 16'd0;
reg [15:0] dfi_first_act_addr = 16'd0;
reg [15:0] dfi_first_read_addr = 16'd0;
reg [15:0] dfi_last_write_addr = 16'd0;
reg [15:0] dfi_last_write_ctrl = 16'd0;
reg [1:0] dfi_write_sample_count = 2'd0;
reg [1:0] pin_write_sample_count = 2'd0;
reg [15:0] dfi_write_addr_sample0 = 16'd0;
reg [15:0] dfi_write_addr_sample1 = 16'd0;
reg [15:0] dfi_write_addr_sample2 = 16'd0;
reg [15:0] dfi_write_data_sample0 = 16'd0;
reg [15:0] dfi_write_data_sample1 = 16'd0;
reg [15:0] dfi_write_data_sample2 = 16'd0;
reg [15:0] pin_write_addr_sample0 = 16'd0;
reg [15:0] pin_write_addr_sample1 = 16'd0;
reg [15:0] pin_write_addr_sample2 = 16'd0;
reg [15:0] pin_write_data_sample0 = 16'd0;
reg [15:0] pin_write_data_sample1 = 16'd0;
reg [15:0] pin_write_data_sample2 = 16'd0;
reg [1:0] pin_write_dqm_sample0 = 2'd0;
reg [1:0] pin_write_dqm_sample1 = 2'd0;
reg [1:0] pin_write_dqm_sample2 = 2'd0;
reg pin_write_cke_sample0 = 1'b0;
reg [15:0] pin_read_addr_sample0 = 16'd0;
reg [15:0] pin_read_addr_sample1 = 16'd0;
reg [15:0] pin_read_addr_sample2 = 16'd0;
reg [15:0] pin_read_data_sample0 = 16'd0;
reg [15:0] pin_read_data_sample1 = 16'd0;
reg [15:0] pin_read_data_sample2 = 16'd0;
reg [15:0] pin_read_data_sample3 = 16'd0;
reg [2:0] pin_read_sample_index = 3'd0;
reg [2:0] pin_read_cmd_sample_count = 3'd0;
reg pin_first_read_seen = 1'b0;
reg pin_read_sample_active = 1'b0;
reg [2:0] dfi_rddata_sample_count = 3'd0;
reg [15:0] dfi_rddata_sample0 = 16'd0;
reg [15:0] dfi_rddata_sample1 = 16'd0;
reg [15:0] dfi_rddata_sample2 = 16'd0;
reg [15:0] dfi_rddata_sample3 = 16'd0;
reg dfi_rddata_oe_sample0 = 1'b0;
reg dfi_rddata_oe_sample1 = 1'b0;
reg dfi_rddata_oe_sample2 = 1'b0;
reg dfi_rddata_oe_sample3 = 1'b0;
reg [2:0] dfi_read_sample_count = 3'd0;
reg [15:0] dfi_read_addr_sample0 = 16'd0;
reg [15:0] dfi_read_addr_sample1 = 16'd0;
reg [15:0] dfi_read_addr_sample2 = 16'd0;
reg [2:0] dfi_cmd_trace_count = 3'd0;
reg [15:0] dfi_cmd_trace_addr0 = 16'd0;
reg [15:0] dfi_cmd_trace_addr1 = 16'd0;
reg [15:0] dfi_cmd_trace_addr2 = 16'd0;
reg [15:0] dfi_cmd_trace_addr3 = 16'd0;
reg [15:0] dfi_cmd_trace_ctrl0 = 16'd0;
reg [15:0] dfi_cmd_trace_ctrl1 = 16'd0;
reg [15:0] dfi_cmd_trace_ctrl2 = 16'd0;
reg [15:0] dfi_cmd_trace_ctrl3 = 16'd0;
reg [2:0] pin_cmd_trace_count = 3'd0;
reg [15:0] pin_cmd_trace_addr0 = 16'd0;
reg [15:0] pin_cmd_trace_addr1 = 16'd0;
reg [15:0] pin_cmd_trace_addr2 = 16'd0;
reg [15:0] pin_cmd_trace_addr3 = 16'd0;
reg [15:0] pin_cmd_trace_ctrl0 = 16'd0;
reg [15:0] pin_cmd_trace_ctrl1 = 16'd0;
reg [15:0] pin_cmd_trace_ctrl2 = 16'd0;
reg [15:0] pin_cmd_trace_ctrl3 = 16'd0;
reg dfi_first_act_seen = 1'b0;
reg dfi_first_read_seen = 1'b0;
reg dfi_first_write_seen = 1'b0;
reg dfi_first_wrdata_seen = 1'b0;
reg dfi_first_nonzero_seen = 1'b0;

always @(posedge user_clk) begin
    if (user_rst) begin
        dfi_write_cmd_count <= 32'd0;
        dfi_wrdata_en_count <= 32'd0;
        dfi_read_cmd_count <= 32'd0;
        dfi_rddata_en_count <= 32'd0;
        dfi_write_cmd_wdata_count <= 32'd0;
        dfi_write_cmd_no_wdata_count <= 32'd0;
        dfi_wrdata_no_cmd_count <= 32'd0;
        dfi_write_mask0_count <= 32'd0;
        dfi_write_masked_count <= 32'd0;
        dfi_act_count <= 32'd0;
        dfi_ref_count <= 32'd0;
        dfi_first_write_cmd_data <= 16'd0;
        dfi_first_wrdata_en_data <= 16'd0;
        dfi_last_wrdata_en_data <= 16'd0;
        dfi_first_nonzero_wrdata <= 16'd0;
        dfi_first_nonzero_addr <= 16'd0;
        dfi_first_act_addr <= 16'd0;
        dfi_first_read_addr <= 16'd0;
        dfi_last_write_addr <= 16'd0;
        dfi_last_write_ctrl <= 16'd0;
        dfi_write_sample_count <= 2'd0;
        pin_write_sample_count <= 2'd0;
        dfi_write_addr_sample0 <= 16'd0;
        dfi_write_addr_sample1 <= 16'd0;
        dfi_write_addr_sample2 <= 16'd0;
        dfi_write_data_sample0 <= 16'd0;
        dfi_write_data_sample1 <= 16'd0;
        dfi_write_data_sample2 <= 16'd0;
        pin_write_addr_sample0 <= 16'd0;
        pin_write_addr_sample1 <= 16'd0;
        pin_write_addr_sample2 <= 16'd0;
        pin_write_data_sample0 <= 16'd0;
        pin_write_data_sample1 <= 16'd0;
        pin_write_data_sample2 <= 16'd0;
        pin_write_dqm_sample0 <= 2'd0;
        pin_write_dqm_sample1 <= 2'd0;
        pin_write_dqm_sample2 <= 2'd0;
        pin_write_cke_sample0 <= 1'b0;
        pin_read_addr_sample0 <= 16'd0;
        pin_read_addr_sample1 <= 16'd0;
        pin_read_addr_sample2 <= 16'd0;
        pin_read_data_sample0 <= 16'd0;
        pin_read_data_sample1 <= 16'd0;
        pin_read_data_sample2 <= 16'd0;
        pin_read_data_sample3 <= 16'd0;
        pin_read_sample_index <= 3'd0;
        pin_read_cmd_sample_count <= 3'd0;
        pin_first_read_seen <= 1'b0;
        pin_read_sample_active <= 1'b0;
        dfi_rddata_sample_count <= 3'd0;
        dfi_rddata_sample0 <= 16'd0;
        dfi_rddata_sample1 <= 16'd0;
        dfi_rddata_sample2 <= 16'd0;
        dfi_rddata_sample3 <= 16'd0;
        dfi_rddata_oe_sample0 <= 1'b0;
        dfi_rddata_oe_sample1 <= 1'b0;
        dfi_rddata_oe_sample2 <= 1'b0;
        dfi_rddata_oe_sample3 <= 1'b0;
        dfi_read_sample_count <= 3'd0;
        dfi_read_addr_sample0 <= 16'd0;
        dfi_read_addr_sample1 <= 16'd0;
        dfi_read_addr_sample2 <= 16'd0;
        dfi_cmd_trace_count <= 3'd0;
        dfi_cmd_trace_addr0 <= 16'd0;
        dfi_cmd_trace_addr1 <= 16'd0;
        dfi_cmd_trace_addr2 <= 16'd0;
        dfi_cmd_trace_addr3 <= 16'd0;
        dfi_cmd_trace_ctrl0 <= 16'd0;
        dfi_cmd_trace_ctrl1 <= 16'd0;
        dfi_cmd_trace_ctrl2 <= 16'd0;
        dfi_cmd_trace_ctrl3 <= 16'd0;
        pin_cmd_trace_count <= 3'd0;
        pin_cmd_trace_addr0 <= 16'd0;
        pin_cmd_trace_addr1 <= 16'd0;
        pin_cmd_trace_addr2 <= 16'd0;
        pin_cmd_trace_addr3 <= 16'd0;
        pin_cmd_trace_ctrl0 <= 16'd0;
        pin_cmd_trace_ctrl1 <= 16'd0;
        pin_cmd_trace_ctrl2 <= 16'd0;
        pin_cmd_trace_ctrl3 <= 16'd0;
        dfi_first_act_seen <= 1'b0;
        dfi_first_read_seen <= 1'b0;
        dfi_first_write_seen <= 1'b0;
        dfi_first_wrdata_seen <= 1'b0;
        dfi_first_nonzero_seen <= 1'b0;
    end else begin
        if (core_ready && !dbg_dfi_cs_n && !(dbg_dfi_ras_n && dbg_dfi_cas_n && dbg_dfi_we_n)) begin
            if (dfi_cmd_trace_count == 3'd0) begin
                dfi_cmd_trace_addr0 <= dbg_dfi_addr_pack;
                dfi_cmd_trace_ctrl0 <= dbg_dfi_ctrl_pack;
                dfi_cmd_trace_count <= 3'd1;
            end else if (dfi_cmd_trace_count == 3'd1) begin
                dfi_cmd_trace_addr1 <= dbg_dfi_addr_pack;
                dfi_cmd_trace_ctrl1 <= dbg_dfi_ctrl_pack;
                dfi_cmd_trace_count <= 3'd2;
            end else if (dfi_cmd_trace_count == 3'd2) begin
                dfi_cmd_trace_addr2 <= dbg_dfi_addr_pack;
                dfi_cmd_trace_ctrl2 <= dbg_dfi_ctrl_pack;
                dfi_cmd_trace_count <= 3'd3;
            end else if (dfi_cmd_trace_count == 3'd3) begin
                dfi_cmd_trace_addr3 <= dbg_dfi_addr_pack;
                dfi_cmd_trace_ctrl3 <= dbg_dfi_ctrl_pack;
                dfi_cmd_trace_count <= 3'd4;
            end
        end
        if (core_ready && !sdram_csn && !(sdram_rasn && sdram_casn && sdram_wen)) begin
            if (pin_cmd_trace_count == 3'd0) begin
                pin_cmd_trace_addr0 <= dbg_pin_addr_pack;
                pin_cmd_trace_ctrl0 <= {10'd0, sdram_cke, sdram_csn, sdram_rasn, sdram_casn, sdram_wen, 1'b0};
                pin_cmd_trace_count <= 3'd1;
            end else if (pin_cmd_trace_count == 3'd1) begin
                pin_cmd_trace_addr1 <= dbg_pin_addr_pack;
                pin_cmd_trace_ctrl1 <= {10'd0, sdram_cke, sdram_csn, sdram_rasn, sdram_casn, sdram_wen, 1'b0};
                pin_cmd_trace_count <= 3'd2;
            end else if (pin_cmd_trace_count == 3'd2) begin
                pin_cmd_trace_addr2 <= dbg_pin_addr_pack;
                pin_cmd_trace_ctrl2 <= {10'd0, sdram_cke, sdram_csn, sdram_rasn, sdram_casn, sdram_wen, 1'b0};
                pin_cmd_trace_count <= 3'd3;
            end else if (pin_cmd_trace_count == 3'd3) begin
                pin_cmd_trace_addr3 <= dbg_pin_addr_pack;
                pin_cmd_trace_ctrl3 <= {10'd0, sdram_cke, sdram_csn, sdram_rasn, sdram_casn, sdram_wen, 1'b0};
                pin_cmd_trace_count <= 3'd4;
            end
        end
        if (dbg_dfi_act_cmd) begin
            dfi_act_count <= dfi_act_count + 1'b1;
            if (!dfi_first_act_seen) begin
                dfi_first_act_seen <= 1'b1;
                dfi_first_act_addr <= dbg_dfi_addr_pack;
            end
        end
        if (dbg_dfi_ref_cmd) begin
            dfi_ref_count <= dfi_ref_count + 1'b1;
        end
        if (dbg_dfi_write_cmd) begin
            dfi_write_cmd_count <= dfi_write_cmd_count + 1'b1;
            dfi_last_write_addr <= dbg_dfi_addr_pack;
            dfi_last_write_ctrl <= dbg_dfi_ctrl_pack;
            if (dfi_write_sample_count == 2'd0) begin
                dfi_write_addr_sample0 <= dbg_dfi_addr_pack;
                dfi_write_data_sample0 <= dbg_dfi_wrdata;
                dfi_write_sample_count <= 2'd1;
            end else if (dfi_write_sample_count == 2'd1) begin
                dfi_write_addr_sample1 <= dbg_dfi_addr_pack;
                dfi_write_data_sample1 <= dbg_dfi_wrdata;
                dfi_write_sample_count <= 2'd2;
            end else if (dfi_write_sample_count == 2'd2) begin
                dfi_write_addr_sample2 <= dbg_dfi_addr_pack;
                dfi_write_data_sample2 <= dbg_dfi_wrdata;
                dfi_write_sample_count <= 2'd3;
            end
            if (dbg_dfi_wrdata_en) begin
                dfi_write_cmd_wdata_count <= dfi_write_cmd_wdata_count + 1'b1;
                if (dbg_dfi_mask == 2'b00) begin
                    dfi_write_mask0_count <= dfi_write_mask0_count + 1'b1;
                end else begin
                    dfi_write_masked_count <= dfi_write_masked_count + 1'b1;
                end
            end else begin
                dfi_write_cmd_no_wdata_count <= dfi_write_cmd_no_wdata_count + 1'b1;
            end
            if (!dfi_first_write_seen) begin
                dfi_first_write_seen <= 1'b1;
                dfi_first_write_cmd_data <= dbg_dfi_wrdata;
            end
        end
        if (dbg_dfi_wrdata_en) begin
            dfi_wrdata_en_count <= dfi_wrdata_en_count + 1'b1;
            dfi_last_wrdata_en_data <= dbg_dfi_wrdata;
            if (!dbg_dfi_write_cmd) begin
                dfi_wrdata_no_cmd_count <= dfi_wrdata_no_cmd_count + 1'b1;
            end
            if (!dfi_first_wrdata_seen) begin
                dfi_first_wrdata_seen <= 1'b1;
                dfi_first_wrdata_en_data <= dbg_dfi_wrdata;
            end
            if (!dfi_first_nonzero_seen && (dbg_dfi_wrdata != 16'd0)) begin
                dfi_first_nonzero_seen <= 1'b1;
                dfi_first_nonzero_wrdata <= dbg_dfi_wrdata;
                dfi_first_nonzero_addr <= dbg_dfi_write_cmd ? dbg_dfi_addr_pack : dfi_last_write_addr;
            end
        end
        if (dbg_dfi_read_cmd) begin
            dfi_read_cmd_count <= dfi_read_cmd_count + 1'b1;
            if (dfi_read_sample_count == 3'd0) begin
                dfi_read_addr_sample0 <= dbg_dfi_addr_pack;
                dfi_read_sample_count <= 3'd1;
            end else if (dfi_read_sample_count == 3'd1) begin
                dfi_read_addr_sample1 <= dbg_dfi_addr_pack;
                dfi_read_sample_count <= 3'd2;
            end else if (dfi_read_sample_count == 3'd2) begin
                dfi_read_addr_sample2 <= dbg_dfi_addr_pack;
                dfi_read_sample_count <= 3'd3;
            end
            if (!dfi_first_read_seen) begin
                dfi_first_read_seen <= 1'b1;
                dfi_first_read_addr <= dbg_dfi_addr_pack;
            end
        end
        if (dbg_dfi_rddata_en) begin
            dfi_rddata_en_count <= dfi_rddata_en_count + 1'b1;
        end
        if (dbg_dfi_rddata_valid) begin
            if (dfi_rddata_sample_count == 3'd0) begin
                dfi_rddata_sample0 <= dbg_dfi_rddata;
                dfi_rddata_oe_sample0 <= dbg_sdram_dq_oe;
                dfi_rddata_sample_count <= 3'd1;
            end else if (dfi_rddata_sample_count == 3'd1) begin
                dfi_rddata_sample1 <= dbg_dfi_rddata;
                dfi_rddata_oe_sample1 <= dbg_sdram_dq_oe;
                dfi_rddata_sample_count <= 3'd2;
            end else if (dfi_rddata_sample_count == 3'd2) begin
                dfi_rddata_sample2 <= dbg_dfi_rddata;
                dfi_rddata_oe_sample2 <= dbg_sdram_dq_oe;
                dfi_rddata_sample_count <= 3'd3;
            end else if (dfi_rddata_sample_count == 3'd3) begin
                dfi_rddata_sample3 <= dbg_dfi_rddata;
                dfi_rddata_oe_sample3 <= dbg_sdram_dq_oe;
                dfi_rddata_sample_count <= 3'd4;
            end
        end
        if (dbg_pin_write_cmd) begin
            if (pin_write_sample_count == 2'd0) begin
                pin_write_addr_sample0 <= dbg_pin_addr_pack;
`ifdef LITEDRAM_PIN_DQ_SAMPLE
                pin_write_data_sample0 <= sdram_d;
`endif
                pin_write_dqm_sample0 <= sdram_dqm;
                pin_write_cke_sample0 <= sdram_cke;
                pin_write_sample_count <= 2'd1;
            end else if (pin_write_sample_count == 2'd1) begin
                pin_write_addr_sample1 <= dbg_pin_addr_pack;
`ifdef LITEDRAM_PIN_DQ_SAMPLE
                pin_write_data_sample1 <= sdram_d;
`endif
                pin_write_dqm_sample1 <= sdram_dqm;
                pin_write_sample_count <= 2'd2;
            end else if (pin_write_sample_count == 2'd2) begin
                pin_write_addr_sample2 <= dbg_pin_addr_pack;
`ifdef LITEDRAM_PIN_DQ_SAMPLE
                pin_write_data_sample2 <= sdram_d;
`endif
                pin_write_dqm_sample2 <= sdram_dqm;
                pin_write_sample_count <= 2'd3;
            end
        end
        if (dbg_pin_read_cmd) begin
            if (pin_read_cmd_sample_count == 3'd0) begin
                pin_read_addr_sample0 <= dbg_pin_addr_pack;
                pin_read_cmd_sample_count <= 3'd1;
            end else if (pin_read_cmd_sample_count == 3'd1) begin
                pin_read_addr_sample1 <= dbg_pin_addr_pack;
                pin_read_cmd_sample_count <= 3'd2;
            end else if (pin_read_cmd_sample_count == 3'd2) begin
                pin_read_addr_sample2 <= dbg_pin_addr_pack;
                pin_read_cmd_sample_count <= 3'd3;
            end
            if (!pin_first_read_seen) begin
                pin_first_read_seen <= 1'b1;
                pin_read_sample_active <= 1'b1;
                pin_read_sample_index <= 3'd0;
            end
        end else if (pin_read_sample_active) begin
            case (pin_read_sample_index)
`ifdef LITEDRAM_PIN_DQ_SAMPLE
                3'd4: pin_read_data_sample0 <= sdram_d;
                3'd5: pin_read_data_sample1 <= sdram_d;
                3'd6: pin_read_data_sample2 <= sdram_d;
                3'd7: pin_read_data_sample3 <= sdram_d;
`endif
                default: begin
                end
            endcase
            if (pin_read_sample_index == 3'd7) begin
                pin_read_sample_active <= 1'b0;
            end else begin
                pin_read_sample_index <= pin_read_sample_index + 1'b1;
            end
        end
    end
end

`ifdef LITEDRAM_DFI_SAMPLE_DEBUG
wire [31:0] uart_first_error_got = {dfi_write_addr_sample0, dfi_write_data_sample0};
wire [31:0] uart_first_error_expected = {dfi_write_addr_sample1, dfi_write_data_sample1};
wire [31:0] uart_read_sample0 = {dfi_wrdata_en_count[15:0], dfi_read_cmd_count[15:0]};
wire [31:0] uart_read_sample1 = {dfi_read_addr_sample0, dfi_rddata_sample0};
wire [31:0] uart_read_sample2 = {dfi_read_addr_sample1, dfi_rddata_sample1};
wire [31:0] uart_read_sample3 = {28'd0, dfi_rddata_oe_sample3, dfi_rddata_oe_sample2, dfi_rddata_oe_sample1, dfi_rddata_oe_sample0};
`elsif LITEDRAM_DFI_CMD_TRACE_DEBUG
wire [31:0] uart_first_error_got = {dfi_cmd_trace_ctrl0, dfi_cmd_trace_addr0};
wire [31:0] uart_first_error_expected = {dfi_cmd_trace_ctrl1, dfi_cmd_trace_addr1};
wire [31:0] uart_read_sample0 = {dfi_cmd_trace_ctrl2, dfi_cmd_trace_addr2};
wire [31:0] uart_read_sample1 = {dfi_cmd_trace_ctrl3, dfi_cmd_trace_addr3};
wire [31:0] uart_read_sample2 = {dfi_wrdata_en_count[15:0], dfi_rddata_en_count[15:0]};
wire [31:0] uart_read_sample3 = {dfi_act_count[7:0], dfi_write_cmd_count[7:0], dfi_read_cmd_count[7:0], dfi_ref_count[7:0]};
`elsif LITEDRAM_PIN_CMD_TRACE_DEBUG
wire [31:0] uart_first_error_got = {pin_cmd_trace_ctrl0, pin_cmd_trace_addr0};
wire [31:0] uart_first_error_expected = {pin_cmd_trace_ctrl1, pin_cmd_trace_addr1};
wire [31:0] uart_read_sample0 = {pin_cmd_trace_ctrl2, pin_cmd_trace_addr2};
wire [31:0] uart_read_sample1 = {pin_cmd_trace_ctrl3, pin_cmd_trace_addr3};
wire [31:0] uart_read_sample2 = {dfi_wrdata_en_count[15:0], dfi_rddata_en_count[15:0]};
wire [31:0] uart_read_sample3 = {dfi_act_count[7:0], dfi_write_cmd_count[7:0], dfi_read_cmd_count[7:0], dfi_ref_count[7:0]};
`elsif LITEDRAM_WRITE_SAMPLE_DEBUG
wire [31:0] uart_first_error_got = {pin_write_addr_sample0, pin_write_data_sample0};
wire [31:0] uart_first_error_expected = {pin_write_addr_sample1, pin_write_data_sample1};
wire [31:0] uart_read_sample0 = {dfi_wrdata_en_count[15:0], dfi_read_cmd_count[15:0]};
wire [31:0] uart_read_sample1 = {pin_read_addr_sample0, dfi_rddata_sample0};
wire [31:0] uart_read_sample2 = {pin_read_addr_sample1, dfi_rddata_sample1};
wire [31:0] uart_read_sample3 = {28'd0, dfi_rddata_oe_sample3, dfi_rddata_oe_sample2, dfi_rddata_oe_sample1, dfi_rddata_oe_sample0};
`else
wire [31:0] uart_first_error_got = {dfi_first_act_addr, dfi_last_write_addr};
wire [31:0] uart_first_error_expected = {dfi_first_read_addr, dfi_first_wrdata_en_data};
wire [31:0] uart_read_sample0 = dfi_act_count;
wire [31:0] uart_read_sample1 = dfi_write_cmd_count;
wire [31:0] uart_read_sample2 = dfi_read_cmd_count;
wire [31:0] uart_read_sample3 = dfi_ref_count;
`endif
`endif
`else
wire [31:0] uart_first_error_got = bist_first_error_got;
wire [31:0] uart_first_error_expected = bist_first_error_expected;
wire [31:0] uart_read_sample0 = bist_read_sample0;
wire [31:0] uart_read_sample1 = bist_read_sample1;
wire [31:0] uart_read_sample2 = bist_read_sample2;
wire [31:0] uart_read_sample3 = bist_read_sample3;
`endif

`ifdef USE_SIMPLE_BIST
litedram_bist #(
    .ADDR_WIDTH(CPU_ADDR_WIDTH),
    .DATA_WIDTH(CPU_DATA_WIDTH),
    .TEST_WORDS(SIMPLE_TEST_WORDS),
    .ADDR_STRIDE(SIMPLE_ADDR_STRIDE),
    .WRITE_GAP_CYCLES(SIMPLE_WRITE_GAP_CYCLES)
) u_bist (
    .clk       (user_clk),
    .rst       (user_rst | ~core_ready),
    .cmd_valid (user_cmd_valid),
    .cmd_ready (user_cmd_ready),
    .cmd_we    (user_cmd_we),
    .cmd_addr  (user_cmd_addr),
    .wdata_valid(user_wdata_valid),
    .wdata_ready(user_wdata_ready),
    .wdata_data(user_wdata_data),
    .wdata_we  (user_wdata_we),
    .rdata_valid(user_rdata_valid),
    .rdata_ready(user_rdata_ready),
    .rdata_data(user_rdata_data),
    .done      (bist_done),
    .fail      (bist_fail),
    .error_count(bist_error_count),
    .heartbeat (bist_heartbeat),
    .first_error_addr(bist_first_error_addr),
    .first_error_got(bist_first_error_got),
    .first_error_expected(bist_first_error_expected)
);

assign bist_write_cmd_count = 32'd0;
assign bist_write_data_count = 32'd0;
assign bist_read_cmd_count = 32'd0;
assign bist_read_data_count = 32'd0;
assign bist_first_read_got = {CPU_DATA_WIDTH{1'b0}};
assign bist_first_read_expected = {CPU_DATA_WIDTH{1'b0}};
assign bist_first_read_addr = {CPU_ADDR_WIDTH{1'b0}};
assign bist_read_sample0 = {CPU_DATA_WIDTH{1'b0}};
assign bist_read_sample1 = {CPU_DATA_WIDTH{1'b0}};
assign bist_read_sample2 = {CPU_DATA_WIDTH{1'b0}};
assign bist_read_sample3 = {CPU_DATA_WIDTH{1'b0}};
assign bist_phase = 8'h00;
`else
litedram_test_master #(
    .ADDR_WIDTH(CPU_ADDR_WIDTH),
    .DATA_WIDTH(CPU_DATA_WIDTH),
    .SEQ_WORDS(BIST_SEQ_WORDS),
    .BURST_LEN(8),
    .BURST_WINDOWS(BIST_BURST_WINDOWS),
    .STRESS_ITERS(BIST_STRESS_ITERS),
    .SOAK_LOOPS(BIST_SOAK_LOOPS),
    .SOAK_WAIT_CYCLES(12500000)
) u_bist (
    .clk       (user_clk),
    .rst       (user_rst | ~core_ready),
    .cmd_valid (user_cmd_valid),
    .cmd_ready (user_cmd_ready),
    .cmd_we    (user_cmd_we),
    .cmd_addr  (user_cmd_addr),
    .wdata_valid(user_wdata_valid),
    .wdata_ready(user_wdata_ready),
    .wdata_data(user_wdata_data),
    .wdata_we  (user_wdata_we),
    .rdata_valid(user_rdata_valid),
    .rdata_ready(user_rdata_ready),
    .rdata_data(user_rdata_data),
    .done      (bist_done),
    .fail      (bist_fail),
    .error_count(bist_error_count),
    .heartbeat (bist_heartbeat),
    .dbg_got(bist_first_error_got),
    .dbg_expected(bist_first_error_expected),
    .dbg_err_addr(bist_first_error_addr),
    .dbg_write_cmd_count(bist_write_cmd_count),
    .dbg_write_data_count(bist_write_data_count),
    .dbg_read_cmd_count(bist_read_cmd_count),
    .dbg_read_data_count(bist_read_data_count),
    .dbg_first_read_got(bist_first_read_got),
    .dbg_first_read_expected(bist_first_read_expected),
    .dbg_first_read_addr(bist_first_read_addr),
    .dbg_read_sample0(bist_read_sample0),
    .dbg_read_sample1(bist_read_sample1),
    .dbg_read_sample2(bist_read_sample2),
    .dbg_read_sample3(bist_read_sample3),
    .dbg_phase(bist_phase)
);
`endif

uart_diag_bist #(
    .ADDR_WIDTH(CPU_ADDR_WIDTH),
    .DATA_WIDTH(32),
    .CLKS_PER_BIT(217),              // 25MHz / 115200 ~= 217
    .REPORT_PERIOD_CYCLES(12500000)  // 0.5s @ 25MHz
) u_uart_diag (
    .clk         (user_clk),
    .rst         (user_rst),
    .init_done   (core_ready),
    .init_error  (init_error),
    .bist_done   (bist_done),
    .bist_fail   (bist_fail),
    .error_count (bist_error_count),
    .write_cmd_count(bist_write_cmd_count),
    .read_cmd_count(bist_read_cmd_count),
    .bridge_cmd_count(bridge_dn_cmd_count),
    .bridge_wdata_count(bridge_dn_wdata_count),
    .bridge_rdata_count(bridge_dn_rdata_count),
    .bridge_cmd_valid_count(bridge_dn_cmd_valid_count),
    .bridge_wdata_valid_count(bridge_dn_wdata_valid_count),
    .bridge_wdata_ready_count(bridge_dn_wdata_ready_count),
    .bridge_state(bridge_state),
    .core_init_done(bridge_core_init_done),
    .core_cmd_ready(bridge_core_cmd_ready),
    .core_wdata_ready(bridge_core_wdata_ready),
    .first_error_addr(bist_first_error_addr),
    .first_error_got(uart_first_error_got),
    .first_error_expected(uart_first_error_expected),
    .read_sample0(uart_read_sample0),
    .read_sample1(uart_read_sample1),
    .read_sample2(uart_read_sample2),
    .read_sample3(uart_read_sample3),
    .phase       (bist_phase),
    .heartbeat   (bist_heartbeat),
    .tx          (ftdi_rxd)
);

assign led = {
    init_error,                // led[7]
    init_done,                 // led[6]
    bist_heartbeat,            // led[5]
    bist_fail,                 // led[4]
    bist_done & ~bist_fail,    // led[3]
    bist_done,                 // led[2]
    core_ready,                // led[1]
    ~sys_rst                   // led[0]
};

wire _unused_ok = &{
    1'b0,
    bist_write_cmd_count,
    bist_write_data_count,
    bist_read_cmd_count,
    bist_read_data_count,
    bist_first_read_got,
    bist_first_read_expected,
    bist_first_read_addr
};

endmodule

`default_nettype wire
