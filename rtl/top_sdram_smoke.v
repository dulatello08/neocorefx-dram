`default_nettype none

module top_sdram_smoke (
    input  wire        clk_25mhz,
    output wire [7:0]  led,
    output wire        ftdi_rxd,

    output wire        sdram_clk,
    output wire        sdram_cke,
    output wire        sdram_csn,
    output wire        sdram_wen,
    output wire        sdram_rasn,
    output wire        sdram_casn,
    output wire [12:0] sdram_a,
    output wire [1:0]  sdram_ba,
    output wire [1:0]  sdram_dqm,
    inout  wire [15:0] sdram_d
);

wire clk_sys;
wire pll_locked;

pll_25_to_sys u_pll (
    .clkin   (clk_25mhz),
    .clkout0 (clk_sys),
    .locked  (pll_locked)
);

reg [7:0] rst_count = 8'hff;
wire sys_rst = (rst_count != 8'd0);

always @(posedge clk_sys) begin
    if (!pll_locked) begin
        rst_count <= 8'hff;
    end else if (rst_count != 8'd0) begin
        rst_count <= rst_count - 1'b1;
    end
end

ODDRX1F u_sdram_clk_ddr (
    .D0   (1'b0),
    .D1   (1'b1),
    .SCLK (clk_sys),
    .RST  (1'b0),
    .Q    (sdram_clk)
);

wire done;
wire fail;
wire [15:0] read0;
wire [15:0] read1;
wire [15:0] read2;
wire [15:0] read3;
wire [15:0] live_dq;

sdram_smoke_controller u_smoke (
    .clk        (clk_sys),
    .rst        (sys_rst),
    .sdram_cke  (sdram_cke),
    .sdram_csn  (sdram_csn),
    .sdram_wen  (sdram_wen),
    .sdram_rasn (sdram_rasn),
    .sdram_casn (sdram_casn),
    .sdram_a    (sdram_a),
    .sdram_ba   (sdram_ba),
    .sdram_dqm  (sdram_dqm),
    .sdram_d    (sdram_d),
    .done       (done),
    .fail       (fail),
    .read0      (read0),
    .read1      (read1),
    .read2      (read2),
    .read3      (read3),
    .live_dq    (live_dq)
);

uart_smoke_tx u_uart (
    .clk        (clk_sys),
    .rst        (sys_rst),
    .pll_locked (pll_locked),
    .done       (done),
    .fail       (fail),
    .read0      (read0),
    .read1      (read1),
    .read2      (read2),
    .read3      (read3),
    .live_dq    (live_dq),
    .tx         (ftdi_rxd)
);

assign led = {pll_locked, sys_rst, done, fail, read0[0], read1[0], read2[0], read3[0]};

endmodule

`default_nettype wire
