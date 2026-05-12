`timescale 1ns/1ps
`default_nettype none

module tb_litedram_native_bridge_32to16;

reg clk = 1'b0;
always #5 clk = ~clk;

reg rst = 1'b1;

reg  [3:0] up_cmd_addr = 4'd0;
reg        up_cmd_valid = 1'b0;
wire       up_cmd_ready;
reg        up_cmd_we = 1'b0;

wire [31:0] up_rdata_data;
reg         up_rdata_ready = 1'b1;
wire        up_rdata_valid;

reg  [31:0] up_wdata_data = 32'd0;
wire        up_wdata_ready;
reg         up_wdata_valid = 1'b0;
reg  [3:0]  up_wdata_we = 4'd0;

wire [31:0] dbg_dn_cmd_count;
wire [31:0] dbg_dn_wdata_count;
wire [31:0] dbg_dn_rdata_count;
wire [3:0]  dbg_state;

wire [4:0] dn_cmd_addr;
reg        dn_cmd_ready = 1'b0;
wire       dn_cmd_valid;
wire       dn_cmd_we;

reg  [15:0] dn_rdata_data = 16'd0;
wire        dn_rdata_ready;
reg         dn_rdata_valid = 1'b0;

wire [15:0] dn_wdata_data;
reg         dn_wdata_ready = 1'b0;
wire        dn_wdata_valid;
wire [1:0]  dn_wdata_we;

integer cmd_count = 0;
integer wdata_count = 0;
integer rdata_count = 0;
integer errors = 0;

litedram_native_bridge_32to16 #(
    .UP_ADDR_WIDTH(4),
    .DN_ADDR_WIDTH(5)
) dut (
    .clk(clk),
    .rst(rst),
    .up_cmd_addr(up_cmd_addr),
    .up_cmd_valid(up_cmd_valid),
    .up_cmd_ready(up_cmd_ready),
    .up_cmd_we(up_cmd_we),
    .up_rdata_data(up_rdata_data),
    .up_rdata_ready(up_rdata_ready),
    .up_rdata_valid(up_rdata_valid),
    .up_wdata_data(up_wdata_data),
    .up_wdata_ready(up_wdata_ready),
    .up_wdata_valid(up_wdata_valid),
    .up_wdata_we(up_wdata_we),
    .dbg_dn_cmd_count(dbg_dn_cmd_count),
    .dbg_dn_wdata_count(dbg_dn_wdata_count),
    .dbg_dn_rdata_count(dbg_dn_rdata_count),
    .dbg_state(dbg_state),
    .dn_cmd_addr(dn_cmd_addr),
    .dn_cmd_ready(dn_cmd_ready),
    .dn_cmd_valid(dn_cmd_valid),
    .dn_cmd_we(dn_cmd_we),
    .dn_rdata_data(dn_rdata_data),
    .dn_rdata_ready(dn_rdata_ready),
    .dn_rdata_valid(dn_rdata_valid),
    .dn_wdata_data(dn_wdata_data),
    .dn_wdata_ready(dn_wdata_ready),
    .dn_wdata_valid(dn_wdata_valid),
    .dn_wdata_we(dn_wdata_we)
);

task tick;
    begin
        @(posedge clk);
        #1;
    end
endtask

task fail;
    input [8*96-1:0] msg;
    begin
        $display("FAIL: %0s", msg);
        errors = errors + 1;
    end
endtask

always @(posedge clk) begin
    if (!rst) begin
        if (dn_cmd_valid && dn_cmd_ready) begin
            if (cmd_count == 0 && (dn_cmd_addr !== 5'd10 || !dn_cmd_we)) fail("low write command mismatch");
            if (cmd_count == 1 && (dn_cmd_addr !== 5'd11 || !dn_cmd_we)) fail("high write command mismatch");
            if (cmd_count == 2 && (dn_cmd_addr !== 5'd6 || dn_cmd_we)) fail("low read command mismatch");
            if (cmd_count == 3 && (dn_cmd_addr !== 5'd7 || dn_cmd_we)) fail("high read command mismatch");
            cmd_count = cmd_count + 1;
        end
        if (dn_wdata_valid && dn_wdata_ready) begin
            if (wdata_count == 0 && (dn_wdata_data !== 16'hBEEF || dn_wdata_we !== 2'b11)) fail("low write data mismatch");
            if (wdata_count == 1 && (dn_wdata_data !== 16'hCAFE || dn_wdata_we !== 2'b10)) fail("high write data mismatch");
            wdata_count = wdata_count + 1;
        end
        if (dn_rdata_valid && dn_rdata_ready) begin
            rdata_count = rdata_count + 1;
        end
    end
end

initial begin
    repeat (4) tick();
    rst = 1'b0;
    tick();

    up_cmd_addr = 4'd5;
    up_cmd_we = 1'b1;
    up_cmd_valid = 1'b1;
    tick();
    up_cmd_valid = 1'b0;

    up_wdata_data = 32'hCAFE_BEEF;
    up_wdata_we = 4'b1011;
    up_wdata_valid = 1'b1;
    tick();
    up_wdata_valid = 1'b0;

    dn_cmd_ready = 1'b1;
    repeat (3) tick();
    if (cmd_count !== 1) fail("write low command repeated while data was stalled");
    if (wdata_count !== 0) fail("write data accepted before ready");

    dn_wdata_ready = 1'b1;
    tick();
    dn_wdata_ready = 1'b0;
    repeat (2) tick();
    if (cmd_count !== 2) fail("write high command did not fire once");
    if (wdata_count !== 1) fail("write low data did not fire once");

    dn_wdata_ready = 1'b1;
    tick();
    dn_wdata_ready = 1'b0;
    tick();
    if (!up_cmd_ready) fail("upstream port did not return idle after write");
    if (cmd_count !== 2 || wdata_count !== 2) fail("write split count mismatch");

    dn_cmd_ready = 1'b1;
    up_cmd_addr = 4'd3;
    up_cmd_we = 1'b0;
    up_cmd_valid = 1'b1;
    tick();
    up_cmd_valid = 1'b0;
    repeat (2) tick();
    if (cmd_count !== 3) fail("read low command did not fire once");

    dn_rdata_data = 16'h1234;
    dn_rdata_valid = 1'b1;
    tick();
    dn_rdata_valid = 1'b0;
    repeat (2) tick();
    if (cmd_count !== 4) fail("read high command did not fire once");

    dn_rdata_data = 16'hABCD;
    dn_rdata_valid = 1'b1;
    tick();
    if (!up_rdata_valid) fail("upstream read response missing");
    if (up_rdata_data !== 32'hABCD_1234) fail("upstream read response data mismatch");
    dn_rdata_valid = 1'b0;
    tick();

    if (dbg_dn_cmd_count !== 32'd4) fail("debug command counter mismatch");
    if (dbg_dn_wdata_count !== 32'd2) fail("debug write-data counter mismatch");
    if (dbg_dn_rdata_count !== 32'd2) fail("debug read-data counter mismatch");

    if (errors == 0) begin
        $display("PASS");
        $finish;
    end

    $display("FAIL: %0d error(s)", errors);
    $finish;
end

endmodule

`default_nettype wire
