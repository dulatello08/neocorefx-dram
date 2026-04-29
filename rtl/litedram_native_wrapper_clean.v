`default_nettype none

module litedram_native_wrapper_clean #(
    parameter integer ADDR_WIDTH = 24,
    parameter integer USER_DATA_WIDTH = 16,
    parameter integer SDRAM_CLK_INVERT = 1
) (
    input  wire                              clk,
    input  wire                              rst,

    output wire                              init_done,
    output wire                              init_error,
    output wire [15:0]                       init_debug_read,
    output wire [15:0]                       init_debug_flags,
    output wire                              phy_init_done,
    output wire                              user_clk,
    output wire                              user_rst,

    input  wire [ADDR_WIDTH-1:0]             user_cmd_addr,
    output wire                              user_cmd_ready,
    input  wire                              user_cmd_valid,
    input  wire                              user_cmd_we,

    output wire [USER_DATA_WIDTH-1:0]        user_rdata_data,
    input  wire                              user_rdata_ready,
    output wire                              user_rdata_valid,

    input  wire [USER_DATA_WIDTH-1:0]        user_wdata_data,
    output wire                              user_wdata_ready,
    input  wire                              user_wdata_valid,
    input  wire [USER_DATA_WIDTH/8-1:0]      user_wdata_we,

    output wire                              sdram_clk,
    output wire                              sdram_cke,
    output wire                              sdram_csn,
    output wire                              sdram_wen,
    output wire                              sdram_rasn,
    output wire                              sdram_casn,
    output wire [12:0]                       sdram_a,
    output wire [1:0]                        sdram_ba,
    output wire [1:0]                        sdram_dqm,
    inout  wire [15:0]                       sdram_d,

    output wire [15:0]                       debug_dfi_cmd_addr,
    output wire [3:0]                        debug_dfi_cmd_ctrl,
    output wire [15:0]                       debug_dfi_rddata,
    output wire                              debug_dfi_rddata_valid,
    output wire                              debug_dfi_rddata_en
);

wire core_user_rst;
wire core_init_error;

wire wb_ctrl_ack;
wire [31:0] wb_ctrl_dat_r;
wire wb_ctrl_err;

litedram_core u_litedram (
    .clk                   (clk),
    .rst                   (rst),
    .init_done             (init_done),
    .init_error            (core_init_error),

    .sdram_a               (sdram_a),
    .sdram_ba              (sdram_ba),
    .sdram_cas_n           (sdram_casn),
    .sdram_cke             (sdram_cke),
    .sdram_cs_n            (sdram_csn),
    .sdram_dm              (sdram_dqm),
    .sdram_dq              (sdram_d),
    .sdram_ras_n           (sdram_rasn),
    .sdram_we_n            (sdram_wen),
    .dbg_dfi_cmd_addr      (debug_dfi_cmd_addr),
    .dbg_dfi_cmd_ctrl      (debug_dfi_cmd_ctrl),
    .dbg_dfi_rddata        (debug_dfi_rddata),
    .dbg_dfi_rddata_valid  (debug_dfi_rddata_valid),
    .dbg_dfi_rddata_en     (debug_dfi_rddata_en),

    .user_clk              (user_clk),
    .user_rst              (core_user_rst),
    .user_port_0_cmd_addr  (user_cmd_addr),
    .user_port_0_cmd_ready (user_cmd_ready),
    .user_port_0_cmd_valid (user_cmd_valid),
    .user_port_0_cmd_we    (user_cmd_we),
    .user_port_0_rdata_data(user_rdata_data),
    .user_port_0_rdata_ready(user_rdata_ready),
    .user_port_0_rdata_valid(user_rdata_valid),
    .user_port_0_wdata_data(user_wdata_data),
    .user_port_0_wdata_ready(user_wdata_ready),
    .user_port_0_wdata_valid(user_wdata_valid),
    .user_port_0_wdata_we  (user_wdata_we),

    .wb_ctrl_adr           (30'd0),
    .wb_ctrl_bte           (2'd0),
    .wb_ctrl_cti           (3'd0),
    .wb_ctrl_cyc           (1'b0),
    .wb_ctrl_dat_w         (32'd0),
    .wb_ctrl_sel           (4'd0),
    .wb_ctrl_stb           (1'b0),
    .wb_ctrl_we            (1'b0),
    .wb_ctrl_ack           (wb_ctrl_ack),
    .wb_ctrl_dat_r         (wb_ctrl_dat_r),
    .wb_ctrl_err           (wb_ctrl_err)
);

assign user_rst = core_user_rst;

assign init_error = core_init_error;
assign init_debug_read = 16'd0;
assign init_debug_flags = {15'd0, core_init_error};
assign phy_init_done = init_done;

// Forward generated clock with optional half-cycle inversion.
ODDRX1F u_sdram_clk_ddr (
    .D0   (SDRAM_CLK_INVERT ? 1'b0 : 1'b1),
    .D1   (SDRAM_CLK_INVERT ? 1'b1 : 1'b0),
    .SCLK (clk),
    .RST  (1'b0),
    .Q    (sdram_clk)
);

wire _unused_ok = &{1'b0, wb_ctrl_ack, wb_ctrl_dat_r, wb_ctrl_err};

endmodule

`default_nettype wire
