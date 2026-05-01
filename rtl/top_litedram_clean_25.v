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
localparam integer CPU_DATA_WIDTH = 32;
localparam integer SDRAM_CLK_INVERT = 1;
localparam integer BIST_START_DELAY_CYCLES = 24'd5000000; // ~200ms @ 25MHz
localparam integer SIMPLE_TEST_WORDS = 64;
localparam integer FULL_MEM_WORDS = (1 << CPU_ADDR_WIDTH);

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

litedram_native_wrapper_clean #(
    .USER_ADDR_WIDTH(CPU_ADDR_WIDTH),
    .USER_DATA_WIDTH(CPU_DATA_WIDTH),
    .CORE_ADDR_WIDTH(24),
    .CORE_DATA_WIDTH(16),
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
wire [31:0] uart_first_error_got = bist_first_error_got;
wire [31:0] uart_first_error_expected = bist_first_error_expected;

`ifdef USE_SIMPLE_BIST
litedram_bist #(
    .ADDR_WIDTH(CPU_ADDR_WIDTH),
    .DATA_WIDTH(CPU_DATA_WIDTH),
    .TEST_WORDS(SIMPLE_TEST_WORDS)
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
    .SEQ_WORDS(FULL_MEM_WORDS),
    .STRESS_ITERS(4096),
    .SOAK_LOOPS(2),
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
    .first_error_addr(bist_first_error_addr),
    .first_error_got(uart_first_error_got),
    .first_error_expected(uart_first_error_expected),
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
    bist_first_read_addr,
    bist_read_sample0,
    bist_read_sample1,
    bist_read_sample2,
    bist_read_sample3
};

endmodule

`default_nettype wire
