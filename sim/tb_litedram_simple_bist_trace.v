`timescale 1ns/1ps
`default_nettype none

module tb_litedram_simple_bist_trace;
    localparam integer USER_ADDR_WIDTH = 23;
    localparam integer USER_DATA_WIDTH = 16;

    reg clk = 1'b0;
    reg rst = 1'b1;

    wire init_done;
    wire init_error;
    wire user_clk;
    wire user_rst;

    wire [USER_ADDR_WIDTH-1:0] user_cmd_addr;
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

    wire [31:0] dbg_bridge_dn_cmd_count;
    wire [31:0] dbg_bridge_dn_wdata_count;
    wire [31:0] dbg_bridge_dn_rdata_count;
    wire [31:0] dbg_bridge_dn_cmd_valid_count;
    wire [31:0] dbg_bridge_dn_wdata_valid_count;
    wire [31:0] dbg_bridge_dn_wdata_ready_count;
    wire [3:0]  dbg_bridge_state;
    wire        dbg_core_init_done;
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

    wire done;
    wire fail;
    wire heartbeat;
    wire [31:0] error_count;
    wire [USER_ADDR_WIDTH-1:0] first_error_addr;
    wire [USER_DATA_WIDTH-1:0] first_error_got;
    wire [USER_DATA_WIDTH-1:0] first_error_expected;

    integer cycle = 0;
    integer command_count = 0;

    always #20 clk = ~clk;

    litedram_native_wrapper_clean #(
        .USER_ADDR_WIDTH(USER_ADDR_WIDTH),
        .USER_DATA_WIDTH(USER_DATA_WIDTH),
        .CAS_LATENCY(3),
        .SDRAM_CLK_INVERT(1)
    ) dut (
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
        .dbg_core_init_done(dbg_core_init_done),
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

    litedram_bist #(
        .ADDR_WIDTH(USER_ADDR_WIDTH),
        .DATA_WIDTH(USER_DATA_WIDTH),
        .TEST_WORDS(2),
        .ADDR_STRIDE(1),
        .WRITE_GAP_CYCLES(0)
    ) bist (
        .clk(user_clk),
        .rst(user_rst),
        .cmd_valid(user_cmd_valid),
        .cmd_ready(user_cmd_ready),
        .cmd_we(user_cmd_we),
        .cmd_addr(user_cmd_addr),
        .wdata_valid(user_wdata_valid),
        .wdata_ready(user_wdata_ready),
        .wdata_data(user_wdata_data),
        .wdata_we(user_wdata_we),
        .rdata_valid(user_rdata_valid),
        .rdata_ready(user_rdata_ready),
        .rdata_data(user_rdata_data),
        .done(done),
        .fail(fail),
        .error_count(error_count),
        .heartbeat(heartbeat),
        .first_error_addr(first_error_addr),
        .first_error_got(first_error_got),
        .first_error_expected(first_error_expected)
    );

    initial begin
        repeat (8) @(posedge clk);
        rst <= 1'b0;
        wait (init_done && !user_rst);
`ifdef POST_INIT_WAIT_CYCLES
        repeat (`POST_INIT_WAIT_CYCLES) @(posedge clk);
`endif
        wait (done || command_count >= 12 || cycle > 6000000);
        $display("done=%0b fail=%0b errors=%0d bridge_cmds=%0d bridge_wdata=%0d bridge_rdata=%0d",
            done, fail, error_count, dbg_bridge_dn_cmd_count, dbg_bridge_dn_wdata_count, dbg_bridge_dn_rdata_count);
        $finish;
    end

    always @(posedge clk) begin
        cycle <= cycle + 1;
        #1;
        if (!sdram_csn && !(sdram_rasn && sdram_casn && sdram_wen)) begin
            command_count <= command_count + 1;
            $display("PIN CMD cycle=%0d ras=%0b cas=%0b we=%0b a=%h ba=%h dqm=%b dq=%h",
                cycle, sdram_rasn, sdram_casn, sdram_wen, sdram_a, sdram_ba, sdram_dqm, sdram_d);
        end
        if (user_cmd_valid && user_cmd_ready) begin
            $display("USER CMD cycle=%0d we=%0b addr=%h", cycle, user_cmd_we, user_cmd_addr);
        end
        if (user_wdata_valid && user_wdata_ready) begin
            $display("USER WDATA cycle=%0d data=%h we=%b", cycle, user_wdata_data, user_wdata_we);
        end
    end
endmodule

`default_nettype wire
