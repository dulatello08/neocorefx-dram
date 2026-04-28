`default_nettype none

`ifndef LITEDRAM_TEST_WORDS
`define LITEDRAM_TEST_WORDS 256
`endif

`ifndef LITEDRAM_TEST_SKIP_WRITES
`define LITEDRAM_TEST_SKIP_WRITES 0
`endif

`ifndef LITEDRAM_TEST_START_DELAY
`define LITEDRAM_TEST_START_DELAY 65535
`endif

`define LITEDRAM_DEBUG_PIN_READS 1

module top_litedram_standalone (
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

localparam integer ADDR_WIDTH = 24;
localparam integer USER_DATA_WIDTH = 16;
localparam integer TEST_WORDS = `LITEDRAM_TEST_WORDS;
localparam integer TEST_SKIP_WRITES = `LITEDRAM_TEST_SKIP_WRITES;
localparam integer TEST_START_DELAY = `LITEDRAM_TEST_START_DELAY;
localparam integer SDRAM_CLK_INVERT = 1;

wire clk_sys;
wire pll_locked;

pll_25_to_sys u_pll (
    .clkin   (clk_25mhz),
    .clkout0 (clk_sys),
    .locked  (pll_locked)
);

// Hold reset active until the selected PLL profile has settled.
reg [7:0] por_count = 8'd0;
always @(posedge clk_sys or negedge pll_locked) begin
    if (!pll_locked) begin
        por_count <= 8'd0;
    end else if (!por_count[7]) begin
        por_count <= por_count + 1'b1;
    end
end

wire sys_rst = ~por_count[7];

wire        init_done;
wire        init_error;
wire [15:0] init_debug_read;
wire [15:0] init_debug_flags;
wire        phy_init_done;
wire        user_clk;
wire        user_rst;

wire [23:0] user_cmd_addr;
wire        user_cmd_ready;
wire        user_cmd_valid;
wire        user_cmd_we;
wire [USER_DATA_WIDTH-1:0] user_rdata_data;
wire        user_rdata_ready;
wire        user_rdata_valid;
wire [USER_DATA_WIDTH-1:0] user_wdata_data;
wire        user_wdata_ready;
wire        user_wdata_valid;
wire [USER_DATA_WIDTH/8-1:0] user_wdata_we;
wire [15:0] debug_dfi_cmd_addr;
wire [3:0]  debug_dfi_cmd_ctrl;
wire [15:0] debug_dfi_rddata;
wire        debug_dfi_rddata_valid;
wire        debug_dfi_rddata_en;

litedram_native_wrapper #(
    .ADDR_WIDTH     (ADDR_WIDTH),
    .USER_DATA_WIDTH(USER_DATA_WIDTH),
    .SDRAM_CLK_INVERT(SDRAM_CLK_INVERT)
) u_litedram (
    .clk             (clk_sys),
    .rst             (sys_rst),
    .init_done       (init_done),
    .init_error      (init_error),
    .init_debug_read (init_debug_read),
    .init_debug_flags(init_debug_flags),
    .phy_init_done   (phy_init_done),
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
    .sdram_d         (sdram_d),
    .debug_dfi_cmd_addr(debug_dfi_cmd_addr),
    .debug_dfi_cmd_ctrl(debug_dfi_cmd_ctrl),
    .debug_dfi_rddata(debug_dfi_rddata),
    .debug_dfi_rddata_valid(debug_dfi_rddata_valid),
    .debug_dfi_rddata_en(debug_dfi_rddata_en)
);

