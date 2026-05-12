`default_nettype none

module litedram_native_wrapper_clean #(
    parameter integer USER_ADDR_WIDTH = 23,
    parameter integer USER_DATA_WIDTH = 32,
    parameter integer CAS_LATENCY = 3,
    parameter integer SDRAM_CLK_INVERT = 1
) (
    input  wire                              clk,
    input  wire                              rst,

    output wire                              init_done,
    output wire                              init_error,
    output wire                              user_clk,
    output wire                              user_rst,

    input  wire [USER_ADDR_WIDTH-1:0]        user_cmd_addr,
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
    output wire [31:0]                       dbg_bridge_dn_cmd_count,
    output wire [31:0]                       dbg_bridge_dn_wdata_count,
    output wire [31:0]                       dbg_bridge_dn_rdata_count,
    output wire [31:0]                       dbg_bridge_dn_cmd_valid_count,
    output wire [31:0]                       dbg_bridge_dn_wdata_valid_count,
    output wire [31:0]                       dbg_bridge_dn_wdata_ready_count,
    output wire [3:0]                        dbg_bridge_state,
    output wire                              dbg_core_init_done,
    output wire                              dbg_core_cmd_ready,
    output wire                              dbg_core_wdata_ready,
    output wire [15:0]                       dbg_csr_read_data,
    output wire [15:0]                       dbg_csr_error_read_data,
    output wire [15:0]                       dbg_csr_error_expected,
    output wire [2:0]                        dbg_csr_error_bl_sel,
    output wire                              dbg_dfi_cs_n,
    output wire                              dbg_dfi_ras_n,
    output wire                              dbg_dfi_cas_n,
    output wire                              dbg_dfi_we_n,
    output wire                              dbg_dfi_cke,
    output wire                              dbg_dfi_wrdata_en,
    output wire                              dbg_dfi_rddata_en,
    output wire                              dbg_dfi_rddata_valid,
    output wire                              dbg_sdram_dq_oe,
    output wire [12:0]                       dbg_dfi_address,
    output wire [1:0]                        dbg_dfi_bank,
    output wire [15:0]                       dbg_dfi_wrdata,
    output wire [1:0]                        dbg_dfi_wrdata_mask,
    output wire [15:0]                       dbg_dfi_rddata,

    output wire                              sdram_clk,
    output wire                              sdram_cke,
    output wire                              sdram_csn,
    output wire                              sdram_wen,
    output wire                              sdram_rasn,
    output wire                              sdram_casn,
    output wire [12:0]                       sdram_a,
    output wire [1:0]                        sdram_ba,
    output wire [1:0]                        sdram_dqm,
    inout  wire [15:0]                       sdram_d
);

wire core_user_rst;
wire core_init_done;
wire core_init_error;
wire csr_init_done;
wire csr_init_error;
wire [15:0] csr_debug_read_data;
wire [15:0] csr_debug_error_read_data;
wire [15:0] csr_debug_error_expected;
wire [2:0]  csr_debug_error_bl_sel;
reg [31:0] native_cmd_count = 32'd0;
reg [31:0] native_wdata_count = 32'd0;
reg [31:0] native_rdata_count = 32'd0;
reg [31:0] native_cmd_valid_count = 32'd0;
reg [31:0] native_wdata_valid_count = 32'd0;
reg [31:0] native_wdata_ready_count = 32'd0;

wire wb_ctrl_ack;
wire [31:0] wb_ctrl_dat_r;
wire wb_ctrl_err;
wire [29:0] wb_ctrl_adr;
wire [1:0]  wb_ctrl_bte;
wire [2:0]  wb_ctrl_cti;
wire        wb_ctrl_cyc;
wire [31:0] wb_ctrl_dat_w;
wire [3:0]  wb_ctrl_sel;
wire        wb_ctrl_stb;
wire        wb_ctrl_we;

`ifdef CSR_DFI_BIST
localparam integer CSR_DFI_BIST_ENABLE = 1;
`else
localparam integer CSR_DFI_BIST_ENABLE = 0;
`endif
`ifdef CSR_DFI_BIST_COMPARE_SEL_OVERRIDE
localparam integer CSR_DFI_BIST_COMPARE_SEL_VALUE = `CSR_DFI_BIST_COMPARE_SEL_OVERRIDE;
`else
localparam integer CSR_DFI_BIST_COMPARE_SEL_VALUE = 7;
`endif
`ifdef CSR_DFI_BIST_READ_CYCLES_OVERRIDE
localparam integer CSR_DFI_BIST_READ_CYCLES_VALUE = `CSR_DFI_BIST_READ_CYCLES_OVERRIDE;
`else
localparam integer CSR_DFI_BIST_READ_CYCLES_VALUE = 16;
`endif

