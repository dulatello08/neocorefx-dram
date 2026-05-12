`default_nettype none

module sdram_native_controller #(
    parameter integer ADDR_WIDTH = 24,
    parameter integer CAS_LATENCY = 3,
    parameter integer SDRAM_CLK_INVERT = 1,
    parameter integer POWERUP_CYCLES = 20000,
    parameter integer REFRESH_INTERVAL_CYCLES = 180,
    parameter integer T_RP_CYCLES = 2,
    parameter integer T_RCD_CYCLES = 2,
    parameter integer T_RFC_CYCLES = 4,
    parameter integer T_MRD_CYCLES = 200,
    parameter integer T_WR_CYCLES = 3
) (
    input  wire                         clk,
    input  wire                         rst,

    output reg                          init_done,
    output wire                         init_error,

    input  wire [ADDR_WIDTH-1:0]        cmd_addr,
    output wire                         cmd_ready,
    input  wire                         cmd_valid,
    input  wire                         cmd_we,

    output reg  [15:0]                  rdata_data,
    input  wire                         rdata_ready,
    output reg                          rdata_valid,

    input  wire [15:0]                  wdata_data,
    output wire                         wdata_ready,
    input  wire                         wdata_valid,
    input  wire [1:0]                   wdata_we,

    output wire                         sdram_clk,
    output reg                          sdram_cke,
    output reg                          sdram_csn,
    output reg                          sdram_wen,
    output reg                          sdram_rasn,
    output reg                          sdram_casn,
    output reg  [12:0]                  sdram_a,
    output reg  [1:0]                   sdram_ba,
    output reg  [1:0]                   sdram_dqm,
    inout  wire [15:0]                  sdram_d
);

`ifdef SDRAM_READ_LATENCY
localparam integer READ_LATENCY_CYCLES = `SDRAM_READ_LATENCY;
`else
localparam integer READ_LATENCY_CYCLES = CAS_LATENCY + 1;
`endif

localparam [5:0]
    ST_INIT_WAIT      = 6'd0,
    ST_INIT_PRE1      = 6'd1,
    ST_INIT_WAIT_PRE1 = 6'd2,
    ST_INIT_MRS_RST   = 6'd3,
    ST_INIT_WAIT_MRSR = 6'd4,
    ST_INIT_PRE2      = 6'd5,
    ST_INIT_WAIT_PRE2 = 6'd6,
    ST_INIT_REF1      = 6'd7,
    ST_INIT_WAIT_REF1 = 6'd8,
    ST_INIT_REF2      = 6'd9,
    ST_INIT_WAIT_REF2 = 6'd10,
    ST_INIT_MRS       = 6'd11,
    ST_INIT_WAIT_MRS  = 6'd12,
    ST_IDLE           = 6'd13,
    ST_WAIT_WDATA     = 6'd14,
    ST_REFRESH_PRE    = 6'd15,
    ST_REFRESH_WAIT_P = 6'd16,
    ST_REFRESH_CMD    = 6'd17,
    ST_REFRESH_WAIT   = 6'd18,
    ST_ACTIVATE       = 6'd19,
    ST_WAIT_RCD       = 6'd20,
    ST_WRITE          = 6'd21,
    ST_WRITE_WAIT     = 6'd22,
    ST_READ           = 6'd23,
    ST_READ_WAIT      = 6'd24,
    ST_READ_RESP      = 6'd25,
    ST_PRECHARGE      = 6'd26,
    ST_WAIT_RP        = 6'd27;

reg [5:0] state = ST_INIT_WAIT;
reg [31:0] delay_count = 32'd0;
reg [31:0] refresh_count = 32'd0;
reg refresh_pending = 1'b0;

reg [ADDR_WIDTH-1:0] op_addr = {ADDR_WIDTH{1'b0}};
reg op_we = 1'b0;
reg [15:0] op_wdata = 16'd0;
reg [1:0] op_wmask = 2'b00;

reg [23:0] op_addr_full = 24'd0;
reg [12:0] op_row = 13'd0;
reg [8:0] op_col = 9'd0;
reg [1:0] op_bank = 2'd0;

reg [15:0] dq_out = 16'd0;
reg dq_oe = 1'b0;

wire [15:0] dq_in = sdram_d;
assign sdram_d = dq_oe ? dq_out : 16'hzzzz;

wire idle_for_request = init_done && (state == ST_IDLE) && !refresh_pending && !rdata_valid;
assign cmd_ready = idle_for_request;
assign wdata_ready = (init_done && (state == ST_WAIT_WDATA)) ||
                     (idle_for_request && cmd_valid && cmd_we);
assign init_error = 1'b0;

wire cmd_fire = cmd_valid && cmd_ready;
wire wdata_fire = wdata_valid && wdata_ready;

function [23:0] extend_addr;
    input [ADDR_WIDTH-1:0] addr;
    integer i;
    begin
        extend_addr = 24'd0;
        for (i = 0; i < ADDR_WIDTH; i = i + 1) begin
            if (i < 24) begin
                extend_addr[i] = addr[i];
            end
        end
    end
endfunction

function [8:0] addr_col;
    input [ADDR_WIDTH-1:0] addr;
    reg [23:0] full;
    begin
        full = extend_addr(addr);
        addr_col = full[8:0];
    end
endfunction

function [12:0] addr_row;
    input [ADDR_WIDTH-1:0] addr;
    reg [23:0] full;
    begin
        full = extend_addr(addr);
        addr_row = full[21:9];
    end
endfunction

function [1:0] addr_bank;
    input [ADDR_WIDTH-1:0] addr;
    reg [23:0] full;
    begin
        full = extend_addr(addr);
        addr_bank = full[23:22];
    end
endfunction

function [12:0] mode_register;
    input [2:0] cas;
    begin
        mode_register = {6'd0, cas, 1'b0, 3'b000};
    end
endfunction

task cmd_nop;
    begin
        sdram_csn  <= 1'b0;
        sdram_rasn <= 1'b1;
        sdram_casn <= 1'b1;
        sdram_wen  <= 1'b1;
    end
endtask

task cmd_precharge_all;
    begin
        sdram_csn  <= 1'b0;
        sdram_rasn <= 1'b0;
        sdram_casn <= 1'b1;
        sdram_wen  <= 1'b0;
        sdram_a    <= 13'h0400;
        sdram_ba   <= 2'b00;
    end
endtask

task cmd_auto_refresh;
    begin
        sdram_csn  <= 1'b0;
        sdram_rasn <= 1'b0;
        sdram_casn <= 1'b0;
        sdram_wen  <= 1'b1;
        sdram_a    <= 13'd0;
        sdram_ba   <= 2'b00;
    end
endtask

task cmd_mrs;
    input [12:0] mode;
    begin
        sdram_csn  <= 1'b0;
        sdram_rasn <= 1'b0;
        sdram_casn <= 1'b0;
        sdram_wen  <= 1'b0;
        sdram_a    <= mode;
        sdram_ba   <= 2'b00;
    end
endtask

task cmd_activate;
    begin
        sdram_csn  <= 1'b0;
        sdram_rasn <= 1'b0;
        sdram_casn <= 1'b1;
        sdram_wen  <= 1'b1;
        sdram_a    <= op_row;
        sdram_ba   <= op_bank;
    end
endtask

task cmd_write;
    begin
        sdram_csn  <= 1'b0;
        sdram_rasn <= 1'b1;
        sdram_casn <= 1'b0;
        sdram_wen  <= 1'b0;
        sdram_a    <= {2'b00, 1'b0, op_col};
        sdram_ba   <= op_bank;
        sdram_dqm  <= ~op_wmask;
        dq_out     <= op_wdata;
        dq_oe      <= 1'b1;
    end
endtask

task cmd_read;
    begin
        sdram_csn  <= 1'b0;
        sdram_rasn <= 1'b1;
        sdram_casn <= 1'b0;
        sdram_wen  <= 1'b1;
        sdram_a    <= {2'b00, 1'b0, op_col};
        sdram_ba   <= op_bank;
        sdram_dqm  <= 2'b00;
    end
endtask

always @(posedge clk) begin
    if (rst) begin
        state <= ST_INIT_WAIT;
        delay_count <= POWERUP_CYCLES[31:0];
        refresh_count <= 32'd0;
        refresh_pending <= 1'b0;
        init_done <= 1'b0;
        rdata_data <= 16'd0;
        rdata_valid <= 1'b0;
        op_addr <= {ADDR_WIDTH{1'b0}};
        op_we <= 1'b0;
        op_wdata <= 16'd0;
        op_wmask <= 2'b00;
        op_addr_full <= 24'd0;
        op_row <= 13'd0;
        op_col <= 9'd0;
        op_bank <= 2'd0;
        dq_out <= 16'd0;
        dq_oe <= 1'b0;
        sdram_cke <= 1'b0;
        sdram_csn <= 1'b1;
        sdram_rasn <= 1'b1;
        sdram_casn <= 1'b1;
        sdram_wen <= 1'b1;
        sdram_a <= 13'd0;
        sdram_ba <= 2'b00;
        sdram_dqm <= 2'b00;
    end else begin
        sdram_cke <= 1'b1;
        sdram_a <= 13'd0;
        sdram_ba <= 2'b00;
        sdram_dqm <= 2'b00;
        dq_oe <= 1'b0;
        cmd_nop();

        if (init_done && !refresh_pending) begin
            if (refresh_count >= REFRESH_INTERVAL_CYCLES[31:0]) begin
                refresh_count <= 32'd0;
                refresh_pending <= 1'b1;
            end else begin
                refresh_count <= refresh_count + 1'b1;
            end
        end

        case (state)
            ST_INIT_WAIT: begin
                if (delay_count == 32'd0) begin
                    state <= ST_INIT_PRE1;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_INIT_PRE1: begin
                cmd_precharge_all();
                delay_count <= T_RP_CYCLES[31:0];
                state <= ST_INIT_WAIT_PRE1;
            end

            ST_INIT_WAIT_PRE1: begin
                if (delay_count == 32'd0) begin
                    state <= ST_INIT_MRS_RST;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_INIT_MRS_RST: begin
                cmd_mrs(mode_register(CAS_LATENCY[2:0]) | 13'h0100);
                delay_count <= T_MRD_CYCLES[31:0];
                state <= ST_INIT_WAIT_MRSR;
            end

            ST_INIT_WAIT_MRSR: begin
                if (delay_count == 32'd0) begin
                    state <= ST_INIT_PRE2;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_INIT_PRE2: begin
                cmd_precharge_all();
                delay_count <= T_RP_CYCLES[31:0];
                state <= ST_INIT_WAIT_PRE2;
            end

            ST_INIT_WAIT_PRE2: begin
                if (delay_count == 32'd0) begin
                    state <= ST_INIT_REF1;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_INIT_REF1: begin
                cmd_auto_refresh();
                delay_count <= T_RFC_CYCLES[31:0];
                state <= ST_INIT_WAIT_REF1;
            end

            ST_INIT_WAIT_REF1: begin
                if (delay_count == 32'd0) begin
                    state <= ST_INIT_REF2;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_INIT_REF2: begin
                cmd_auto_refresh();
                delay_count <= T_RFC_CYCLES[31:0];
                state <= ST_INIT_WAIT_REF2;
            end

            ST_INIT_WAIT_REF2: begin
                if (delay_count == 32'd0) begin
                    state <= ST_INIT_MRS;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_INIT_MRS: begin
                cmd_mrs(mode_register(CAS_LATENCY[2:0]));
                delay_count <= T_MRD_CYCLES[31:0];
                state <= ST_INIT_WAIT_MRS;
            end

            ST_INIT_WAIT_MRS: begin
                if (delay_count == 32'd0) begin
                    init_done <= 1'b1;
                    refresh_count <= 32'd0;
                    state <= ST_IDLE;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_IDLE: begin
                if (refresh_pending) begin
                    state <= ST_REFRESH_PRE;
                end else if (cmd_fire) begin
                    op_addr <= cmd_addr;
                    op_we <= cmd_we;
                    op_addr_full <= extend_addr(cmd_addr);
                    op_col <= addr_col(cmd_addr);
                    op_row <= addr_row(cmd_addr);
                    op_bank <= addr_bank(cmd_addr);
                    if (cmd_we) begin
                        if (wdata_fire) begin
                            op_wdata <= wdata_data;
                            op_wmask <= wdata_we;
                            state <= ST_ACTIVATE;
                        end else begin
                            state <= ST_WAIT_WDATA;
                        end
                    end else begin
                        state <= ST_ACTIVATE;
                    end
                end
            end

            ST_WAIT_WDATA: begin
                if (wdata_fire) begin
                    op_wdata <= wdata_data;
                    op_wmask <= wdata_we;
                    state <= ST_ACTIVATE;
                end
            end

            ST_REFRESH_PRE: begin
                cmd_precharge_all();
                delay_count <= T_RP_CYCLES[31:0];
                state <= ST_REFRESH_WAIT_P;
            end

            ST_REFRESH_WAIT_P: begin
                if (delay_count == 32'd0) begin
                    state <= ST_REFRESH_CMD;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_REFRESH_CMD: begin
                cmd_auto_refresh();
                delay_count <= T_RFC_CYCLES[31:0];
                state <= ST_REFRESH_WAIT;
            end

            ST_REFRESH_WAIT: begin
                if (delay_count == 32'd0) begin
                    refresh_pending <= 1'b0;
                    state <= ST_IDLE;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_ACTIVATE: begin
                cmd_activate();
                delay_count <= T_RCD_CYCLES[31:0];
                state <= ST_WAIT_RCD;
            end

            ST_WAIT_RCD: begin
                if (delay_count == 32'd0) begin
                    if (op_we) begin
                        state <= ST_WRITE;
                    end else begin
                        state <= ST_READ;
                    end
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_WRITE: begin
                cmd_write();
                delay_count <= T_WR_CYCLES[31:0];
                state <= ST_WRITE_WAIT;
            end

            ST_WRITE_WAIT: begin
                if (delay_count == 32'd0) begin
                    state <= ST_PRECHARGE;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_READ: begin
                cmd_read();
                delay_count <= (READ_LATENCY_CYCLES - 1);
                state <= ST_READ_WAIT;
            end

            ST_READ_WAIT: begin
                if (delay_count == 32'd0) begin
                    rdata_data <= dq_in;
                    rdata_valid <= 1'b1;
                    state <= ST_READ_RESP;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            ST_READ_RESP: begin
                if (rdata_valid && rdata_ready) begin
                    rdata_valid <= 1'b0;
                    state <= ST_PRECHARGE;
                end
            end

            ST_PRECHARGE: begin
                cmd_precharge_all();
                delay_count <= T_RP_CYCLES[31:0];
                state <= ST_WAIT_RP;
            end

            ST_WAIT_RP: begin
                if (delay_count == 32'd0) begin
                    state <= ST_IDLE;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end

            default: begin
                state <= ST_INIT_WAIT;
                init_done <= 1'b0;
                delay_count <= POWERUP_CYCLES[31:0];
            end
        endcase
    end
end

ODDRX1F u_sdram_clk_ddr (
    .D0   (SDRAM_CLK_INVERT ? 1'b0 : 1'b1),
    .D1   (SDRAM_CLK_INVERT ? 1'b1 : 1'b0),
    .SCLK (clk),
    .RST  (1'b0),
    .Q    (sdram_clk)
);

endmodule

`default_nettype wire
