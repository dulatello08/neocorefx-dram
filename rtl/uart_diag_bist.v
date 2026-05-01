`default_nettype none

module uart_tx_byte #(
    parameter integer CLKS_PER_BIT = 217
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       valid,
    input  wire [7:0] data,
    output wire       ready,
    output reg        tx
);

localparam [1:0] ST_IDLE  = 2'd0;
localparam [1:0] ST_START = 2'd1;
localparam [1:0] ST_DATA  = 2'd2;
localparam [1:0] ST_STOP  = 2'd3;

reg [1:0] state = ST_IDLE;
reg [15:0] clk_count = 16'd0;
reg [2:0] bit_index = 3'd0;
reg [7:0] data_q = 8'd0;

assign ready = (state == ST_IDLE);

always @(posedge clk) begin
    if (rst) begin
        state     <= ST_IDLE;
        clk_count <= 16'd0;
        bit_index <= 3'd0;
        data_q    <= 8'd0;
        tx        <= 1'b1;
    end else begin
        case (state)
            ST_IDLE: begin
                tx        <= 1'b1;
                clk_count <= 16'd0;
                bit_index <= 3'd0;
                if (valid) begin
                    data_q <= data;
                    tx     <= 1'b0;
                    state  <= ST_START;
                end
            end

            ST_START: begin
                if (clk_count == (CLKS_PER_BIT - 1)) begin
                    clk_count <= 16'd0;
                    tx        <= data_q[0];
                    state     <= ST_DATA;
                end else begin
                    clk_count <= clk_count + 1'b1;
                end
            end

            ST_DATA: begin
                if (clk_count == (CLKS_PER_BIT - 1)) begin
                    clk_count <= 16'd0;
                    if (bit_index == 3'd7) begin
                        bit_index <= 3'd0;
                        tx        <= 1'b1;
                        state     <= ST_STOP;
                    end else begin
                        bit_index <= bit_index + 1'b1;
                        tx        <= data_q[bit_index + 1'b1];
                    end
                end else begin
                    clk_count <= clk_count + 1'b1;
                end
            end

            default: begin
                if (clk_count == (CLKS_PER_BIT - 1)) begin
                    clk_count <= 16'd0;
                    state     <= ST_IDLE;
                end else begin
                    clk_count <= clk_count + 1'b1;
                end
            end
        endcase
    end
end

endmodule

module uart_diag_bist #(
    parameter integer ADDR_WIDTH = 23,
    parameter integer DATA_WIDTH = 32,
    parameter integer CLKS_PER_BIT = 217,
    parameter integer REPORT_PERIOD_CYCLES = 12500000
) (
    input  wire                         clk,
    input  wire                         rst,
    input  wire                         init_done,
    input  wire                         init_error,
    input  wire                         bist_done,
    input  wire                         bist_fail,
    input  wire [31:0]                  error_count,
    input  wire [31:0]                  write_cmd_count,
    input  wire [31:0]                  read_cmd_count,
    input  wire [ADDR_WIDTH-1:0]        first_error_addr,
    input  wire [DATA_WIDTH-1:0]        first_error_got,
    input  wire [DATA_WIDTH-1:0]        first_error_expected,
    input  wire [7:0]                   phase,
    input  wire                         heartbeat,
    output wire                         tx
);

localparam integer MSG_LEN = 98;

reg [31:0] period_count = 32'd0;
reg [7:0]  msg_pos = 8'd0;
reg        active = 1'b0;
reg        tx_valid = 1'b0;
reg [7:0]  tx_data = 8'h00;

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

function [7:0] msg_char;
    input [7:0] idx;
    begin
        case (idx)
            8'd0:  msg_char = "I";
            8'd1:  msg_char = "D";
            8'd2:  msg_char = "=";
            8'd3:  msg_char = bit_char(init_done);
            8'd4:  msg_char = " ";
            8'd5:  msg_char = "I";
            8'd6:  msg_char = "E";
            8'd7:  msg_char = "=";
            8'd8:  msg_char = bit_char(init_error);
            8'd9:  msg_char = " ";
            8'd10: msg_char = "B";
            8'd11: msg_char = "D";
            8'd12: msg_char = "=";
            8'd13: msg_char = bit_char(bist_done);
            8'd14: msg_char = " ";
            8'd15: msg_char = "B";
            8'd16: msg_char = "F";
            8'd17: msg_char = "=";
            8'd18: msg_char = bit_char(bist_fail);
            8'd19: msg_char = " ";
            8'd20: msg_char = "P";
            8'd21: msg_char = "H";
            8'd22: msg_char = "=";
            8'd23: msg_char = hex_nibble(phase[7:4]);
            8'd24: msg_char = hex_nibble(phase[3:0]);
            8'd25: msg_char = " ";
            8'd26: msg_char = "E";
            8'd27: msg_char = "C";
            8'd28: msg_char = "=";
            8'd29: msg_char = hex_nibble(error_count[31:28]);
            8'd30: msg_char = hex_nibble(error_count[27:24]);
            8'd31: msg_char = hex_nibble(error_count[23:20]);
            8'd32: msg_char = hex_nibble(error_count[19:16]);
            8'd33: msg_char = hex_nibble(error_count[15:12]);
            8'd34: msg_char = hex_nibble(error_count[11:8]);
            8'd35: msg_char = hex_nibble(error_count[7:4]);
            8'd36: msg_char = hex_nibble(error_count[3:0]);
            8'd37: msg_char = " ";
            8'd38: msg_char = "A";
            8'd39: msg_char = "=";
            8'd40: msg_char = hex_nibble(first_error_addr[22:20]);
            8'd41: msg_char = hex_nibble(first_error_addr[19:16]);
            8'd42: msg_char = hex_nibble(first_error_addr[15:12]);
            8'd43: msg_char = hex_nibble(first_error_addr[11:8]);
            8'd44: msg_char = hex_nibble(first_error_addr[7:4]);
            8'd45: msg_char = hex_nibble(first_error_addr[3:0]);
            8'd46: msg_char = " ";
            8'd47: msg_char = "G";
            8'd48: msg_char = "=";
            8'd49: msg_char = hex_nibble(first_error_got[31:28]);
            8'd50: msg_char = hex_nibble(first_error_got[27:24]);
            8'd51: msg_char = hex_nibble(first_error_got[23:20]);
            8'd52: msg_char = hex_nibble(first_error_got[19:16]);
            8'd53: msg_char = hex_nibble(first_error_got[15:12]);
            8'd54: msg_char = hex_nibble(first_error_got[11:8]);
            8'd55: msg_char = hex_nibble(first_error_got[7:4]);
            8'd56: msg_char = hex_nibble(first_error_got[3:0]);
            8'd57: msg_char = " ";
            8'd58: msg_char = "E";
            8'd59: msg_char = "=";
            8'd60: msg_char = hex_nibble(first_error_expected[31:28]);
            8'd61: msg_char = hex_nibble(first_error_expected[27:24]);
            8'd62: msg_char = hex_nibble(first_error_expected[23:20]);
            8'd63: msg_char = hex_nibble(first_error_expected[19:16]);
            8'd64: msg_char = hex_nibble(first_error_expected[15:12]);
            8'd65: msg_char = hex_nibble(first_error_expected[11:8]);
            8'd66: msg_char = hex_nibble(first_error_expected[7:4]);
            8'd67: msg_char = hex_nibble(first_error_expected[3:0]);
            8'd68: msg_char = " ";
            8'd69: msg_char = "H";
            8'd70: msg_char = "=";
            8'd71: msg_char = bit_char(heartbeat);
            8'd72: msg_char = " ";
            8'd73: msg_char = "W";
            8'd74: msg_char = "C";
            8'd75: msg_char = "=";
            8'd76: msg_char = hex_nibble(write_cmd_count[31:28]);
            8'd77: msg_char = hex_nibble(write_cmd_count[27:24]);
            8'd78: msg_char = hex_nibble(write_cmd_count[23:20]);
            8'd79: msg_char = hex_nibble(write_cmd_count[19:16]);
            8'd80: msg_char = hex_nibble(write_cmd_count[15:12]);
            8'd81: msg_char = hex_nibble(write_cmd_count[11:8]);
            8'd82: msg_char = hex_nibble(write_cmd_count[7:4]);
            8'd83: msg_char = hex_nibble(write_cmd_count[3:0]);
            8'd84: msg_char = " ";
            8'd85: msg_char = "R";
            8'd86: msg_char = "C";
            8'd87: msg_char = "=";
            8'd88: msg_char = hex_nibble(read_cmd_count[31:28]);
            8'd89: msg_char = hex_nibble(read_cmd_count[27:24]);
            8'd90: msg_char = hex_nibble(read_cmd_count[23:20]);
            8'd91: msg_char = hex_nibble(read_cmd_count[19:16]);
            8'd92: msg_char = hex_nibble(read_cmd_count[15:12]);
            8'd93: msg_char = hex_nibble(read_cmd_count[11:8]);
            8'd94: msg_char = hex_nibble(read_cmd_count[7:4]);
            8'd95: msg_char = hex_nibble(read_cmd_count[3:0]);
            8'd96: msg_char = 8'h0d;
            8'd97: msg_char = 8'h0a;
            default: msg_char = 8'h0a;
        endcase
    end
endfunction

always @(posedge clk) begin
    if (rst) begin
        period_count <= 32'd0;
        msg_pos      <= 8'd0;
        active       <= 1'b0;
        tx_valid     <= 1'b0;
        tx_data      <= 8'h00;
    end else begin
        if (!active) begin
            tx_valid <= 1'b0;
            if (period_count == REPORT_PERIOD_CYCLES-1) begin
                period_count <= 32'd0;
                active       <= 1'b1;
                msg_pos      <= 8'd0;
            end else begin
                period_count <= period_count + 1'b1;
            end
        end else begin
            if (tx_valid) begin
                if (tx_ready) begin
                    tx_valid <= 1'b0;
                    if (msg_pos == MSG_LEN-1) begin
                        active  <= 1'b0;
                        msg_pos <= 8'd0;
                    end else begin
                        msg_pos <= msg_pos + 1'b1;
                    end
                end
            end else begin
                if (tx_ready) begin
                    tx_valid <= 1'b1;
                    tx_data  <= msg_char(msg_pos);
                end
            end
        end
    end
end

uart_tx_byte #(
    .CLKS_PER_BIT(CLKS_PER_BIT)
) u_uart_tx (
    .clk   (clk),
    .rst   (rst),
    .valid (tx_valid),
    .data  (tx_data),
    .ready (tx_ready),
    .tx    (tx)
);

endmodule

`default_nettype wire
