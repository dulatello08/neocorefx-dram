`default_nettype none

module litedram_native_bridge_32to16 #(
    parameter integer UP_ADDR_WIDTH = 23,
    parameter integer DN_ADDR_WIDTH = 24
) (
    input  wire                     clk,
    input  wire                     rst,

    // Upstream 32-bit native-like port (CPU-facing).
    input  wire [UP_ADDR_WIDTH-1:0] up_cmd_addr,
    input  wire                     up_cmd_valid,
    output wire                     up_cmd_ready,
    input  wire                     up_cmd_we,

    output reg  [31:0]              up_rdata_data,
    input  wire                     up_rdata_ready,
    output reg                      up_rdata_valid,

    input  wire [31:0]              up_wdata_data,
    output wire                     up_wdata_ready,
    input  wire                     up_wdata_valid,
    input  wire [3:0]               up_wdata_we,
    output reg  [31:0]              dbg_dn_cmd_count,
    output reg  [31:0]              dbg_dn_wdata_count,
    output reg  [31:0]              dbg_dn_rdata_count,
    output reg  [31:0]              dbg_dn_cmd_valid_count,
    output reg  [31:0]              dbg_dn_wdata_valid_count,
    output reg  [31:0]              dbg_dn_wdata_ready_count,
    output reg  [3:0]               dbg_state,

    // Downstream 16-bit native port (LiteDRAM-facing).
    output reg  [DN_ADDR_WIDTH-1:0] dn_cmd_addr,
    input  wire                     dn_cmd_ready,
    output reg                      dn_cmd_valid,
    output reg                      dn_cmd_we,

    input  wire [15:0]              dn_rdata_data,
    output wire                     dn_rdata_ready,
    input  wire                     dn_rdata_valid,

    output reg  [15:0]              dn_wdata_data,
    input  wire                     dn_wdata_ready,
    output reg                      dn_wdata_valid,
    output reg  [1:0]               dn_wdata_we
);

localparam [3:0] ST_IDLE       = 4'd0;
localparam [3:0] ST_WAIT_WDATA = 4'd1;
localparam [3:0] ST_WR_LO      = 4'd2;
localparam [3:0] ST_WR_HI      = 4'd3;
localparam [3:0] ST_RD_LO_CMD  = 4'd4;
localparam [3:0] ST_RD_LO_WAIT = 4'd5;
localparam [3:0] ST_RD_HI_CMD  = 4'd6;
localparam [3:0] ST_RD_HI_WAIT = 4'd7;
localparam [3:0] ST_RD_RESP    = 4'd8;

reg [3:0] state = ST_IDLE;
reg [UP_ADDR_WIDTH-1:0] up_addr_q = {UP_ADDR_WIDTH{1'b0}};
reg [31:0] up_wdata_q = 32'd0;
reg [3:0]  up_wmask_q = 4'd0;
reg [15:0] rd_lo_q = 16'd0;
reg wr_cmd_done = 1'b0;
reg wr_data_done = 1'b0;

wire [DN_ADDR_WIDTH-1:0] dn_base_addr = {{(DN_ADDR_WIDTH-UP_ADDR_WIDTH-1){1'b0}}, up_addr_q, 1'b0};

wire dn_cmd_fire   = dn_cmd_valid   && dn_cmd_ready;
wire dn_wdata_fire = dn_wdata_valid && dn_wdata_ready;
wire dn_rdata_fire = dn_rdata_valid && dn_rdata_ready;

assign up_cmd_ready = (state == ST_IDLE);
assign up_wdata_ready = (state == ST_WAIT_WDATA);
assign dn_rdata_ready = 1'b1;

always @(*) begin
    dn_cmd_addr   = {DN_ADDR_WIDTH{1'b0}};
    dn_cmd_valid  = 1'b0;
    dn_cmd_we     = 1'b0;
    dn_wdata_data = 16'd0;
    dn_wdata_valid= 1'b0;
    dn_wdata_we   = 2'b00;

    case (state)
        ST_WR_LO: begin
            if (!wr_cmd_done) begin
                dn_cmd_addr  = dn_base_addr;
                dn_cmd_valid = 1'b1;
                dn_cmd_we    = 1'b1;
            end
            if (!wr_data_done) begin
                dn_wdata_data  = up_wdata_q[15:0];
                dn_wdata_valid = 1'b1;
                dn_wdata_we    = up_wmask_q[1:0];
            end
        end

        ST_WR_HI: begin
            if (!wr_cmd_done) begin
                dn_cmd_addr  = dn_base_addr + {{(DN_ADDR_WIDTH-1){1'b0}}, 1'b1};
                dn_cmd_valid = 1'b1;
                dn_cmd_we    = 1'b1;
            end
            if (!wr_data_done) begin
                dn_wdata_data  = up_wdata_q[31:16];
                dn_wdata_valid = 1'b1;
                dn_wdata_we    = up_wmask_q[3:2];
            end
        end

        ST_RD_LO_CMD: begin
            dn_cmd_addr  = dn_base_addr;
            dn_cmd_valid = 1'b1;
            dn_cmd_we    = 1'b0;
        end

        ST_RD_HI_CMD: begin
            dn_cmd_addr  = dn_base_addr + {{(DN_ADDR_WIDTH-1){1'b0}}, 1'b1};
            dn_cmd_valid = 1'b1;
            dn_cmd_we    = 1'b0;
        end

        default: begin
        end
    endcase
end

always @(posedge clk) begin
    if (rst) begin
        state <= ST_IDLE;
        up_addr_q <= {UP_ADDR_WIDTH{1'b0}};
        up_wdata_q <= 32'd0;
        up_wmask_q <= 4'd0;
        rd_lo_q <= 16'd0;
        wr_cmd_done <= 1'b0;
        wr_data_done <= 1'b0;
        up_rdata_data <= 32'd0;
        up_rdata_valid <= 1'b0;
        dbg_dn_cmd_count <= 32'd0;
        dbg_dn_wdata_count <= 32'd0;
        dbg_dn_rdata_count <= 32'd0;
        dbg_dn_cmd_valid_count <= 32'd0;
        dbg_dn_wdata_valid_count <= 32'd0;
        dbg_dn_wdata_ready_count <= 32'd0;
        dbg_state <= ST_IDLE;
    end else begin
        dbg_state <= state;

        if (dn_cmd_valid) begin
            dbg_dn_cmd_valid_count <= dbg_dn_cmd_valid_count + 1'b1;
        end
        if (dn_wdata_valid) begin
            dbg_dn_wdata_valid_count <= dbg_dn_wdata_valid_count + 1'b1;
        end
        if (dn_wdata_ready) begin
            dbg_dn_wdata_ready_count <= dbg_dn_wdata_ready_count + 1'b1;
        end
        if (dn_cmd_fire) begin
            dbg_dn_cmd_count <= dbg_dn_cmd_count + 1'b1;
        end
        if (dn_wdata_fire) begin
            dbg_dn_wdata_count <= dbg_dn_wdata_count + 1'b1;
        end
        if (dn_rdata_fire) begin
            dbg_dn_rdata_count <= dbg_dn_rdata_count + 1'b1;
        end

        case (state)
            ST_IDLE: begin
                if (up_cmd_valid) begin
                    up_addr_q <= up_cmd_addr;
                    if (up_cmd_we) begin
                        state <= ST_WAIT_WDATA;
                    end else begin
                        state <= ST_RD_LO_CMD;
                    end
                end
            end

            ST_WAIT_WDATA: begin
                if (up_wdata_valid) begin
                    up_wdata_q <= up_wdata_data;
                    up_wmask_q <= up_wdata_we;
                    wr_cmd_done <= 1'b0;
                    wr_data_done <= 1'b0;
                    state <= ST_WR_LO;
                end
            end

            ST_WR_LO: begin
                if (dn_cmd_fire) begin
                    wr_cmd_done <= 1'b1;
                end
                if (dn_wdata_fire) begin
                    wr_data_done <= 1'b1;
                end
                if ((wr_cmd_done || dn_cmd_fire) && (wr_data_done || dn_wdata_fire)) begin
                    wr_cmd_done <= 1'b0;
                    wr_data_done <= 1'b0;
                    state <= ST_WR_HI;
                end
            end

            ST_WR_HI: begin
                if (dn_cmd_fire) begin
                    wr_cmd_done <= 1'b1;
                end
                if (dn_wdata_fire) begin
                    wr_data_done <= 1'b1;
                end
                if ((wr_cmd_done || dn_cmd_fire) && (wr_data_done || dn_wdata_fire)) begin
                    wr_cmd_done <= 1'b0;
                    wr_data_done <= 1'b0;
                    state <= ST_IDLE;
                end
            end

            ST_RD_LO_CMD: begin
                if (dn_cmd_fire) begin
                    state <= ST_RD_LO_WAIT;
                end
            end

            ST_RD_LO_WAIT: begin
                if (dn_rdata_valid) begin
                    rd_lo_q <= dn_rdata_data;
                    state <= ST_RD_HI_CMD;
                end
            end

            ST_RD_HI_CMD: begin
                if (dn_cmd_fire) begin
                    state <= ST_RD_HI_WAIT;
                end
            end

            ST_RD_HI_WAIT: begin
                if (dn_rdata_valid) begin
                    up_rdata_data <= {dn_rdata_data, rd_lo_q};
                    up_rdata_valid <= 1'b1;
                    state <= ST_RD_RESP;
                end
            end

            ST_RD_RESP: begin
                if (up_rdata_valid && up_rdata_ready) begin
                    up_rdata_valid <= 1'b0;
                    state <= ST_IDLE;
                end
            end

            default: begin
                state <= ST_IDLE;
            end
        endcase
    end
end

endmodule

`default_nettype wire
