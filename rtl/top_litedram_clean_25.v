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

localparam integer ADDR_WIDTH = 24;
localparam integer USER_DATA_WIDTH = 16;
localparam integer SDRAM_CLK_INVERT = 1;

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
wire [15:0] init_debug_read;
wire [15:0] init_debug_flags;
wire phy_init_done;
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

wire [15:0] debug_dfi_cmd_addr;
wire [3:0]  debug_dfi_cmd_ctrl;
wire [15:0] debug_dfi_rddata;
wire        debug_dfi_rddata_valid;
wire        debug_dfi_rddata_en;

litedram_native_wrapper_clean #(
    .ADDR_WIDTH(ADDR_WIDTH),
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

assign user_cmd_addr    = {ADDR_WIDTH{1'b0}};
assign user_cmd_valid   = 1'b0;
assign user_cmd_we      = 1'b0;
assign user_wdata_data  = {USER_DATA_WIDTH{1'b0}};
assign user_wdata_valid = 1'b0;
assign user_wdata_we    = {(USER_DATA_WIDTH/8){1'b0}};
assign user_rdata_ready = 1'b1;

reg [25:0] hb_counter = 26'd0;
always @(posedge user_clk) begin
    if (user_rst) begin
        hb_counter <= 26'd0;
    end else begin
        hb_counter <= hb_counter + 26'd1;
    end
end

assign led = {
    init_error,
    init_debug_flags[0],
    init_debug_read[0],
    user_wdata_ready,
    hb_counter[25],
    user_rst,
    init_done,
    ~sys_rst
};

// Keep UART TX at idle-high for the ULX3S FTDI pin.
assign ftdi_rxd = 1'b1;

wire _unused_ok = &{
    1'b0,
    user_cmd_ready,
    user_rdata_data,
    user_rdata_valid,
    debug_dfi_cmd_addr,
    debug_dfi_cmd_ctrl,
    debug_dfi_rddata,
    debug_dfi_rddata_valid,
    debug_dfi_rddata_en,
    phy_init_done
};

endmodule

`default_nettype wire
