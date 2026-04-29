`default_nettype none

module litedram_test_master #(
    parameter integer ADDR_WIDTH = 24,
    parameter integer DATA_WIDTH = 16,
    parameter integer TEST_WORDS = 1,
    parameter integer SKIP_WRITES = 0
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
    output wire                   fail,
    output reg  [31:0]            error_count,
    output wire                   heartbeat,

    // Diagnostic outputs: capture first error
    output reg  [DATA_WIDTH-1:0]  dbg_got,      // actual read data on first error
    output reg  [DATA_WIDTH-1:0]  dbg_expected,  // expected data on first error
    output reg  [ADDR_WIDTH-1:0]  dbg_err_addr,  // address of first error
    output reg  [31:0]            dbg_write_cmd_count,
    output reg  [31:0]            dbg_write_data_count,
    output reg  [31:0]            dbg_read_cmd_count,
    output reg  [31:0]            dbg_read_data_count,
    output reg  [DATA_WIDTH-1:0]  dbg_first_read_got,
    output reg  [DATA_WIDTH-1:0]  dbg_first_read_expected,
    output reg  [ADDR_WIDTH-1:0]  dbg_first_read_addr,
    output reg  [DATA_WIDTH-1:0]  dbg_read_sample0,
    output reg  [DATA_WIDTH-1:0]  dbg_read_sample1,
    output reg  [DATA_WIDTH-1:0]  dbg_read_sample2,
    output reg  [DATA_WIDTH-1:0]  dbg_read_sample3
);

localparam [2:0] ST_WRITE    = 3'd0;
localparam [2:0] ST_WRITE_DLY= 3'd1;
localparam [2:0] ST_READ_CMD = 3'd2;
localparam [2:0] ST_READ_WAIT= 3'd3;
localparam [2:0] ST_DONE     = 3'd4;

reg [2:0] state;
reg [ADDR_WIDTH-1:0] wr_addr;
reg [ADDR_WIDTH-1:0] rd_addr;
reg cmd_sent;
reg wdata_sent;
reg first_error_seen;
reg [25:0] hb_counter;
reg [7:0] delay_count;
reg [15:0] timeout_count;

function [DATA_WIDTH-1:0] pattern;
    input [ADDR_WIDTH-1:0] addr;
    begin
        pattern = addr[DATA_WIDTH-1:0] ^ {DATA_WIDTH/8{8'hA5}};
    end
endfunction

assign rdata_ready = 1'b1;
assign heartbeat   = hb_counter[25];
assign fail        = done && (error_count != 32'd0);

always @(posedge clk) begin
    if (rst) begin
        state       <= SKIP_WRITES ? ST_READ_CMD : ST_WRITE;
        wr_addr     <= {ADDR_WIDTH{1'b0}};
        rd_addr     <= {ADDR_WIDTH{1'b0}};
        cmd_valid   <= 1'b0;
        cmd_we      <= 1'b0;
        cmd_addr    <= {ADDR_WIDTH{1'b0}};
        wdata_valid <= 1'b0;
        wdata_data  <= {DATA_WIDTH{1'b0}};
        wdata_we    <= {(DATA_WIDTH/8){1'b0}};
        done        <= 1'b0;
        error_count <= 32'd0;
        cmd_sent    <= 1'b0;
        wdata_sent  <= 1'b0;
        first_error_seen <= 1'b0;
        hb_counter  <= 26'd0;
        delay_count <= 8'd0;
        timeout_count <= 16'd0;
        dbg_got      <= {DATA_WIDTH{1'b0}};
        dbg_expected <= {DATA_WIDTH{1'b0}};
        dbg_err_addr <= {ADDR_WIDTH{1'b0}};
        dbg_write_cmd_count      <= 32'd0;
        dbg_write_data_count     <= 32'd0;
        dbg_read_cmd_count       <= 32'd0;
        dbg_read_data_count      <= 32'd0;
        dbg_first_read_got       <= {DATA_WIDTH{1'b0}};
        dbg_first_read_expected  <= {DATA_WIDTH{1'b0}};
        dbg_first_read_addr      <= {ADDR_WIDTH{1'b0}};
        dbg_read_sample0         <= {DATA_WIDTH{1'b0}};
        dbg_read_sample1         <= {DATA_WIDTH{1'b0}};
        dbg_read_sample2         <= {DATA_WIDTH{1'b0}};
        dbg_read_sample3         <= {DATA_WIDTH{1'b0}};
    end else begin
        hb_counter <= hb_counter + 1'b1;

        case (state)
            ST_WRITE: begin
                cmd_we   <= 1'b1;
                cmd_addr <= wr_addr;
                timeout_count <= timeout_count + 1'b1;

                wdata_we    <= {(DATA_WIDTH/8){1'b1}};
                wdata_data  <= pattern(wr_addr);

                if (!cmd_sent) cmd_valid <= 1'b1;
                if (!wdata_sent) wdata_valid <= 1'b1;

                if (cmd_valid && cmd_ready && !cmd_sent) begin
                    cmd_sent <= 1'b1;
                    cmd_valid <= 1'b0;
                    dbg_write_cmd_count <= dbg_write_cmd_count + 1'b1;
                end
                if (wdata_valid && wdata_ready && !wdata_sent) begin
                    wdata_sent <= 1'b1;
                    wdata_valid <= 1'b0;
                    dbg_write_data_count <= dbg_write_data_count + 1'b1;
                end

                if ((cmd_sent || (cmd_valid && cmd_ready)) &&
                    (wdata_sent || (wdata_valid && wdata_ready))) begin
                    cmd_valid   <= 1'b0;
                    wdata_valid <= 1'b0;
                    cmd_sent    <= 1'b0;
                    wdata_sent  <= 1'b0;
                    timeout_count <= 16'd0;
                    delay_count <= 8'd255;
                    state <= ST_WRITE_DLY;
                end else if (timeout_count == 16'hFFFF) begin
                    // Timeout! Move to read state to see if it unblocks
                    cmd_sent    <= 1'b0;
                    wdata_sent  <= 1'b0;
                    cmd_valid   <= 1'b0;
                    wdata_valid <= 1'b0;
                    timeout_count <= 16'd0;
                    state <= ST_READ_CMD;
                end
            end
            
            ST_WRITE_DLY: begin
                if (delay_count == 8'd0) begin
                    if (wr_addr == (TEST_WORDS-1)) begin
                        rd_addr <= {ADDR_WIDTH{1'b0}};
                        state   <= ST_READ_CMD;
                    end else begin
                        wr_addr <= wr_addr + 1'b1;
                        state   <= ST_WRITE;
                    end
                end else begin
                    delay_count <= delay_count - 1'b1;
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
                    dbg_read_cmd_count <= dbg_read_cmd_count + 1'b1;
                end
            end

            ST_READ_WAIT: begin
                if (rdata_valid) begin
                    if (dbg_read_data_count == 32'd0) begin
                        dbg_first_read_got      <= rdata_data;
                        dbg_first_read_expected <= pattern(rd_addr);
                        dbg_first_read_addr     <= rd_addr;
                        dbg_read_sample0        <= rdata_data;
                    end else if (dbg_read_data_count == 32'd1) begin
                        dbg_read_sample1        <= rdata_data;
                    end else if (dbg_read_data_count == 32'd2) begin
                        dbg_read_sample2        <= rdata_data;
                    end else if (dbg_read_data_count == 32'd3) begin
                        dbg_read_sample3        <= rdata_data;
                    end
                    dbg_read_data_count <= dbg_read_data_count + 1'b1;

                    if (rdata_data != pattern(rd_addr)) begin
                        if (error_count == 32'd0) begin
                            dbg_got      <= rdata_data;
                            dbg_expected <= pattern(rd_addr);
                            dbg_err_addr <= rd_addr;
                            first_error_seen <= 1'b1;
                        end
                        error_count <= error_count + 1'b1;
                    end

                    if (rd_addr == (TEST_WORDS-1)) begin
                        done  <= 1'b1;
                        state <= ST_DONE;
                    end else begin
                        rd_addr   <= rd_addr + 1'b1;
                        cmd_sent  <= 1'b0;
                        state     <= ST_READ_CMD;
                    end
                end
            end

            default: begin
                // Hold status in ST_DONE.
                cmd_valid   <= 1'b0;
                wdata_valid <= 1'b0;
            end
        endcase
    end
end

endmodule

`default_nettype wire
