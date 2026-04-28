`default_nettype none

module sdram_native_controller #(
    parameter integer ADDR_WIDTH = 24,
    parameter integer DATA_WIDTH = 16
) (
    input  wire                   clk,
    input  wire                   rst,

    output wire                   init_done,
    output wire                   init_error,
    output wire                   user_clk,
    output wire                   user_rst,

    input  wire [ADDR_WIDTH-1:0]  user_cmd_addr,
    output wire                   user_cmd_ready,
    input  wire                   user_cmd_valid,
    input  wire                   user_cmd_we,

    output reg  [DATA_WIDTH-1:0]  user_rdata_data,
    input  wire                   user_rdata_ready,
    output reg                    user_rdata_valid,

    input  wire [DATA_WIDTH-1:0]  user_wdata_data,
    output wire                   user_wdata_ready,
    input  wire                   user_wdata_valid,
    input  wire [DATA_WIDTH/8-1:0] user_wdata_we,

    output wire                   sdram_clk,
    output reg                    sdram_cke,
    output reg                    sdram_csn,
    output reg                    sdram_wen,
    output reg                    sdram_rasn,
    output reg                    sdram_casn,
    output reg  [12:0]            sdram_a,
    output reg  [1:0]             sdram_ba,
    output reg  [1:0]             sdram_dqm,
    inout  wire [15:0]            sdram_d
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
localparam integer TWR_TRP_CYCLES   = 4;
localparam integer READ_SAMPLE_WAIT = 3;
localparam integer READ_RECOVERY    = 2;
localparam integer REFRESH_PERIOD   = 390;

localparam [4:0] ST_INIT_WAIT    = 5'd0;
localparam [4:0] ST_INIT_PRE     = 5'd1;
localparam [4:0] ST_INIT_REF1    = 5'd2;
localparam [4:0] ST_INIT_REF2    = 5'd3;
localparam [4:0] ST_INIT_MRS     = 5'd4;
localparam [4:0] ST_IDLE         = 5'd5;
localparam [4:0] ST_REFRESH      = 5'd6;
localparam [4:0] ST_ACT          = 5'd7;
localparam [4:0] ST_ACT_WAIT     = 5'd8;
localparam [4:0] ST_WRITE        = 5'd9;
localparam [4:0] ST_READ         = 5'd10;
localparam [4:0] ST_READ_WAIT    = 5'd11;
localparam [4:0] ST_READ_RETURN  = 5'd12;
localparam [4:0] ST_COOLDOWN     = 5'd13;

reg [4:0] state = ST_INIT_WAIT;
reg [15:0] wait_count = 16'd0;
reg [15:0] refresh_count = REFRESH_PERIOD[15:0];
reg [ADDR_WIDTH-1:0] op_addr = {ADDR_WIDTH{1'b0}};
reg [DATA_WIDTH-1:0] op_wdata = {DATA_WIDTH{1'b0}};
reg op_we = 1'b0;
reg [15:0] dq_out = 16'h0000;
reg dq_oe = 1'b0;

wire idle_ready = (state == ST_IDLE) && (refresh_count != 16'd0);

assign init_done = (state >= ST_IDLE);
assign init_error = 1'b0;
assign user_clk = clk;
assign user_rst = rst | ~init_done;
assign user_cmd_ready = idle_ready && user_cmd_valid && (!user_cmd_we || user_wdata_valid);
assign user_wdata_ready = idle_ready && user_cmd_valid && user_cmd_we && user_wdata_valid;
assign sdram_d = dq_oe ? dq_out : 16'hzzzz;

ODDRX1F u_sdram_clk_ddr (
    .D0   (1'b0),
    .D1   (1'b1),
    .SCLK (clk),
    .RST  (1'b0),
    .Q    (sdram_clk)
);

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
        state            <= ST_INIT_WAIT;
        wait_count       <= 16'd0;
        refresh_count    <= REFRESH_PERIOD[15:0];
        op_addr          <= {ADDR_WIDTH{1'b0}};
        op_wdata         <= {DATA_WIDTH{1'b0}};
        op_we            <= 1'b0;
        dq_out           <= 16'h0000;
        dq_oe            <= 1'b0;
        user_rdata_data  <= {DATA_WIDTH{1'b0}};
        user_rdata_valid <= 1'b0;
        sdram_cke        <= 1'b0;
        sdram_csn        <= 1'b0;
        sdram_wen        <= 1'b1;
        sdram_rasn       <= 1'b1;
        sdram_casn       <= 1'b1;
        sdram_a          <= 13'h0000;
        sdram_ba         <= 2'b00;
        sdram_dqm        <= 2'b00;
    end else begin
        dq_oe      <= 1'b0;
        sdram_cke  <= 1'b1;
        sdram_a    <= 13'h0000;
        sdram_ba   <= 2'b00;
        sdram_dqm  <= 2'b00;
        issue_cmd(CMD_NOP);

        if (init_done && refresh_count != 16'd0) begin
            refresh_count <= refresh_count - 1'b1;
        end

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
                    issue_cmd(CMD_MRS);
                    wait_count <= TMRD_CYCLES[15:0];
                end else if (wait_count == 16'd1) begin
                    wait_count    <= 16'd0;
                    refresh_count <= REFRESH_PERIOD[15:0];
                    state         <= ST_IDLE;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_IDLE: begin
                user_rdata_valid <= 1'b0;
                if (refresh_count == 16'd0) begin
                    state <= ST_REFRESH;
                end else if (user_cmd_ready && user_cmd_valid) begin
                    op_addr  <= user_cmd_addr;
                    op_we    <= user_cmd_we;
                    op_wdata <= user_wdata_data;
                    state    <= ST_ACT;
                end
            end

            ST_REFRESH: begin
                if (wait_count == 16'd0) begin
                    issue_cmd(CMD_REF);
                    wait_count <= TRFC_CYCLES[15:0];
                end else if (wait_count == 16'd1) begin
                    wait_count    <= 16'd0;
                    refresh_count <= REFRESH_PERIOD[15:0];
                    state         <= ST_IDLE;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_ACT: begin
                sdram_a    <= op_addr[21:9];
                sdram_ba   <= op_addr[23:22];
                issue_cmd(CMD_ACT);
                wait_count <= TRCD_CYCLES[15:0];
                state      <= ST_ACT_WAIT;
            end

            ST_ACT_WAIT: begin
                if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    state      <= op_we ? ST_WRITE : ST_READ;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_WRITE: begin
                sdram_a[8:0]  <= op_addr[8:0];
                sdram_a[10]   <= 1'b1;
                sdram_ba      <= op_addr[23:22];
                sdram_dqm     <= ~user_wdata_we;
                dq_out        <= op_wdata;
                dq_oe         <= 1'b1;
                issue_cmd(CMD_WR);
                wait_count    <= TWR_TRP_CYCLES[15:0];
                state         <= ST_COOLDOWN;
            end

            ST_READ: begin
                sdram_a[8:0] <= op_addr[8:0];
                sdram_a[10]  <= 1'b1;
                sdram_ba     <= op_addr[23:22];
                issue_cmd(CMD_RD);
                wait_count   <= READ_SAMPLE_WAIT[15:0];
                state        <= ST_READ_WAIT;
            end

            ST_READ_WAIT: begin
                if (wait_count == 16'd1) begin
                    user_rdata_data  <= sdram_d;
                    user_rdata_valid <= 1'b1;
                    wait_count       <= READ_RECOVERY[15:0];
                    state            <= ST_READ_RETURN;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end

            ST_READ_RETURN: begin
                if (user_rdata_ready) begin
                    user_rdata_valid <= 1'b0;
                    state            <= ST_COOLDOWN;
                end
            end

            default: begin
                if (wait_count == 16'd1) begin
                    wait_count <= 16'd0;
                    state      <= ST_IDLE;
                end else begin
                    wait_count <= wait_count - 1'b1;
                end
            end
        endcase
    end
end

endmodule

`default_nettype wire
