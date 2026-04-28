`default_nettype none

module uart_smoke_tx #(
    parameter integer CLKS_PER_BIT = 521,
    parameter integer REPORT_PERIOD_CYCLES = 30000000
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        pll_locked,
    input  wire        done,
    input  wire        fail,
    input  wire [15:0] read0,
    input  wire [15:0] read1,
    input  wire [15:0] read2,
    input  wire [15:0] read3,
    input  wire [15:0] live_dq,
    output wire        tx
);

localparam integer MSG_LEN = 105;

reg [31:0] period_count = 32'd0;
reg [7:0] msg_pos = 8'd0;
reg active = 1'b0;
reg tx_valid = 1'b0;
reg [7:0] tx_data = 8'h00;

wire tx_ready;

function [7:0] hex_nibble;
    input [3:0] value;
    begin
        hex_nibble = (value < 4'd10) ? (8'h30 + value) : (8'h41 + value - 4'd10);
    end
endfunction

function [7:0] bit_char;
    input value;
    begin
        bit_char = value ? "1" : "0";
    end
endfunction

function [7:0] word_hex;
    input [15:0] word;
    input [1:0] nibble;
    begin
        case (nibble)
            2'd0: word_hex = hex_nibble(word[15:12]);
            2'd1: word_hex = hex_nibble(word[11:8]);
            2'd2: word_hex = hex_nibble(word[7:4]);
            default: word_hex = hex_nibble(word[3:0]);
        endcase
    end
endfunction

function [7:0] msg_char;
    input [7:0] idx;
    begin
        case (idx)
            8'd0:  msg_char = 8'h0d;
            8'd1:  msg_char = 8'h0a;
            8'd2:  msg_char = "S";
            8'd3:  msg_char = "M";
            8'd4:  msg_char = "O";
            8'd5:  msg_char = "K";
            8'd6:  msg_char = "E";
            8'd7:  msg_char = "6";
            8'd8:  msg_char = "0";
            8'd9:  msg_char = " ";
            8'd10: msg_char = "p";
            8'd11: msg_char = "l";
            8'd12: msg_char = "l";
            8'd13: msg_char = "=";
            8'd14: msg_char = bit_char(pll_locked);
            8'd15: msg_char = " ";
            8'd16: msg_char = "d";
            8'd17: msg_char = "o";
            8'd18: msg_char = "n";
            8'd19: msg_char = "e";
            8'd20: msg_char = "=";
            8'd21: msg_char = bit_char(done);
            8'd22: msg_char = " ";
            8'd23: msg_char = "f";
            8'd24: msg_char = "a";
            8'd25: msg_char = "i";
            8'd26: msg_char = "l";
            8'd27: msg_char = "=";
            8'd28: msg_char = bit_char(fail);
            8'd29: msg_char = 8'h0d;
            8'd30: msg_char = 8'h0a;
            8'd31: msg_char = "r";
            8'd32: msg_char = "0";
            8'd33: msg_char = "=";
            8'd34: msg_char = word_hex(read0, 2'd0);
            8'd35: msg_char = word_hex(read0, 2'd1);
            8'd36: msg_char = word_hex(read0, 2'd2);
            8'd37: msg_char = word_hex(read0, 2'd3);
            8'd38: msg_char = " ";
            8'd39: msg_char = "r";
            8'd40: msg_char = "1";
            8'd41: msg_char = "=";
            8'd42: msg_char = word_hex(read1, 2'd0);
            8'd43: msg_char = word_hex(read1, 2'd1);
            8'd44: msg_char = word_hex(read1, 2'd2);
            8'd45: msg_char = word_hex(read1, 2'd3);
            8'd46: msg_char = " ";
            8'd47: msg_char = "r";
            8'd48: msg_char = "2";
            8'd49: msg_char = "=";
            8'd50: msg_char = word_hex(read2, 2'd0);
            8'd51: msg_char = word_hex(read2, 2'd1);
            8'd52: msg_char = word_hex(read2, 2'd2);
            8'd53: msg_char = word_hex(read2, 2'd3);
            8'd54: msg_char = " ";
            8'd55: msg_char = "r";
            8'd56: msg_char = "3";
            8'd57: msg_char = "=";
            8'd58: msg_char = word_hex(read3, 2'd0);
            8'd59: msg_char = word_hex(read3, 2'd1);
            8'd60: msg_char = word_hex(read3, 2'd2);
            8'd61: msg_char = word_hex(read3, 2'd3);
            8'd62: msg_char = 8'h0d;
            8'd63: msg_char = 8'h0a;
            8'd64: msg_char = "e";
            8'd65: msg_char = "0";
            8'd66: msg_char = "=";
            8'd67: msg_char = "A";
            8'd68: msg_char = "5";
            8'd69: msg_char = "A";
            8'd70: msg_char = "5";
            8'd71: msg_char = " ";
            8'd72: msg_char = "e";
            8'd73: msg_char = "1";
            8'd74: msg_char = "=";
            8'd75: msg_char = "5";
            8'd76: msg_char = "A";
            8'd77: msg_char = "5";
            8'd78: msg_char = "A";
            8'd79: msg_char = " ";
            8'd80: msg_char = "e";
            8'd81: msg_char = "2";
            8'd82: msg_char = "=";
            8'd83: msg_char = "F";
            8'd84: msg_char = "F";
            8'd85: msg_char = "F";
            8'd86: msg_char = "F";
            8'd87: msg_char = " ";
            8'd88: msg_char = "e";
            8'd89: msg_char = "3";
            8'd90: msg_char = "=";
            8'd91: msg_char = "0";
            8'd92: msg_char = "0";
            8'd93: msg_char = "0";
            8'd94: msg_char = "0";
            8'd95: msg_char = 8'h0d;
            8'd96: msg_char = 8'h0a;
            8'd97: msg_char = "d";
            8'd98: msg_char = "q";
            8'd99: msg_char = "=";
            8'd100: msg_char = word_hex(live_dq, 2'd0);
            8'd101: msg_char = word_hex(live_dq, 2'd1);
            8'd102: msg_char = word_hex(live_dq, 2'd2);
            8'd103: msg_char = word_hex(live_dq, 2'd3);
            8'd104: msg_char = 8'h0a;
            default: msg_char = " ";
        endcase
    end
endfunction

uart_tx_byte #(
    .CLKS_PER_BIT(CLKS_PER_BIT)
) u_uart_tx (
    .clk  (clk),
    .rst  (rst),
    .valid(tx_valid),
    .data (tx_data),
    .ready(tx_ready),
    .tx   (tx)
);

always @(posedge clk) begin
    if (rst) begin
        period_count <= 32'd0;
        msg_pos      <= 8'd0;
        active       <= 1'b0;
        tx_valid     <= 1'b0;
        tx_data      <= 8'h00;
    end else begin
        tx_valid <= 1'b0;

        if (!active) begin
            msg_pos <= 8'd0;
            if (done) begin
                if (period_count == 32'd0) begin
                    active       <= 1'b1;
                    period_count <= REPORT_PERIOD_CYCLES[31:0];
                end else begin
                    period_count <= period_count - 1'b1;
                end
            end else begin
                period_count <= 32'd0;
            end
        end else begin
            if (!tx_valid) begin
                tx_valid <= 1'b1;
                tx_data  <= msg_char(msg_pos);
            end else if (tx_ready) begin
                tx_valid <= 1'b0;
                if (msg_pos == (MSG_LEN - 1)) begin
                    active  <= 1'b0;
                    msg_pos <= 8'd0;
                end else begin
                    msg_pos <= msg_pos + 1'b1;
                end
            end else begin
                tx_valid <= 1'b1;
            end
        end
    end
end

endmodule

`default_nettype wire