`ifdef USE_CUSTOM_SDRAM
assign csr_init_done = core_init_done;
assign csr_init_error = core_init_error;
assign core_user_rst = rst | ~core_init_done;
assign user_clk = clk;
assign dbg_csr_read_data = 16'd0;
assign dbg_csr_error_read_data = 16'd0;
assign dbg_csr_error_expected = 16'd0;
assign dbg_csr_error_bl_sel = 3'd0;
assign dbg_dfi_cs_n = 1'b1;
assign dbg_dfi_ras_n = 1'b1;
assign dbg_dfi_cas_n = 1'b1;
assign dbg_dfi_we_n = 1'b1;
assign dbg_dfi_cke = 1'b0;
assign dbg_dfi_wrdata_en = 1'b0;
assign dbg_dfi_rddata_en = 1'b0;
assign dbg_dfi_rddata_valid = 1'b0;
assign dbg_sdram_dq_oe = 1'b0;
assign dbg_dfi_address = 13'd0;
assign dbg_dfi_bank = 2'd0;
assign dbg_dfi_wrdata = 16'd0;
assign dbg_dfi_wrdata_mask = 2'd0;
assign dbg_dfi_rddata = 16'd0;

localparam integer CUSTOM_DN_ADDR_WIDTH = USER_ADDR_WIDTH + 1;

generate
if (USER_DATA_WIDTH == 16) begin : gen_custom_native16
    sdram_native_controller #(
        .ADDR_WIDTH(USER_ADDR_WIDTH),
        .CAS_LATENCY(CAS_LATENCY),
        .SDRAM_CLK_INVERT(SDRAM_CLK_INVERT)
    ) u_custom_sdram (
        .clk          (clk),
        .rst          (rst),
        .init_done    (core_init_done),
        .init_error   (core_init_error),
        .cmd_addr     (user_cmd_addr),
        .cmd_ready    (user_cmd_ready),
        .cmd_valid    (user_cmd_valid),
        .cmd_we       (user_cmd_we),
        .rdata_data   (user_rdata_data),
        .rdata_ready  (user_rdata_ready),
        .rdata_valid  (user_rdata_valid),
        .wdata_data   (user_wdata_data),
        .wdata_ready  (user_wdata_ready),
        .wdata_valid  (user_wdata_valid),
        .wdata_we     (user_wdata_we),
        .sdram_clk    (sdram_clk),
        .sdram_cke    (sdram_cke),
        .sdram_csn    (sdram_csn),
        .sdram_wen    (sdram_wen),
        .sdram_rasn   (sdram_rasn),
        .sdram_casn   (sdram_casn),
        .sdram_a      (sdram_a),
        .sdram_ba     (sdram_ba),
        .sdram_dqm    (sdram_dqm),
        .sdram_d      (sdram_d)
    );
end else if (USER_DATA_WIDTH == 32) begin : gen_custom_native32
    wire [CUSTOM_DN_ADDR_WIDTH-1:0] dn_cmd_addr;
    wire dn_cmd_ready;
    wire dn_cmd_valid;
    wire dn_cmd_we;
    wire [15:0] dn_rdata_data;
    wire dn_rdata_ready;
    wire dn_rdata_valid;
    wire [15:0] dn_wdata_data;
    wire dn_wdata_ready;
    wire dn_wdata_valid;
    wire [1:0] dn_wdata_we;

    litedram_native_bridge_32to16 #(
        .UP_ADDR_WIDTH(USER_ADDR_WIDTH),
        .DN_ADDR_WIDTH(CUSTOM_DN_ADDR_WIDTH)
    ) u_native_bridge (
        .clk                         (clk),
        .rst                         (core_user_rst),
        .up_cmd_addr                 (user_cmd_addr),
        .up_cmd_valid                (user_cmd_valid),
        .up_cmd_ready                (user_cmd_ready),
        .up_cmd_we                   (user_cmd_we),
        .up_rdata_data               (user_rdata_data),
        .up_rdata_ready              (user_rdata_ready),
        .up_rdata_valid              (user_rdata_valid),
        .up_wdata_data               (user_wdata_data),
        .up_wdata_ready              (user_wdata_ready),
        .up_wdata_valid              (user_wdata_valid),
        .up_wdata_we                 (user_wdata_we),
        .dbg_dn_cmd_count            (),
        .dbg_dn_wdata_count          (),
        .dbg_dn_rdata_count          (),
        .dbg_dn_cmd_valid_count      (),
        .dbg_dn_wdata_valid_count    (),
        .dbg_dn_wdata_ready_count    (),
        .dbg_state                   (),
        .dn_cmd_addr                 (dn_cmd_addr),
        .dn_cmd_ready                (dn_cmd_ready),
        .dn_cmd_valid                (dn_cmd_valid),
        .dn_cmd_we                   (dn_cmd_we),
        .dn_rdata_data               (dn_rdata_data),
        .dn_rdata_ready              (dn_rdata_ready),
        .dn_rdata_valid              (dn_rdata_valid),
        .dn_wdata_data               (dn_wdata_data),
        .dn_wdata_ready              (dn_wdata_ready),
        .dn_wdata_valid              (dn_wdata_valid),
        .dn_wdata_we                 (dn_wdata_we)
    );

    sdram_native_controller #(
        .ADDR_WIDTH(CUSTOM_DN_ADDR_WIDTH),
        .CAS_LATENCY(CAS_LATENCY),
        .SDRAM_CLK_INVERT(SDRAM_CLK_INVERT)
    ) u_custom_sdram (
        .clk          (clk),
        .rst          (rst),
        .init_done    (core_init_done),
        .init_error   (core_init_error),
        .cmd_addr     (dn_cmd_addr),
        .cmd_ready    (dn_cmd_ready),
        .cmd_valid    (dn_cmd_valid),
        .cmd_we       (dn_cmd_we),
        .rdata_data   (dn_rdata_data),
        .rdata_ready  (dn_rdata_ready),
        .rdata_valid  (dn_rdata_valid),
        .wdata_data   (dn_wdata_data),
        .wdata_ready  (dn_wdata_ready),
        .wdata_valid  (dn_wdata_valid),
        .wdata_we     (dn_wdata_we),
        .sdram_clk    (sdram_clk),
        .sdram_cke    (sdram_cke),
        .sdram_csn    (sdram_csn),
        .sdram_wen    (sdram_wen),
        .sdram_rasn   (sdram_rasn),
        .sdram_casn   (sdram_casn),
        .sdram_a      (sdram_a),
        .sdram_ba     (sdram_ba),
        .sdram_dqm    (sdram_dqm),
        .sdram_d      (sdram_d)
    );
end else begin : gen_custom_unsupported
    assign core_init_done = 1'b0;
    assign core_init_error = 1'b1;
    assign user_cmd_ready = 1'b0;
    assign user_rdata_data = {USER_DATA_WIDTH{1'b0}};
    assign user_rdata_valid = 1'b0;
    assign user_wdata_ready = 1'b0;
    assign sdram_clk = 1'b0;
    assign sdram_cke = 1'b0;
    assign sdram_csn = 1'b1;
    assign sdram_wen = 1'b1;
    assign sdram_rasn = 1'b1;
    assign sdram_casn = 1'b1;
    assign sdram_a = 13'd0;
    assign sdram_ba = 2'd0;
    assign sdram_dqm = 2'd0;
    assign sdram_d = 16'hzzzz;
end
endgenerate

`else
litedram_csr_init #(
    .CAS_LATENCY(CAS_LATENCY),
    .DFI_BIST(CSR_DFI_BIST_ENABLE),
    .DFI_BIST_COMPARE(CSR_DFI_BIST_ENABLE),
    .DFI_BIST_COMPARE_SEL(CSR_DFI_BIST_COMPARE_SEL_VALUE),
    .T_READ_CYCLES(CSR_DFI_BIST_READ_CYCLES_VALUE)
) u_csr_init (
    .clk     (clk),
    .rst     (rst),
    .done    (csr_init_done),
    .error   (csr_init_error),
    .debug_read_data(csr_debug_read_data),
    .debug_error_read_data(csr_debug_error_read_data),
    .debug_error_expected(csr_debug_error_expected),
    .debug_error_bl_sel(csr_debug_error_bl_sel),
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

`ifdef LITEDRAM_SPLIT_DQ
wire [15:0] litedram_sdram_dq_o;
wire        litedram_sdram_dq_oe;
assign sdram_d = litedram_sdram_dq_oe ? litedram_sdram_dq_o : 16'hzzzz;
assign dbg_sdram_dq_oe = litedram_sdram_dq_oe;
`else
assign dbg_sdram_dq_oe = dbg_dfi_wrdata_en;
`endif
`ifdef LITEDRAM_FORCE_DQM_LOW
wire [1:0] litedram_sdram_dm_unused;
assign sdram_dqm = 2'b00;
`endif

litedram_core u_litedram (
    .clk                   (clk),
    .rst                   (rst),
    .init_done             (core_init_done),
    .init_error            (core_init_error),

    .sdram_a               (sdram_a),
    .sdram_ba              (sdram_ba),
    .sdram_cas_n           (sdram_casn),
    .sdram_cke             (sdram_cke),
    .sdram_cs_n            (sdram_csn),
`ifdef LITEDRAM_FORCE_DQM_LOW
    .sdram_dm              (litedram_sdram_dm_unused),
`else
    .sdram_dm              (sdram_dqm),
`endif
`ifdef LITEDRAM_SPLIT_DQ
    .sdram_dq_i            (sdram_d),
    .sdram_dq_o            (litedram_sdram_dq_o),
    .sdram_dq_oe           (litedram_sdram_dq_oe),
`else
    .sdram_dq              (sdram_d),
`endif
    .sdram_ras_n           (sdram_rasn),
    .sdram_we_n            (sdram_wen),

    .user_clk              (user_clk),
    .user_rst              (core_user_rst),
    .user_port_0_cmd_addr  (user_cmd_addr),
    .user_port_0_cmd_ready (user_cmd_ready),
    .user_port_0_cmd_valid (user_cmd_valid),
    .user_port_0_cmd_we    (user_cmd_we),
    .user_port_0_rdata_data(user_rdata_data),
    .user_port_0_rdata_ready(user_rdata_ready),
    .user_port_0_rdata_valid(user_rdata_valid),
    .user_port_0_wdata_data(user_wdata_data),
    .user_port_0_wdata_ready(user_wdata_ready),
    .user_port_0_wdata_valid(user_wdata_valid),
    .user_port_0_wdata_we  (user_wdata_we),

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
`ifdef LITEDRAM_EXPOSE_DFI_DEBUG
    ,
    .dfi_debug_cs_n        (dbg_dfi_cs_n),
    .dfi_debug_ras_n       (dbg_dfi_ras_n),
    .dfi_debug_cas_n       (dbg_dfi_cas_n),
    .dfi_debug_we_n        (dbg_dfi_we_n),
    .dfi_debug_cke         (dbg_dfi_cke),
    .dfi_debug_wrdata_en   (dbg_dfi_wrdata_en),
    .dfi_debug_rddata_en   (dbg_dfi_rddata_en),
    .dfi_debug_rddata_valid(dbg_dfi_rddata_valid),
    .dfi_debug_address     (dbg_dfi_address),
    .dfi_debug_bank        (dbg_dfi_bank),
    .dfi_debug_wrdata      (dbg_dfi_wrdata),
    .dfi_debug_wrdata_mask (dbg_dfi_wrdata_mask),
    .dfi_debug_rddata      (dbg_dfi_rddata)
`endif
);

`ifndef LITEDRAM_EXPOSE_DFI_DEBUG
assign dbg_dfi_cs_n = 1'b1;
assign dbg_dfi_ras_n = 1'b1;
assign dbg_dfi_cas_n = 1'b1;
assign dbg_dfi_we_n = 1'b1;
assign dbg_dfi_cke = 1'b0;
assign dbg_dfi_wrdata_en = 1'b0;
assign dbg_dfi_rddata_en = 1'b0;
assign dbg_dfi_rddata_valid = 1'b0;
assign dbg_dfi_address = 13'd0;
assign dbg_dfi_bank = 2'd0;
assign dbg_dfi_wrdata = 16'd0;
assign dbg_dfi_wrdata_mask = 2'd0;
assign dbg_dfi_rddata = 16'd0;
`endif
`endif

always @(posedge clk) begin
    if (user_rst) begin
        native_cmd_count <= 32'd0;
        native_wdata_count <= 32'd0;
        native_rdata_count <= 32'd0;
        native_cmd_valid_count <= 32'd0;
        native_wdata_valid_count <= 32'd0;
        native_wdata_ready_count <= 32'd0;
    end else begin
        if (user_cmd_valid) begin
            native_cmd_valid_count <= native_cmd_valid_count + 1'b1;
        end
        if (user_wdata_valid) begin
            native_wdata_valid_count <= native_wdata_valid_count + 1'b1;
        end
        if (user_wdata_ready) begin
            native_wdata_ready_count <= native_wdata_ready_count + 1'b1;
        end
        if (user_cmd_valid && user_cmd_ready) begin
            native_cmd_count <= native_cmd_count + 1'b1;
        end
        if (user_wdata_valid && user_wdata_ready) begin
            native_wdata_count <= native_wdata_count + 1'b1;
        end
        if (user_rdata_valid && user_rdata_ready) begin
            native_rdata_count <= native_rdata_count + 1'b1;
        end
    end
end

assign init_done = csr_init_done;
assign user_rst = core_user_rst | ~csr_init_done;
assign init_error = core_init_error | csr_init_error;
assign dbg_core_init_done = core_init_done;
assign dbg_core_cmd_ready = user_cmd_ready;
assign dbg_core_wdata_ready = user_wdata_ready;
assign dbg_csr_read_data = csr_debug_read_data;
assign dbg_csr_error_read_data = csr_debug_error_read_data;
assign dbg_csr_error_expected = csr_debug_error_expected;
assign dbg_csr_error_bl_sel = csr_debug_error_bl_sel;
assign dbg_bridge_dn_cmd_count = native_cmd_count;
assign dbg_bridge_dn_wdata_count = native_wdata_count;
assign dbg_bridge_dn_rdata_count = native_rdata_count;
assign dbg_bridge_dn_cmd_valid_count = native_cmd_valid_count;
assign dbg_bridge_dn_wdata_valid_count = native_wdata_valid_count;
assign dbg_bridge_dn_wdata_ready_count = native_wdata_ready_count;
assign dbg_bridge_state = 4'd0;

`ifndef USE_CUSTOM_SDRAM
// Forward generated clock with optional half-cycle inversion.
ODDRX1F u_sdram_clk_ddr (
    .D0   (SDRAM_CLK_INVERT ? 1'b0 : 1'b1),
    .D1   (SDRAM_CLK_INVERT ? 1'b1 : 1'b0),
    .SCLK (clk),
    .RST  (1'b0),
    .Q    (sdram_clk)
);

wire _unused_ok = &{1'b0, wb_ctrl_ack, wb_ctrl_dat_r, wb_ctrl_err};
`endif

endmodule

`default_nettype wire