wire        test_done;
wire        test_fail;
wire [31:0] test_error_count;
wire        test_heartbeat;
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
reg  [USER_DATA_WIDTH-1:0] dbg_pin_read_sample0 = {USER_DATA_WIDTH{1'b0}};
reg  [USER_DATA_WIDTH-1:0] dbg_pin_read_sample1 = {USER_DATA_WIDTH{1'b0}};
reg  [USER_DATA_WIDTH-1:0] dbg_pin_read_sample2 = {USER_DATA_WIDTH{1'b0}};
reg  [USER_DATA_WIDTH-1:0] dbg_pin_read_sample3 = {USER_DATA_WIDTH{1'b0}};
reg  [2:0] dbg_pin_read_count = 3'd0;
`ifdef LITEDRAM_DEBUG_DFI_RDATA
wire [15:0] dbg_dfi_sample_word = debug_dfi_rddata;
wire        dbg_sdram_read_cmd = debug_dfi_rddata_valid;
`elsif LITEDRAM_DEBUG_DFI_RDEN
wire [15:0] dbg_dfi_sample_word = {15'd0, debug_dfi_rddata_en};
wire        dbg_sdram_read_cmd = (debug_dfi_rddata_en || debug_dfi_rddata_valid);
`elsif LITEDRAM_DEBUG_DFI_CMDS
wire [15:0] dbg_dfi_sample_word = {debug_dfi_cmd_ctrl, debug_dfi_cmd_addr[11:0]};
wire        dbg_sdram_read_cmd = (debug_dfi_cmd_ctrl != 4'b0111);
`else
wire [15:0] dbg_dfi_sample_word = debug_dfi_cmd_addr;
wire        dbg_sdram_read_cmd = (debug_dfi_cmd_ctrl == 4'b0101);
`endif
wire [USER_DATA_WIDTH-1:0] uart_dbg_got = init_error ? init_debug_read : dbg_got;
wire [USER_DATA_WIDTH-1:0] uart_dbg_expected = init_error ? init_debug_flags : dbg_expected;
wire [ADDR_WIDTH-1:0] uart_dbg_err_addr = init_error ? 24'hDF1000 : dbg_err_addr;
wire [USER_DATA_WIDTH-1:0] uart_dbg_read_sample0 =
`ifdef LITEDRAM_DEBUG_PIN_READS
    dbg_pin_read_sample0;
`else
    dbg_read_sample0;
`endif
wire [USER_DATA_WIDTH-1:0] uart_dbg_read_sample1 =
`ifdef LITEDRAM_DEBUG_PIN_READS
    dbg_pin_read_sample1;
`else
    dbg_read_sample1;
`endif
wire [USER_DATA_WIDTH-1:0] uart_dbg_read_sample2 =
`ifdef LITEDRAM_DEBUG_PIN_READS
    dbg_pin_read_sample2;
`else
    dbg_read_sample2;
`endif
wire [USER_DATA_WIDTH-1:0] uart_dbg_read_sample3 =
`ifdef LITEDRAM_DEBUG_PIN_READS
    dbg_pin_read_sample3;
`else
    dbg_read_sample3;
`endif
reg  [15:0] test_start_count = 16'd0;
reg         test_start = 1'b0;
reg  [29:0] led_page_count = 30'd0;

always @(posedge user_clk) begin
    if (user_rst) begin
        test_start_count <= 16'd0;
        test_start       <= 1'b0;
    end else if (!test_start) begin
        test_start_count <= test_start_count + 1'b1;
        if (test_start_count == TEST_START_DELAY) begin
            test_start <= 1'b1;
        end
    end
end

always @(posedge user_clk) begin
    if (user_rst) begin
        led_page_count <= 30'd0;
    end else begin
        led_page_count <= led_page_count + 1'b1;
    end
end

always @(posedge user_clk) begin
    if (user_rst || !test_start) begin
        dbg_pin_read_sample0 <= {USER_DATA_WIDTH{1'b0}};
        dbg_pin_read_sample1 <= {USER_DATA_WIDTH{1'b0}};
        dbg_pin_read_sample2 <= {USER_DATA_WIDTH{1'b0}};
        dbg_pin_read_sample3 <= {USER_DATA_WIDTH{1'b0}};
        dbg_pin_read_count   <= 3'd0;
    end else if (dbg_sdram_read_cmd && (dbg_pin_read_count < 3'd4)) begin
        case (dbg_pin_read_count)
            3'd0: dbg_pin_read_sample0 <= dbg_dfi_sample_word;
            3'd1: dbg_pin_read_sample1 <= dbg_dfi_sample_word;
            3'd2: dbg_pin_read_sample2 <= dbg_dfi_sample_word;
            default: dbg_pin_read_sample3 <= dbg_dfi_sample_word;
        endcase
        dbg_pin_read_count <= dbg_pin_read_count + 1'b1;
    end
end

litedram_test_master #(
    .ADDR_WIDTH (ADDR_WIDTH),
    .DATA_WIDTH (USER_DATA_WIDTH),
    .TEST_WORDS (TEST_WORDS),
    .SKIP_WRITES(TEST_SKIP_WRITES)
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

uart_diag_tx #(
    .CLKS_PER_BIT(521),
    .REPORT_PERIOD_CYCLES(30000000)
) u_uart_diag (
    .clk          (user_clk),
    .rst          (user_rst),
    .pll_locked   (pll_locked),
    .sys_rst      (sys_rst),
    .phy_init_done(phy_init_done),
    .init_error   (init_error),
    .test_done    (test_done),
    .test_fail    (test_fail),
    .error_count  (test_error_count),
    .dbg_got      (uart_dbg_got),
    .dbg_expected (uart_dbg_expected),
    .dbg_err_addr (uart_dbg_err_addr),
    .dbg_write_cmd_count(dbg_write_cmd_count),
    .dbg_write_data_count(dbg_write_data_count),
    .dbg_read_cmd_count(dbg_read_cmd_count),
    .dbg_read_data_count(dbg_read_data_count),
    .dbg_first_read_got(dbg_first_read_got),
    .dbg_first_read_expected(dbg_first_read_expected),
    .dbg_first_read_addr(dbg_first_read_addr),
    .dbg_read_sample0(uart_dbg_read_sample0),
    .dbg_read_sample1(uart_dbg_read_sample1),
    .dbg_read_sample2(uart_dbg_read_sample2),
    .dbg_read_sample3(uart_dbg_read_sample3),
    .tx           (ftdi_rxd)
);

wire [7:0] led_status = {
    init_error,
    phy_init_done & test_start,
    test_heartbeat,
    test_fail,
    test_done & ~test_fail,
    test_done,
    ~sys_rst,
    pll_locked
};

wire [2:0] led_page = led_page_count[29:27];

reg [3:0] led_diag_nibble;
reg [7:0] led_diag;
always @(*) begin
    if (!test_fail) begin
        led_diag = led_status;
    end else begin
        case (led_page)
            3'd0: led_diag_nibble = led_status[3:0];
            3'd1: led_diag_nibble = led_status[7:4];
            3'd2: led_diag_nibble = dbg_got[3:0];
            3'd3: led_diag_nibble = dbg_got[7:4];
            3'd4: led_diag_nibble = dbg_expected[3:0];
            3'd5: led_diag_nibble = dbg_expected[7:4];
            3'd6: led_diag_nibble = dbg_err_addr[3:0];
            default: led_diag_nibble = test_error_count[3:0];
        endcase
        led_diag = {1'b1, led_page, led_diag_nibble};
    end
end

assign led = led_diag;

endmodule

`default_nettype wire
