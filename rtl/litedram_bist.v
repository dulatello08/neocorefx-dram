`default_nettype none

module litedram_bist #(
    parameter integer ADDR_WIDTH = 24,
    parameter integer DATA_WIDTH = 16,
    parameter integer TEST_WORDS = 1024
) (
    input  wire                   clk,
    input  wire                   rst,

    output reg                    cmd_valid,
    input  wire                   cmd_ready,
    output reg                    cmd_we,
    output reg  [ADDR_WIDTH-1:0]  cmd_addr,

    output reg                    wdata_valid,
    input  wire                   wdata_ready,
    output reg  [DATA_WIDTH-1:0]  wdata_data,
    output reg  [DATA_WIDTH/8-1:0] wdata_we,

    input  wire                   rdata_valid,
    output wire                   rdata_ready,
    input  wire [DATA_WIDTH-1:0]  rdata_data,

    output reg                    done,
    output reg                    fail,
    output reg  [31:0]            error_count,
    output wire                   heartbeat,

    output reg  [ADDR_WIDTH-1:0]  first_error_addr,
    output reg  [DATA_WIDTH-1:0]  first_error_got,
    output reg  [DATA_WIDTH-1:0]  first_error_expected
);

localparam [2:0] ST_WRITE    = 3'd0;
localparam [2:0] ST_READ_CMD = 3'd1;
localparam [2:0] ST_READ_WAIT= 3'd2;
localparam [2:0] ST_DONE     = 3'd3;

reg [2:0] state;
reg [ADDR_WIDTH-1:0] wr_addr;
reg [ADDR_WIDTH-1:0] rd_addr;
reg cmd_sent;
reg wdata_sent;
reg first_error_seen;
reg [25:0] hb_counter;

function [DATA_WIDTH-1:0] pattern;
    input [ADDR_WIDTH-1:0] addr;
    begin
        pattern = addr[DATA_WIDTH-1:0] ^ {DATA_WIDTH/8{8'hA5}};
    end
endfunction

assign rdata_ready = 1'b1;
assign heartbeat   = hb_counter[25];

always @(posedge clk) begin
    if (rst) begin
        state                 <= ST_WRITE;
        wr_addr               <= {ADDR_WIDTH{1'b0}};
        rd_addr               <= {ADDR_WIDTH{1'b0}};
        cmd_valid             <= 1'b0;
        cmd_we                <= 1'b0;
        cmd_addr              <= {ADDR_WIDTH{1'b0}};
        wdata_valid           <= 1'b0;
        wdata_data            <= {DATA_WIDTH{1'b0}};
        wdata_we              <= {(DATA_WIDTH/8){1'b0}};
        done                  <= 1'b0;
        fail                  <= 1'b0;
        error_count           <= 32'd0;
        cmd_sent              <= 1'b0;
        wdata_sent            <= 1'b0;
        first_error_seen      <= 1'b0;
        hb_counter            <= 26'd0;
        first_error_addr      <= {ADDR_WIDTH{1'b0}};
        first_error_got       <= {DATA_WIDTH{1'b0}};
        first_error_expected  <= {DATA_WIDTH{1'b0}};
    end else begin
        hb_counter <= hb_counter + 1'b1;

        case (state)
            ST_WRITE: begin
                cmd_we   <= 1'b1;
                cmd_addr <= wr_addr;

                if (!cmd_sent) begin
                    cmd_valid <= 1'b1;
                end
                if (!wdata_sent) begin
                    wdata_valid <= 1'b1;
                    wdata_we    <= {(DATA_WIDTH/8){1'b1}};
                    wdata_data  <= pattern(wr_addr);
                end

                if (cmd_valid && cmd_ready) begin
                    cmd_valid <= 1'b0;
                    cmd_sent  <= 1'b1;
                end
                if (wdata_valid && wdata_ready) begin
                    wdata_valid <= 1'b0;
                    wdata_sent  <= 1'b1;
                end

                if (cmd_sent && wdata_sent) begin
                    cmd_sent   <= 1'b0;
                    wdata_sent <= 1'b0;
                    if (wr_addr == (TEST_WORDS-1)) begin
                        rd_addr <= {ADDR_WIDTH{1'b0}};
                        state   <= ST_READ_CMD;
                    end else begin
                        wr_addr <= wr_addr + 1'b1;
                    end
                end
            end

            ST_READ_CMD: begin
                cmd_we      <= 1'b0;
                cmd_addr    <= rd_addr;
                wdata_valid <= 1'b0;

                if (!cmd_sent) begin
                    cmd_valid <= 1'b1;
                end

                if (cmd_valid && cmd_ready) begin
                    cmd_valid <= 1'b0;
                    cmd_sent  <= 1'b1;
                    state     <= ST_READ_WAIT;
                end
            end

            ST_READ_WAIT: begin
                if (rdata_valid) begin
                    if (rdata_data != pattern(rd_addr)) begin
                        error_count <= error_count + 1'b1;
                        fail <= 1'b1;
                        if (!first_error_seen) begin
                            first_error_seen     <= 1'b1;
                            first_error_addr     <= rd_addr;
                            first_error_got      <= rdata_data;
                            first_error_expected <= pattern(rd_addr);
                        end
                    end

                    if (rd_addr == (TEST_WORDS-1)) begin
                        done  <= 1'b1;
                        state <= ST_DONE;
                    end else begin
                        rd_addr  <= rd_addr + 1'b1;
                        cmd_sent <= 1'b0;
                        state    <= ST_READ_CMD;
                    end
                end
            end

            default: begin
                cmd_valid   <= 1'b0;
                wdata_valid <= 1'b0;
            end
        endcase
    end
end

endmodule

`default_nettype wire
