`default_nettype none

module sdram_smoke_controller (
    input  wire        clk,
    input  wire        rst,

    output reg         sdram_cke,
    output reg         sdram_csn,
    output reg         sdram_wen,
    output reg         sdram_rasn,
    output reg         sdram_casn,
    output reg  [12:0] sdram_a,
    output reg  [1:0]  sdram_ba,
    output wire [1:0]  sdram_dqm,
    inout  wire [15:0] sdram_d,

    output reg         done,
    output wire        fail,
    output reg  [15:0] read0,
    output reg  [15:0] read1,
    output reg  [15:0] read2,
    output reg  [15:0] read3,
    output reg  [15:0] live_dq
);

localparam [3:0] CMD_MRS = 4'b0000;
localparam [3:0] CMD_REF = 4'b0001;
localparam [3:0] CMD_PRE = 4'b0010;
localparam [3:0] CMD_ACT = 4'b0011;
localparam [3:0] CMD_WR  = 4'b0100;
localparam [3:0] CMD_RD  = 4'b0101;
localparam [3:0] CMD_NOP = 4'b0111;

localparam integer INIT_WAIT_CYCLES = 12000;
localparam integer TRP_CYCLES       = 2;
localparam integer TRFC_CYCLES      = 5;
localparam integer TMRD_CYCLES      = 2;
localparam integer TRCD_CYCLES      = 2;
localparam integer TWR_CYCLES       = 2;
localparam integer READ_SAMPLE_WAIT = 3;

localparam [4:0] ST_INIT_WAIT   = 5'd0;
localparam [4:0] ST_INIT_PRE    = 5'd1;
localparam [4:0] ST_INIT_REF1   = 5'd2;
localparam [4:0] ST_INIT_REF2   = 5'd3;
localparam [4:0] ST_INIT_MRS    = 5'd4;
localparam [4:0] ST_ACT_WRITE   = 5'd5;
localparam [4:0] ST_WRITE       = 5'd6;
localparam [4:0] ST_WRITE_WAIT  = 5'd7;
localparam [4:0] ST_PRE_READ    = 5'd8;
localparam [4:0] ST_ACT_READ    = 5'd9;
localparam [4:0] ST_READ        = 5'd10;
localparam [4:0] ST_READ_WAIT   = 5'd11;
localparam [4:0] ST_DONE        = 5'd12;

reg [4:0] state = ST_INIT_WAIT;
reg [15:0] wait_count = 16'd0;
reg [1:0] index = 2'd0;
reg [15:0] dq_out = 16'h0000;
reg dq_oe = 1'b0;

assign sdram_d = dq_oe ? dq_out : 16'hzzzz;
assign sdram_dqm = 2'b00;
assign fail = done && ((read0 != 16'hA5A5) || (read1 != 16'h5A5A) ||
                       (read2 != 16'hFFFF) || (read3 != 16'h0000));

function [15:0] pattern;
    input [1:0] sel;
    begin
        case (sel)
            2'd0: pattern = 16'hA5A5;
            2'd1: pattern = 16'h5A5A;
            2'd2: pattern = 16'hFFFF;
            default: pattern = 16'h0000;
        endcase
    end
endfunction

task issue_cmd;
    input [3:0] cmd;
    begin
        sdram_csn  <= 1'b0;
        sdram_rasn <= cmd[2];
        sdram_casn <= cmd[1];
        sdram_wen  <= cmd[0];
    end
endtask

always @(posedge clk) begin
    if (rst) begin
        state      <= ST_INIT_WAIT;
        wait_count <= 16'd0;
        index      <= 2'd0;
        dq_out     <= 16'h0000;
        dq_oe      <= 1'b0;
        done       <= 1'b0;
        read0      <= 16'h0000;
        read1      <= 16'h0000;
        read2      <= 16'h0000;
        read3      <= 16'h0000;
        live_dq    <= 16'h0000;
        sdram_cke  <= 1'b0;
        sdram_csn  <= 1'b0;
        sdram_wen  <= 1'b1;
        sdram_rasn <= 1'b1;
        sdram_casn <= 1'b1;
        sdram_a    <= 13'h0000;
        sdram_ba   <= 2'b00;
    end else begin
        live_dq   <= sdram_d;
        dq_oe     <= 1'b0;
        sdram_cke <= 1'b1;
        sdram_a   <= 13'h0000;
        sdram_ba  <= 2'b00;
        issue_cmd(CMD_NOP);

        case (state)
            ST_INIT_WAIT: begin
                if (wait_count == (INIT_WAIT_CYCLES - 1)) begin
                    wait_count <= 16'd0;
                    state      <= ST_INIT_PRE;
                end else begin
                    wait_count <= wait_count + 1'b1;
                end
            end

            ST_INIT_PRE: begin
                if (wait_count == 16'd0) begin
                    sdram_a[10] <= 1'b1;
                    issue_cmd(CMD_PRE);
                    wait_count <= TRP_CYCLES[15:0];
                end else if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    state      <= ST_INIT_REF1;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_INIT_REF1: begin
                if (wait_count == 16'd0) begin
                    issue_cmd(CMD_REF);
                    wait_count <= TRFC_CYCLES[15:0];
                end else if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    state      <= ST_INIT_REF2;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_INIT_REF2: begin
                if (wait_count == 16'd0) begin
                    issue_cmd(CMD_REF);
                    wait_count <= TRFC_CYCLES[15:0];
                end else if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    state      <= ST_INIT_MRS;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_INIT_MRS: begin
                if (wait_count == 16'd0) begin
                    sdram_a    <= 13'h020;
                    sdram_ba   <= 2'b00;
                    issue_cmd(CMD_MRS);
                    wait_count <= TMRD_CYCLES[15:0];
                end else if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    state      <= ST_ACT_WRITE;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_ACT_WRITE: begin
                if (wait_count == 16'd0) begin
                    sdram_a    <= 13'h0000;
                    sdram_ba   <= 2'b00;
                    issue_cmd(CMD_ACT);
                    wait_count <= TRCD_CYCLES[15:0];
                    index      <= 2'd0;
                end else if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    state      <= ST_WRITE;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_WRITE: begin
                sdram_a          <= {10'd0, index};
                sdram_a[10]      <= 1'b0;
                sdram_ba         <= 2'b00;
                dq_out           <= pattern(index);
                dq_oe            <= 1'b1;
                issue_cmd(CMD_WR);
                wait_count       <= TWR_CYCLES[15:0];
                state            <= ST_WRITE_WAIT;
            end

            ST_WRITE_WAIT: begin
                if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    if (index == 2'd3) begin
                        state <= ST_PRE_READ;
                    end else begin
                        index <= index + 1'b1;
                        state <= ST_WRITE;
                    end
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_PRE_READ: begin
                if (wait_count == 16'd0) begin
                    sdram_a[10] <= 1'b1;
                    issue_cmd(CMD_PRE);
                    wait_count <= TRP_CYCLES[15:0];
                end else if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    state      <= ST_ACT_READ;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_ACT_READ: begin
                if (wait_count == 16'd0) begin
                    sdram_a    <= 13'h0000;
                    sdram_ba   <= 2'b00;
                    issue_cmd(CMD_ACT);
                    wait_count <= TRCD_CYCLES[15:0];
                    index      <= 2'd0;
                end else if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    state      <= ST_READ;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_READ: begin
                sdram_a     <= {10'd0, index};
                sdram_a[10] <= 1'b0;
                sdram_ba    <= 2'b00;
                issue_cmd(CMD_RD);
                wait_count  <= READ_SAMPLE_WAIT[15:0];
                state       <= ST_READ_WAIT;
            end

            ST_READ_WAIT: begin
                if (wait_count == 16'd1) begin
                    case (index)
                        2'd0: read0 <= sdram_d;
                        2'd1: read1 <= sdram_d;
                        2'd2: read2 <= sdram_d;
                        default: read3 <= sdram_d;
                    endcase
                    wait_count <= 16'd0;
                    if (index == 2'd3) begin
                        state <= ST_DONE;
                    end else begin
                        index <= index + 1'b1;
                        state <= ST_READ;
                    end
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            default: begin
                done  <= 1'b1;
                state <= ST_DONE;
            end
        endcase
    end
end

endmodule

`default_nettype wire
