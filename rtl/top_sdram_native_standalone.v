`default_nettype none

module top_sdram_native_standalone (
    input  wire        clk_25mhz,
    output wire [7:0]  led,
    output wire        ftdi_rxd,

    output wire        sdram_clk,
    output wire        sdram_cke,
    output wire        sdram_csn,
    output wire        sdram_wen,
    output wire        sdram_rasn,
    output wire        sdram_casn,
    output wire [12:0] sdram_a,
    output wire [1:0]  sdram_ba,
    output wire [1:0]  sdram_dqm,
    inout  wire [15:0] sdram_d
);

localparam integer ADDR_WIDTH = 24;
localparam integer USER_DATA_WIDTH = 16;
localparam integer TEST_WORDS = 256;
localparam integer TEST_START_DELAY = 1024;

wire clk_sys;
wire pll_locked;

pll_25_to_sys u_pll (
    .clkin   (clk_25mhz),
    .clkout0 (clk_sys),
    .locked  (pll_locked)
);

reg [7:0] por_count = 8'hff;
wire sys_rst = (por_count != 8'd0);

always @(posedge clk_sys) begin
    if (!pll_locked) begin
        por_count <= 8'hff;
    end else if (por_count != 8'd0) begin
        por_count <= por_count - 1'b1;
    end
end

wire init_done;
wire init_error;
wire user_clk;
wire user_rst;

wire [ADDR_WIDTH-1:0] user_cmd_addr;
wire user_cmd_ready;
wire user_cmd_valid;
wire user_cmd_we;
wire [USER_DATA_WIDTH-1:0] user_rdata_data;
wire user_rdata_ready;
wire user_rdata_valid;
wire [USER_DATA_WIDTH-1:0] user_wdata_data;
wire user_wdata_ready;
wire user_wdata_valid;
wire [USER_DATA_WIDTH/8-1:0] user_wdata_we;

sdram_native_controller #(
    .ADDR_WIDTH (ADDR_WIDTH),
    .DATA_WIDTH (USER_DATA_WIDTH)
) u_sdram (
    .clk              (clk_sys),
    .rst              (sys_rst),
    .init_done        (init_done),
    .init_error       (init_error),
    .user_clk         (user_clk),
    .user_rst         (user_rst),
    .user_cmd_addr    (user_cmd_addr),
    .user_cmd_ready   (user_cmd_ready),
    .user_cmd_valid   (user_cmd_valid),
    .user_cmd_we      (user_cmd_we),
    .user_rdata_data  (user_rdata_data),
    .user_rdata_ready (user_rdata_ready),
    .user_rdata_valid (user_rdata_valid),
    .user_wdata_data  (user_wdata_data),
    .user_wdata_ready (user_wdata_ready),
    .user_wdata_valid (user_wdata_valid),
    .user_wdata_we    (user_wdata_we),
    .sdram_clk        (sdram_clk),
    .sdram_cke        (sdram_cke),
    .sdram_csn        (sdram_csn),
    .sdram_wen        (sdram_wen),
    .sdram_rasn       (sdram_rasn),
    .sdram_casn       (sdram_casn),
    .sdram_a          (sdram_a),
    .sdram_ba         (sdram_ba),
    .sdram_dqm        (sdram_dqm),
    .sdram_d          (sdram_d)
);

wire test_done;
wire test_fail;
wire test_fail_report;
wire [31:0] test_error_count;
wire test_heartbeat;
wire [USER_DATA_WIDTH-1:0] dbg_got;
wire [USER_DATA_WIDTH-1:0] dbg_expected;
wire [ADDR_WIDTH-1:0] dbg_err_addr;
wire [31:0] dbg_write_cmd_count;
wire [31:0] dbg_write_data_count;
wire [31:0] dbg_read_cmd_count;
wire [31:0] dbg_read_data_count;
wire [USER_DATA_WIDTH-1:0] dbg_first_read_got;
wire [USER_DATA_WIDTH-1:0] dbg_first_read_expected;
wire [ADDR_WIDTH-1:0] dbg_first_read_addr;
wire [USER_DATA_WIDTH-1:0] dbg_read_sample0;
wire [USER_DATA_WIDTH-1:0] dbg_read_sample1;
wire [USER_DATA_WIDTH-1:0] dbg_read_sample2;
wire [USER_DATA_WIDTH-1:0] dbg_read_sample3;

reg [15:0] test_start_count = 16'd0;
reg test_start = 1'b0;

always @(posedge user_clk) begin
    if (user_rst) begin
        test_start_count <= 16'd0;
        test_start       <= 1'b0;
    end else if (!test_start) begin
        test_start_count <= test_start_count + 1'b1;
        if (test_start_count == TEST_START_DELAY[15:0]) begin
            test_start <= 1'b1;
        end
    end
end

litedram_test_master #(
    .ADDR_WIDTH (ADDR_WIDTH),
    .DATA_WIDTH (USER_DATA_WIDTH),
    .TEST_WORDS (TEST_WORDS)
) u_test_master (
    .clk         (user_clk),
    .rst         (user_rst | ~test_start),
    .cmd_valid   (user_cmd_valid),
    .cmd_ready   (user_cmd_ready),
    .cmd_we      (user_cmd_we),
    .cmd_addr    (user_cmd_addr),
    .wdata_valid (user_wdata_valid),
    .wdata_ready (user_wdata_ready),
    .wdata_data  (user_wdata_data),
    .wdata_we    (user_wdata_we),
    .rdata_valid (user_rdata_valid),
    .rdata_ready (user_rdata_ready),
    .rdata_data  (user_rdata_data),
    .done        (test_done),
    .fail        (test_fail),
    .error_count (test_error_count),
    .heartbeat   (test_heartbeat),
    .dbg_got     (dbg_got),
    .dbg_expected(dbg_expected),
    .dbg_err_addr(dbg_err_addr),
    .dbg_write_cmd_count(dbg_write_cmd_count),
    .dbg_write_data_count(dbg_write_data_count),
    .dbg_read_cmd_count(dbg_read_cmd_count),
    .dbg_read_data_count(dbg_read_data_count),
    .dbg_first_read_got(dbg_first_read_got),
    .dbg_first_read_expected(dbg_first_read_expected),
    .dbg_first_read_addr(dbg_first_read_addr),
    .dbg_read_sample0(dbg_read_sample0),
    .dbg_read_sample1(dbg_read_sample1),
    .dbg_read_sample2(dbg_read_sample2),
    .dbg_read_sample3(dbg_read_sample3)
);

assign test_fail_report = (test_error_count != 32'd0);

uart_diag_tx #(
    .CLKS_PER_BIT(521),
    .REPORT_PERIOD_CYCLES(30000000)
) u_uart_diag (
    .clk          (user_clk),
    .rst          (user_rst),
    .pll_locked   (pll_locked),
    .sys_rst      (sys_rst),
    .phy_init_done(init_done),
    .init_error   (init_error),
    .test_done    (test_done),
    .test_fail    (test_fail_report),
    .error_count  (test_error_count),
    .dbg_got      (dbg_got),
    .dbg_expected (dbg_expected),
    .dbg_err_addr (dbg_err_addr),
    .dbg_write_cmd_count(dbg_write_cmd_count),
    .dbg_write_data_count(dbg_write_data_count),
    .dbg_read_cmd_count(dbg_read_cmd_count),
    .dbg_read_data_count(dbg_read_data_count),
    .dbg_first_read_got(dbg_first_read_got),
    .dbg_first_read_expected(dbg_first_read_expected),
    .dbg_first_read_addr(dbg_first_read_addr),
    .dbg_read_sample0(dbg_read_sample0),
    .dbg_read_sample1(dbg_read_sample1),
    .dbg_read_sample2(dbg_read_sample2),
    .dbg_read_sample3(dbg_read_sample3),
    .tx           (ftdi_rxd)
);

assign led = {
    init_error,
    init_done & test_start,
    test_heartbeat,
    test_fail_report,
    test_done & ~test_fail_report,
    test_done,
    ~sys_rst,
    pll_locked
};

endmodule

`default_nettype wire
