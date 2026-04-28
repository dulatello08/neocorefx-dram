`default_nettype none

module litedram_native_wrapper #(
    parameter integer ADDR_WIDTH = 24,
    parameter integer USER_DATA_WIDTH = 16,
    parameter integer INIT_WAIT_CYCLES = 12000,
    parameter integer INIT_TRP_CYCLES = 2,
    parameter integer INIT_TRC_CYCLES = 5,
    parameter integer INIT_TMRD_CYCLES = 2,
    parameter integer SDRAM_CLK_INVERT = 1
) (
    input  wire                              clk,
    input  wire                              rst,

    output wire                              init_done,
    output wire                              init_error,
    output wire [15:0]                       init_debug_read,
    output wire [15:0]                       init_debug_flags,
    output wire                              phy_init_done,
    output wire                              user_clk,
    output wire                              user_rst,

    input  wire [ADDR_WIDTH-1:0]             user_cmd_addr,
    output wire                              user_cmd_ready,
    input  wire                              user_cmd_valid,
    input  wire                              user_cmd_we,

    output wire [USER_DATA_WIDTH-1:0]        user_rdata_data,
    input  wire                              user_rdata_ready,
    output wire                              user_rdata_valid,

    input  wire [USER_DATA_WIDTH-1:0]        user_wdata_data,
    output wire                              user_wdata_ready,
    input  wire                              user_wdata_valid,
    input  wire [USER_DATA_WIDTH/8-1:0]      user_wdata_we,

    output wire                              sdram_clk,
    output wire                              sdram_cke,
    output wire                              sdram_csn,
    output wire                              sdram_wen,
    output wire                              sdram_rasn,
    output wire                              sdram_casn,
    output wire [12:0]                       sdram_a,
    output wire [1:0]                        sdram_ba,
    output wire [1:0]                        sdram_dqm,
    inout  wire [15:0]                       sdram_d,

    output wire [15:0]                       debug_dfi_cmd_addr,
    output wire [3:0]                        debug_dfi_cmd_ctrl,
    output wire [15:0]                       debug_dfi_rddata,
    output wire                              debug_dfi_rddata_valid,
    output wire                              debug_dfi_rddata_en
);

localparam integer USER_MASK_WIDTH = USER_DATA_WIDTH/8;

wire [ADDR_WIDTH-1:0]        core_cmd_addr;
wire                         core_cmd_ready;
wire                         core_cmd_valid;
wire                         core_cmd_we;
wire [USER_DATA_WIDTH-1:0]   core_rdata_data;
wire                         core_rdata_ready;
wire                         core_rdata_valid;
wire [USER_DATA_WIDTH-1:0]   core_wdata_data;
wire                         core_wdata_ready;
wire                         core_wdata_valid;
wire [USER_MASK_WIDTH-1:0]   core_wdata_we;

wire                         wb_ctrl_ack;
wire [31:0]                  wb_ctrl_dat_r;
wire                         wb_ctrl_err;
wire [29:0]                  wb_ctrl_adr;
wire [1:0]                   wb_ctrl_bte;
wire [2:0]                   wb_ctrl_cti;
wire                         wb_ctrl_cyc;
wire [31:0]                  wb_ctrl_dat_w;
wire [3:0]                   wb_ctrl_sel;
wire                         wb_ctrl_stb;
wire                         wb_ctrl_we;

wire                         core_sdram_cke;
wire                         core_sdram_csn;
wire                         core_sdram_wen;
wire                         core_sdram_rasn;
wire                         core_sdram_casn;
wire [12:0]                  core_sdram_a;
wire [1:0]                   core_sdram_ba;
wire [1:0]                   core_sdram_dqm;
wire                         core_user_rst;
wire                         core_init_error;
wire                         csr_init_done;
wire                         csr_init_error;




localparam [3:0]
    INIT_PWRUP    = 4'd0,
    INIT_PRE      = 4'd1,
    INIT_PRE_WAIT = 4'd2,
    INIT_REF1     = 4'd3,
    INIT_REF1_WAIT= 4'd4,
    INIT_REF2     = 4'd5,
    INIT_REF2_WAIT= 4'd6,
    INIT_MRS      = 4'd7,
    INIT_MRS_WAIT = 4'd8,
    INIT_DONE     = 4'd9;

reg [3:0]  init_state = INIT_PWRUP;
reg [15:0] init_count = 16'd0;
reg        init_active = 1'b1;
reg        init_cke = 1'b0;
reg        init_csn = 1'b1;
reg        init_wen = 1'b1;
reg        init_rasn = 1'b1;
reg        init_casn = 1'b1;
reg [12:0] init_a = 13'd0;
reg [1:0]  init_ba = 2'd0;
reg [1:0]  init_dqm = 2'b00;

assign phy_init_done = csr_init_done;
assign user_rst = core_user_rst | ~csr_init_done;
assign init_error = core_init_error | csr_init_error;
assign init_debug_flags = {14'd0, core_init_error, csr_init_error};

litedram_csr_init #(
    .CAS_LATENCY(2)
) u_csr_init (
    .clk     (clk),
    .rst     (rst),
    .done    (csr_init_done),
    .error   (csr_init_error),
    .debug_read_data(init_debug_read),
    .wb_adr  (wb_ctrl_adr),
    .wb_bte  (wb_ctrl_bte),
    .wb_cti  (wb_ctrl_cti),
    .wb_cyc  (wb_ctrl_cyc),
    .wb_dat_w(wb_ctrl_dat_w),
    .wb_sel  (wb_ctrl_sel),
    .wb_stb  (wb_ctrl_stb),
    .wb_we   (wb_ctrl_we),
    .wb_ack  (wb_ctrl_ack),
    .wb_dat_r(wb_ctrl_dat_r),
    .wb_err  (wb_ctrl_err)
);

always @(posedge clk) begin
    if (rst) begin
        init_state  <= INIT_PWRUP;
        init_count  <= 16'd0;
        init_active <= 1'b1;
        init_cke    <= 1'b0;
        init_csn    <= 1'b1;
        init_wen    <= 1'b1;
        init_rasn   <= 1'b1;
        init_casn   <= 1'b1;
        init_a      <= 13'd0;
        init_ba     <= 2'd0;
        init_dqm    <= 2'b00;
    end else begin
        init_cke  <= 1'b1;
        init_csn  <= 1'b0;
        init_wen  <= 1'b1;
        init_rasn <= 1'b1;
        init_casn <= 1'b1;
        init_a    <= 13'd0;
        init_ba   <= 2'd0;
        init_dqm  <= 2'b00;

        case (init_state)
            INIT_PWRUP: begin
                if (init_count == INIT_WAIT_CYCLES[15:0]) begin
                    init_count <= 16'd0;
                    init_state <= INIT_PRE;
                end else begin
                    init_count <= init_count + 1'b1;
                end
            end

            INIT_PRE: begin
                init_rasn  <= 1'b0;
                init_wen   <= 1'b0;
                init_a     <= 13'h400;
                init_state <= INIT_PRE_WAIT;
            end

            INIT_PRE_WAIT: begin
                if (init_count == (INIT_TRP_CYCLES - 1)) begin
                    init_count <= 16'd0;
                    init_state <= INIT_REF1;
                end else begin
                    init_count <= init_count + 1'b1;
                end
            end

            INIT_REF1: begin
                init_rasn  <= 1'b0;
                init_casn  <= 1'b0;
                init_state <= INIT_REF1_WAIT;
            end

            INIT_REF1_WAIT: begin
                if (init_count == (INIT_TRC_CYCLES - 1)) begin
                    init_count <= 16'd0;
                    init_state <= INIT_REF2;
                end else begin
                    init_count <= init_count + 1'b1;
                end
            end

            INIT_REF2: begin
                init_rasn  <= 1'b0;
                init_casn  <= 1'b0;
                init_state <= INIT_REF2_WAIT;
            end

            INIT_REF2_WAIT: begin
                if (init_count == (INIT_TRC_CYCLES - 1)) begin
                    init_count <= 16'd0;
                    init_state <= INIT_MRS;
                end else begin
                    init_count <= init_count + 1'b1;
                end
            end

            INIT_MRS: begin
                init_rasn  <= 1'b0;
                init_casn  <= 1'b0;
                init_wen   <= 1'b0;
                init_a     <= 13'h020;
                init_state <= INIT_MRS_WAIT;
            end

            INIT_MRS_WAIT: begin
                if (init_count == (INIT_TMRD_CYCLES - 1)) begin
                    init_count  <= 16'd0;
                    init_state  <= INIT_DONE;
                    init_active <= 1'b0;
                end else begin
                    init_count <= init_count + 1'b1;
                end
            end

            default: begin
                init_active <= 1'b0;
                init_state  <= INIT_DONE;
            end
        endcase
    end
end

litedram_core u_litedram (
    .clk                   (clk),
    .rst                   (rst),
    .init_done             (init_done),
    .init_error            (core_init_error),

    .sdram_a               (core_sdram_a),
    .sdram_ba              (core_sdram_ba),
    .sdram_cas_n           (core_sdram_casn),
    .sdram_cke             (core_sdram_cke),
    .sdram_cs_n            (core_sdram_csn),
    .sdram_dm              (core_sdram_dqm),
    .sdram_dq              (sdram_d),
    .sdram_ras_n           (core_sdram_rasn),
    .sdram_we_n            (core_sdram_wen),
    .dbg_dfi_cmd_addr      (debug_dfi_cmd_addr),
    .dbg_dfi_cmd_ctrl      (debug_dfi_cmd_ctrl),
    .dbg_dfi_rddata        (debug_dfi_rddata),
    .dbg_dfi_rddata_valid  (debug_dfi_rddata_valid),
    .dbg_dfi_rddata_en     (debug_dfi_rddata_en),

    .user_clk              (user_clk),
    .user_rst              (core_user_rst),
    .user_port_0_cmd_addr  (core_cmd_addr),
    .user_port_0_cmd_ready (core_cmd_ready),
    .user_port_0_cmd_valid (core_cmd_valid),
    .user_port_0_cmd_we    (core_cmd_we),
    .user_port_0_rdata_data(core_rdata_data),
    .user_port_0_rdata_ready(core_rdata_ready),
    .user_port_0_rdata_valid(core_rdata_valid),
    .user_port_0_wdata_data(core_wdata_data),
    .user_port_0_wdata_ready(core_wdata_ready),
    .user_port_0_wdata_valid(core_wdata_valid),
    .user_port_0_wdata_we  (core_wdata_we),

    .wb_ctrl_adr           (wb_ctrl_adr),
    .wb_ctrl_bte           (wb_ctrl_bte),
    .wb_ctrl_cti           (wb_ctrl_cti),
    .wb_ctrl_cyc           (wb_ctrl_cyc),
    .wb_ctrl_dat_w         (wb_ctrl_dat_w),
    .wb_ctrl_sel           (wb_ctrl_sel),
    .wb_ctrl_stb           (wb_ctrl_stb),
    .wb_ctrl_we            (wb_ctrl_we),
    .wb_ctrl_ack           (wb_ctrl_ack),
    .wb_ctrl_dat_r         (wb_ctrl_dat_r),
    .wb_ctrl_err           (wb_ctrl_err)
);

// Direct connections — no buffering.  The test master serializes all
// operations, so there's no need for pipeline registers between the user
// port and the core.  Any buffering adds timing complexity that can cause
// races with the core's internal wdata gating.
assign core_cmd_valid  = user_cmd_valid;
assign user_cmd_ready  = core_cmd_ready;
assign core_cmd_we     = user_cmd_we;
assign core_cmd_addr   = user_cmd_addr;

assign core_wdata_valid = user_wdata_valid;
assign user_wdata_ready = core_wdata_ready;
assign core_wdata_we    = user_wdata_we;
assign core_wdata_data  = user_wdata_data;

assign user_rdata_valid = core_rdata_valid;
assign core_rdata_ready = user_rdata_ready;
assign user_rdata_data  = core_rdata_data;

// Use an ODDR for the SDR clock output, inverted so SDRAM samples command/data
// half a cycle after LiteDRAM's sys_clk-registered outputs update.
ODDRX1F u_sdram_clk_ddr (
    .D0   (SDRAM_CLK_INVERT ? 1'b0 : 1'b1),
    .D1   (SDRAM_CLK_INVERT ? 1'b1 : 1'b0),
    .SCLK (clk),
    .RST  (1'b0),
    .Q    (sdram_clk)
);

assign sdram_cke  = core_sdram_cke;
assign sdram_csn  = core_sdram_csn;
assign sdram_wen  = core_sdram_wen;
assign sdram_rasn = core_sdram_rasn;
assign sdram_casn = core_sdram_casn;
assign sdram_a    = core_sdram_a;
assign sdram_ba   = core_sdram_ba;
assign sdram_dqm  = core_sdram_dqm;

endmodule

`default_nettype wire
