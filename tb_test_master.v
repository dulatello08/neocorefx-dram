`timescale 1ns/1ps
module tb;
    reg clk = 0;
    reg rst = 1;
    always #5 clk = ~clk;

    wire cmd_valid, cmd_we, wdata_valid;
    wire [23:0] cmd_addr;
    wire [15:0] wdata_data;
    wire done, fail;
    wire [31:0] wc, wd, rc, rd;

    litedram_test_master #(
        .ADDR_WIDTH(24), .DATA_WIDTH(16), .TEST_WORDS(256), .SKIP_WRITES(0)
    ) dut (
        .clk(clk), .rst(rst),
        .cmd_valid(cmd_valid), .cmd_ready(1'b0), .cmd_we(cmd_we), .cmd_addr(cmd_addr),
        .wdata_valid(wdata_valid), .wdata_ready(1'b1), .wdata_data(wdata_data),
        .done(done), .fail(fail),
        .dbg_write_cmd_count(wc), .dbg_write_data_count(wd),
        .dbg_read_cmd_count(rc), .dbg_read_data_count(rd),
        .rdata_valid(1'b0), .rdata_data(16'h0)
    );

    initial begin
        #20 rst = 0;
        #20000;
        $display("wc=%d wd=%d rc=%d rd=%d done=%b", wc, wd, rc, rd, done);
        $finish;
    end
endmodule
