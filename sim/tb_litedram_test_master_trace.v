`timescale 1ns/1ps
`default_nettype none

module tb_litedram_test_master_trace;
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
    wire [USER_DATA_WIDTH-1:0] dbg_got;
    wire [USER_DATA_WIDTH-1:0] dbg_expected;
    wire [USER_ADDR_WIDTH-1:0] dbg_err_addr;
    wire [31:0] dbg_write_cmd_count;
    wire [31:0] dbg_write_data_count;
    wire [31:0] dbg_read_cmd_count;
    wire [31:0] dbg_read_data_count;
    wire [USER_DATA_WIDTH-1:0] dbg_first_read_got;
    wire [USER_DATA_WIDTH-1:0] dbg_first_read_expected;
    wire [USER_ADDR_WIDTH-1:0] dbg_first_read_addr;
    wire [USER_DATA_WIDTH-1:0] dbg_read_sample0;
    wire [USER_DATA_WIDTH-1:0] dbg_read_sample1;
    wire [USER_DATA_WIDTH-1:0] dbg_read_sample2;
    wire [USER_DATA_WIDTH-1:0] dbg_read_sample3;
    wire [7:0] dbg_phase;

    integer cycle = 0;
    integer pin_writes = 0;
    integer dfi_writes = 0;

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

    litedram_test_master #(
        .ADDR_WIDTH(USER_ADDR_WIDTH),
        .DATA_WIDTH(USER_DATA_WIDTH),
        .SEQ_WORDS(8),
        .BURST_LEN(2),
        .BURST_WINDOWS(1),
        .STRESS_ITERS(1),
        .SOAK_LOOPS(1),
        .SOAK_WAIT_CYCLES(32)
    ) master (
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
        .dbg_got(dbg_got),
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
        .dbg_read_sample3(dbg_read_sample3),
        .dbg_phase(dbg_phase)
    );

    initial begin
        repeat (8) @(posedge clk);
        rst <= 1'b0;
        wait (init_done && !user_rst);
        $display("init_done at cycle=%0d init_error=%0b", cycle, init_error);
        while (pin_writes < 8 && cycle < 26000) begin
            @(posedge clk);
        end
        $display("pin_writes=%0d dfi_writes=%0d", pin_writes, dfi_writes);
        $finish;
    end

    always @(posedge clk) begin
        cycle <= cycle + 1;
        #1;
        if (user_cmd_valid && user_cmd_ready && user_cmd_we) begin
            $display("USER CMD   cycle=%0d addr=%h", cycle, user_cmd_addr);
        end
        if (user_wdata_valid && user_wdata_ready) begin
            $display("USER WDATA cycle=%0d data=%h we=%b", cycle, user_wdata_data, user_wdata_we);
        end
        if (dut.u_litedram.litedramcore_litedramcore_dfi_p0_wrdata_en) begin
            dfi_writes <= dfi_writes + 1;
            $display("DFI WRITE  cycle=%0d addr=%h ba=%h mask=%b data=%h",
                cycle,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_address,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_bank,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_wrdata_mask,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_wrdata);
        end
        if (!sdram_csn && sdram_rasn && !sdram_casn && !sdram_wen) begin
            pin_writes <= pin_writes + 1;
            $display("PIN WRITE  cycle=%0d addr=%h ba=%h dqm=%b dq=%h", cycle, sdram_a, sdram_ba, sdram_dqm, sdram_d);
        end
    end
endmodule

`default_nettype wire
