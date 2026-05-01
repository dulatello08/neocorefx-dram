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

localparam [3:0] ST_IDLE        = 4'd0;
localparam [3:0] ST_WAIT_WDATA  = 4'd1;
localparam [3:0] ST_WR_LO_CMD   = 4'd2;
localparam [3:0] ST_WR_LO_DATA  = 4'd3;
localparam [3:0] ST_WR_HI_CMD   = 4'd4;
localparam [3:0] ST_WR_HI_DATA  = 4'd5;
localparam [3:0] ST_RD_LO_CMD   = 4'd6;
localparam [3:0] ST_RD_LO_WAIT  = 4'd7;
localparam [3:0] ST_RD_HI_CMD   = 4'd8;
localparam [3:0] ST_RD_HI_WAIT  = 4'd9;
localparam [3:0] ST_RD_RESP     = 4'd10;

reg [3:0] state = ST_IDLE;

reg [UP_ADDR_WIDTH-1:0] up_addr_q = {UP_ADDR_WIDTH{1'b0}};
reg [31:0] up_wdata_q = 32'd0;
reg [3:0] up_wmask_q = 4'd0;
reg [15:0] rd_lo_q = 16'd0;
reg [15:0] rd_hi_q = 16'd0;

wire [DN_ADDR_WIDTH-1:0] dn_base_addr = {{(DN_ADDR_WIDTH-UP_ADDR_WIDTH){1'b0}}, up_addr_q, 1'b0};

assign up_cmd_ready = (state == ST_IDLE);
assign up_wdata_ready = (state == ST_WAIT_WDATA);
assign dn_rdata_ready = 1'b1;

always @(posedge clk) begin
    if (rst) begin
        state <= ST_IDLE;
        up_addr_q <= {UP_ADDR_WIDTH{1'b0}};
        up_wdata_q <= 32'd0;
        up_wmask_q <= 4'd0;
        rd_lo_q <= 16'd0;
        rd_hi_q <= 16'd0;
        up_rdata_data <= 32'd0;
        up_rdata_valid <= 1'b0;
        dn_cmd_addr <= {DN_ADDR_WIDTH{1'b0}};
        dn_cmd_valid <= 1'b0;
        dn_cmd_we <= 1'b0;
        dn_wdata_data <= 16'd0;
        dn_wdata_valid <= 1'b0;
        dn_wdata_we <= 2'b00;
    end else begin
        // Default strobes low unless asserted by current state.
        dn_cmd_valid <= 1'b0;
        dn_wdata_valid <= 1'b0;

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
                    state <= ST_WR_LO_CMD;
                end
            end

            ST_WR_LO_CMD: begin
                dn_cmd_we <= 1'b1;
                dn_cmd_addr <= dn_base_addr;
                dn_cmd_valid <= 1'b1;
                if (dn_cmd_ready) begin
                    state <= ST_WR_LO_DATA;
                end
            end

            ST_WR_LO_DATA: begin
                dn_wdata_data <= up_wdata_q[15:0];
                dn_wdata_we <= up_wmask_q[1:0];
                dn_wdata_valid <= 1'b1;
                if (dn_wdata_ready) begin
                    state <= ST_WR_HI_CMD;
                end
            end

            ST_WR_HI_CMD: begin
                dn_cmd_we <= 1'b1;
                dn_cmd_addr <= dn_base_addr + {{(DN_ADDR_WIDTH-1){1'b0}}, 1'b1};
                dn_cmd_valid <= 1'b1;
                if (dn_cmd_ready) begin
                    state <= ST_WR_HI_DATA;
                end
            end

            ST_WR_HI_DATA: begin
                dn_wdata_data <= up_wdata_q[31:16];
                dn_wdata_we <= up_wmask_q[3:2];
                dn_wdata_valid <= 1'b1;
                if (dn_wdata_ready) begin
                    state <= ST_IDLE;
                end
            end

            ST_RD_LO_CMD: begin
                dn_cmd_we <= 1'b0;
                dn_cmd_addr <= dn_base_addr;
                dn_cmd_valid <= 1'b1;
                if (dn_cmd_ready) begin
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
                dn_cmd_we <= 1'b0;
                dn_cmd_addr <= dn_base_addr + {{(DN_ADDR_WIDTH-1){1'b0}}, 1'b1};
                dn_cmd_valid <= 1'b1;
                if (dn_cmd_ready) begin
                    state <= ST_RD_HI_WAIT;
                end
            end

            ST_RD_HI_WAIT: begin
                if (dn_rdata_valid) begin
                    rd_hi_q <= dn_rdata_data;
                    up_rdata_data <= {dn_rdata_data, rd_lo_q};
                    up_rdata_valid <= 1'b1;
                    state <= ST_RD_RESP;
                end
            end

            ST_RD_RESP: begin
                if (up_rdata_ready) begin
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
