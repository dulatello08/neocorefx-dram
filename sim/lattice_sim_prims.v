`default_nettype none

module FD1S3BX (
    input  wire CK,
    input  wire D,
    input  wire PD,
    output reg  Q
);
always @(posedge CK or posedge PD) begin
    if (PD) begin
        Q <= 1'b1;
    end else begin
        Q <= D;
    end
end
endmodule

module OFS1P3BX (
    input  wire D,
    input  wire PD,
    input  wire SCLK,
    input  wire SP,
    output reg  Q
);
always @(posedge SCLK or posedge PD) begin
    if (PD) begin
        Q <= 1'b1;
    end else if (SP) begin
        Q <= D;
    end
end
endmodule

module IFS1P3BX (
    input  wire D,
    input  wire PD,
    input  wire SCLK,
    input  wire SP,
    output reg  Q
);
always @(posedge SCLK or posedge PD) begin
    if (PD) begin
        Q <= 1'b1;
    end else if (SP) begin
        Q <= D;
    end
end
endmodule

module ODDRX1F (
    input  wire D0,
    input  wire D1,
    input  wire SCLK,
    input  wire RST,
    output reg  Q
);
always @(posedge SCLK or posedge RST) begin
    if (RST) begin
        Q <= 1'b0;
    end else begin
        Q <= D0 ^ D1;
    end
end
endmodule

module TRELLIS_IO #(
    parameter DIR = "BIDIR"
) (
    inout  wire B,
    input  wire I,
    input  wire T,
    output wire O
);
assign B = T ? 1'bz : I;
assign O = B;
endmodule

`default_nettype wire
