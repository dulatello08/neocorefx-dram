`timescale 1ns/1ps
`default_nettype none

module tb_litedram_wrapper_write_ready;

reg clk = 1'b0;
always #20 clk = ~clk;

reg rst = 1'b1;

wire init_done;
wire init_error;
wire user_clk;
wire user_rst;

reg  [22:0] user_cmd_addr = 23'd0;
wire        user_cmd_ready;
reg         user_cmd_valid = 1'b0;
reg         user_cmd_we = 1'b0;

wire [31:0] user_rdata_data;
reg         user_rdata_ready = 1'b1;
wire        user_rdata_valid;

reg  [31:0] user_wdata_data = 32'd0;
wire        user_wdata_ready;
reg         user_wdata_valid = 1'b0;
reg  [3:0]  user_wdata_we = 4'd0;

wire [31:0] dbg_bridge_dn_cmd_count;
wire [31:0] dbg_bridge_dn_wdata_count;
wire [31:0] dbg_bridge_dn_rdata_count;
wire [31:0] dbg_bridge_dn_cmd_valid_count;
wire [31:0] dbg_bridge_dn_wdata_valid_count;
wire [31:0] dbg_bridge_dn_wdata_ready_count;
wire [3:0]  dbg_bridge_state;
wire        dbg_core_cmd_ready;
wire        dbg_core_wdata_ready;

wire        sdram_clk;
wire        sdram_cke;
wire        sdram_csn;
wire        sdram_wen;
wire        sdram_rasn;
wire        sdram_casn;
wire [12:0] sdram_a;
wire [1:0]  sdram_ba;
wire [1:0]  sdram_dqm;
wire [15:0] sdram_d;

integer cycles;
integer cmd_seen;
integer data_seen;
integer post_init_idle_cycles;

litedram_native_wrapper_clean dut (
    .clk(clk),
    .rst(rst),
    .init_done(init_done),
    .init_error(init_error),
    .user_clk(user_clk),
    .user_rst(user_rst),
    .user_cmd_addr(user_cmd_addr),
    .user_cmd_ready(user_cmd_ready),
    .user_cmd_valid(user_cmd_valid),
    .user_cmd_we(user_cmd_we),
    .user_rdata_data(user_rdata_data),
    .user_rdata_ready(user_rdata_ready),
    .user_rdata_valid(user_rdata_valid),
    .user_wdata_data(user_wdata_data),
    .user_wdata_ready(user_wdata_ready),
    .user_wdata_valid(user_wdata_valid),
    .user_wdata_we(user_wdata_we),
    .dbg_bridge_dn_cmd_count(dbg_bridge_dn_cmd_count),
    .dbg_bridge_dn_wdata_count(dbg_bridge_dn_wdata_count),
    .dbg_bridge_dn_rdata_count(dbg_bridge_dn_rdata_count),
    .dbg_bridge_dn_cmd_valid_count(dbg_bridge_dn_cmd_valid_count),
    .dbg_bridge_dn_wdata_valid_count(dbg_bridge_dn_wdata_valid_count),
    .dbg_bridge_dn_wdata_ready_count(dbg_bridge_dn_wdata_ready_count),
    .dbg_bridge_state(dbg_bridge_state),
    .dbg_core_cmd_ready(dbg_core_cmd_ready),
    .dbg_core_wdata_ready(dbg_core_wdata_ready),
    .sdram_clk(sdram_clk),
    .sdram_cke(sdram_cke),
    .sdram_csn(sdram_csn),
    .sdram_wen(sdram_wen),
    .sdram_rasn(sdram_rasn),
    .sdram_casn(sdram_casn),
    .sdram_a(sdram_a),
    .sdram_ba(sdram_ba),
    .sdram_dqm(sdram_dqm),
    .sdram_d(sdram_d)
);

initial begin
    if (!$value$plusargs("idle=%d", post_init_idle_cycles)) begin
        post_init_idle_cycles = 0;
    end

    repeat (8) @(posedge clk);
    rst = 1'b0;

    for (cycles = 0; cycles < 200000 && !(init_done && !user_rst); cycles = cycles + 1) begin
        @(posedge clk);
    end
    if (!(init_done && !user_rst) || init_error) begin
        $display("FAIL: init did not complete cleanly done=%0b user_rst=%0b error=%0b", init_done, user_rst, init_error);
        $finish;
    end

    repeat (post_init_idle_cycles) @(posedge clk);

    user_cmd_addr = 23'd0;
    user_cmd_we = 1'b1;
    user_cmd_valid = 1'b1;
    user_wdata_data = 32'h89ab_cdef;
    user_wdata_we = 4'hf;
    user_wdata_valid = 1'b1;
    cmd_seen = 0;
    data_seen = 0;

    for (cycles = 0; cycles < 2000 &&
         (dbg_bridge_dn_cmd_count < 32'd1 || dbg_bridge_dn_wdata_count < 32'd1);
         cycles = cycles + 1) begin
        @(posedge clk);
        #1;
        if (dbg_bridge_dn_cmd_count >= 32'd1) begin
            user_cmd_valid = 1'b0;
            cmd_seen = 1;
        end
        if (dbg_bridge_dn_wdata_count >= 32'd1) begin
            user_wdata_valid = 1'b0;
            data_seen = 1;
        end
    end

    $display("status cmd_seen=%0d data_seen=%0d bc=%0d bw=%0d cv=%0d wv=%0d wy=%0d bs=%0d cr=%0b wr=%0b",
             cmd_seen, data_seen, dbg_bridge_dn_cmd_count, dbg_bridge_dn_wdata_count,
             dbg_bridge_dn_cmd_valid_count, dbg_bridge_dn_wdata_valid_count,
             dbg_bridge_dn_wdata_ready_count,
             dbg_bridge_state, dbg_core_cmd_ready, dbg_core_wdata_ready);

    if (dbg_bridge_dn_cmd_count !== 32'd1 || dbg_bridge_dn_wdata_count !== 32'd1) begin
        $display("FAIL: native write did not complete");
        $finish;
    end

    $display("PASS");
    $finish;
end

endmodule

`default_nettype wire
