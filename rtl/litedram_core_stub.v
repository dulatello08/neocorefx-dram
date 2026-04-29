`default_nettype none

module litedram_core (
    input  wire         clk,
    input  wire         rst,
    output reg          init_done = 1'b0,
    output wire         init_error,

    output wire [12:0]  sdram_a,
    output wire [1:0]   sdram_ba,
    output wire         sdram_cas_n,
    output wire         sdram_cke,
    output wire         sdram_cs_n,
    output wire [1:0]   sdram_dm,
    inout  wire [15:0]  sdram_dq,
    output wire         sdram_ras_n,
    output wire         sdram_we_n,

    output wire [15:0]  dbg_dfi_cmd_addr,
    output wire [3:0]   dbg_dfi_cmd_ctrl,
    output wire [15:0]  dbg_dfi_rddata,
    output wire         dbg_dfi_rddata_valid,
    output wire         dbg_dfi_rddata_en,

    output wire         user_clk,
    output wire         user_rst,
    input  wire [23:0]  user_port_0_cmd_addr,
    output wire         user_port_0_cmd_ready,
    input  wire         user_port_0_cmd_valid,
    input  wire         user_port_0_cmd_we,
    output wire [15:0]  user_port_0_rdata_data,
    input  wire         user_port_0_rdata_ready,
    output wire         user_port_0_rdata_valid,
    input  wire [15:0]  user_port_0_wdata_data,
    output wire         user_port_0_wdata_ready,
    input  wire         user_port_0_wdata_valid,
    input  wire [1:0]   user_port_0_wdata_we,

    input  wire [29:0]  wb_ctrl_adr,
    input  wire [1:0]   wb_ctrl_bte,
    input  wire [2:0]   wb_ctrl_cti,
    input  wire         wb_ctrl_cyc,
    input  wire [31:0]  wb_ctrl_dat_w,
    input  wire [3:0]   wb_ctrl_sel,
    input  wire         wb_ctrl_stb,
    input  wire         wb_ctrl_we,
    output reg          wb_ctrl_ack = 1'b0,
    output wire [31:0]  wb_ctrl_dat_r,
    output wire         wb_ctrl_err
);

reg [7:0] init_counter = 8'd0;

always @(posedge clk) begin
    if (rst) begin
        init_counter <= 8'd0;
        init_done    <= 1'b0;
        wb_ctrl_ack  <= 1'b0;
    end else begin
        if (!init_done) begin
            init_counter <= init_counter + 8'd1;
            if (&init_counter) begin
                init_done <= 1'b1;
            end
        end

        wb_ctrl_ack <= wb_ctrl_cyc & wb_ctrl_stb & ~wb_ctrl_ack;
    end
end

assign init_error = 1'b0;

assign sdram_a     = 13'd0;
assign sdram_ba    = 2'd0;
assign sdram_cas_n = 1'b1;
assign sdram_cke   = 1'b1;
assign sdram_cs_n  = 1'b0;
assign sdram_dm    = 2'b00;
assign sdram_ras_n = 1'b1;
assign sdram_we_n  = 1'b1;
assign sdram_dq    = 16'hzzzz;

assign dbg_dfi_cmd_addr    = 16'd0;
assign dbg_dfi_cmd_ctrl    = 4'd0;
assign dbg_dfi_rddata      = 16'd0;
assign dbg_dfi_rddata_valid= 1'b0;
assign dbg_dfi_rddata_en   = 1'b0;

assign user_clk = clk;
assign user_rst = rst;

assign user_port_0_cmd_ready   = 1'b1;
assign user_port_0_rdata_data  = 16'd0;
assign user_port_0_rdata_valid = 1'b0;
assign user_port_0_wdata_ready = 1'b1;

assign wb_ctrl_dat_r = 32'd0;
assign wb_ctrl_err   = 1'b0;

wire _unused_ok = &{
    1'b0,
    user_port_0_cmd_addr,
    user_port_0_cmd_valid,
    user_port_0_cmd_we,
    user_port_0_rdata_ready,
    user_port_0_wdata_data,
    user_port_0_wdata_valid,
    user_port_0_wdata_we,
    wb_ctrl_adr,
    wb_ctrl_bte,
    wb_ctrl_cti,
    wb_ctrl_dat_w,
    wb_ctrl_sel,
    wb_ctrl_we
};

endmodule

`default_nettype wire
