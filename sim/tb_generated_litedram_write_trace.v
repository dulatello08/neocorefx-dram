`timescale 1ns/1ps
`default_nettype none

module tb_generated_litedram_write_trace;
`ifdef CPU_NATIVE_16
    localparam integer USER_ADDR_WIDTH = 23;
    localparam integer USER_DATA_WIDTH = 16;
    localparam [USER_DATA_WIDTH-1:0] FIRST_WRITE_DATA = 16'h00B4;
    localparam [USER_DATA_WIDTH/8-1:0] FIRST_WRITE_WE = 2'h3;
`else
    localparam integer USER_ADDR_WIDTH = 23;
    localparam integer USER_DATA_WIDTH = 32;
    localparam [USER_DATA_WIDTH-1:0] FIRST_WRITE_DATA = 32'hB400_00B4;
    localparam [USER_DATA_WIDTH/8-1:0] FIRST_WRITE_WE = 4'hF;
`endif

    reg clk = 1'b0;
    reg rst = 1'b1;

    wire init_done;
    wire init_error;
    wire user_clk;
    wire user_rst;

    reg  [USER_ADDR_WIDTH-1:0] user_cmd_addr = {USER_ADDR_WIDTH{1'b0}};
    wire        user_cmd_ready;
    reg         user_cmd_valid = 1'b0;
    reg         user_cmd_we = 1'b0;

    wire [USER_DATA_WIDTH-1:0] user_rdata_data;
    reg         user_rdata_ready = 1'b1;
    wire        user_rdata_valid;

    reg  [USER_DATA_WIDTH-1:0] user_wdata_data = {USER_DATA_WIDTH{1'b0}};
    wire        user_wdata_ready;
    reg         user_wdata_valid = 1'b0;
    reg  [USER_DATA_WIDTH/8-1:0] user_wdata_we = {USER_DATA_WIDTH/8{1'b0}};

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

    integer cycle = 0;
    integer issued_cmd = 0;
    integer issued_wdata = 0;
    integer trace_count = 0;
`ifdef POST_INIT_WAIT_CYCLES
    integer post_init_wait = `POST_INIT_WAIT_CYCLES;
`else
    integer post_init_wait = 1;
`endif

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

    initial begin
        repeat (8) @(posedge clk);
        rst <= 1'b0;

        wait (init_done && !user_rst);
        $display("init_done at cycle %0d init_error=%0b", cycle, init_error);

        repeat (post_init_wait) @(posedge clk);
        user_cmd_addr   <= {USER_ADDR_WIDTH{1'b0}};
        user_cmd_we     <= 1'b1;
        user_cmd_valid  <= 1'b1;
        user_wdata_data <= FIRST_WRITE_DATA;
        user_wdata_we   <= FIRST_WRITE_WE;
        user_wdata_valid <= 1'b1;

        while (trace_count < 6 && cycle < 26000) begin
            @(posedge clk);
            if (user_cmd_valid && user_cmd_ready) begin
                user_cmd_valid <= 1'b0;
                issued_cmd <= issued_cmd + 1;
                $display("user cmd accepted cycle=%0d", cycle);
            end
            if (user_wdata_valid && user_wdata_ready) begin
                user_wdata_valid <= 1'b0;
                issued_wdata <= issued_wdata + 1;
                $display("user wdata accepted cycle=%0d", cycle);
            end
        end

        $display("issued_cmd=%0d issued_wdata=%0d", issued_cmd, issued_wdata);
        $finish;
    end

    always @(posedge clk) begin
        cycle <= cycle + 1;
        #1;
        if (!sdram_csn && !sdram_rasn && sdram_casn && !sdram_wen) begin
            $display("PIN PRE   cycle=%0d a=%h ba=%h", cycle, sdram_a, sdram_ba);
        end
        if (!sdram_csn && !sdram_rasn && sdram_casn && sdram_wen) begin
            $display("PIN ACT   cycle=%0d a=%h ba=%h", cycle, sdram_a, sdram_ba);
        end
        if (!sdram_csn && sdram_rasn && !sdram_casn && sdram_wen) begin
            $display("PIN READ  cycle=%0d a=%h ba=%h", cycle, sdram_a, sdram_ba);
        end
        if (!sdram_csn && sdram_rasn && !sdram_casn && !sdram_wen) begin
            $display("PIN WRITE cycle=%0d a=%h ba=%h dqm=%b dq=%h dfi_we_n=%b dfi_wr_en=%b dfi_wmask=%b dfi_wdata=%h",
                cycle, sdram_a, sdram_ba, sdram_dqm, sdram_d,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_we_n,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_wrdata_en,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_wrdata_mask,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_wrdata);
            trace_count <= trace_count + 1;
        end
        if (dut.u_litedram.litedramcore_litedramcore_dfi_p0_wrdata_en) begin
            $display("DFI WREN cycle=%0d cas_n=%b ras_n=%b we_n=%b addr=%h ba=%h mask=%b data=%h",
                cycle,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_cas_n,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_ras_n,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_we_n,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_address,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_bank,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_wrdata_mask,
                dut.u_litedram.litedramcore_litedramcore_dfi_p0_wrdata);
        end
    end
endmodule

`default_nettype wire
