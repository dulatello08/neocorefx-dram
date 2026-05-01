`default_nettype none

module litedram_csr_init #(
    parameter integer CAS_LATENCY    = 3,
    parameter integer POWERUP_CYCLES = 20000,
    parameter integer T_RP_CYCLES    = 2,
    parameter integer T_RCD_CYCLES   = 2,
    parameter integer T_RFC_CYCLES   = 4,
    parameter integer T_MRD_CYCLES   = 200,
    parameter integer T_WR_CYCLES    = 4,
    parameter integer T_READ_CYCLES  = 16,
    parameter integer DFI_BIST       = 1,
    parameter integer DFI_BIST_COMPARE = 1,
    parameter integer DFI_BIST_COMPARE_SEL = 7
) (
    input  wire        clk,
    input  wire        rst,
    output reg         done,
    output reg         error,
    output wire [15:0] debug_read_data,

    output reg  [29:0] wb_adr,
    output wire [1:0]  wb_bte,
    output wire [2:0]  wb_cti,
    output reg         wb_cyc,
    output reg  [31:0] wb_dat_w,
    output wire [3:0]  wb_sel,
    output reg         wb_stb,
    output reg         wb_we,
    input  wire        wb_ack,
    input  wire [31:0] wb_dat_r,
    input  wire        wb_err
);

localparam [29:0] CSR_DDRCTRL_INIT_DONE      = 30'h000;
localparam [29:0] CSR_SDRAM_DFII_CONTROL     = 30'h200;
localparam [29:0] CSR_SDRAM_DFII_PI0_COMMAND = 30'h201;
localparam [29:0] CSR_SDRAM_DFII_PI0_ISSUE   = 30'h202;
localparam [29:0] CSR_SDRAM_DFII_PI0_ADDRESS = 30'h203;
localparam [29:0] CSR_SDRAM_DFII_PI0_BA      = 30'h204;
localparam [29:0] CSR_SDRAM_DFII_PI0_WRDATA  = 30'h205;
localparam [29:0] CSR_SDRAM_DFII_PI0_RDDATA  = 30'h206;

localparam [7:0] DFII_CONTROL_SEL     = 8'h01;
localparam [7:0] DFII_CONTROL_CKE     = 8'h02;
localparam [7:0] DFII_CONTROL_ODT     = 8'h04;
localparam [7:0] DFII_CONTROL_RESET_N = 8'h08;

localparam [7:0] DFII_COMMAND_CS  = 8'h01;
localparam [7:0] DFII_COMMAND_WE  = 8'h02;
localparam [7:0] DFII_COMMAND_CAS = 8'h04;
localparam [7:0] DFII_COMMAND_RAS = 8'h08;
localparam [7:0] DFII_COMMAND_WREN = 8'h10;
localparam [7:0] DFII_COMMAND_RDEN = 8'h20;

localparam [12:0] SDR_MODE_REGISTER = {6'd0, CAS_LATENCY[2:0], 1'b0, 3'b000};
localparam [12:0] SDR_MODE_REGISTER_DLL_RESET = SDR_MODE_REGISTER | 13'h100;
localparam [15:0] DFI_BIST_PATTERN = 16'hA5A5;

localparam [5:0]
    ST_CONTROL        = 6'd0,
    ST_WAIT_POWERUP   = 6'd1,
    ST_PRE1_ADDR      = 6'd2,
    ST_PRE1_BA        = 6'd3,
    ST_PRE1_CMD       = 6'd4,
    ST_PRE1_ISSUE     = 6'd5,
    ST_WAIT_PRE1      = 6'd6,
    ST_MRS_RST_ADDR   = 6'd7,
    ST_MRS_RST_BA     = 6'd8,
    ST_MRS_RST_CMD    = 6'd9,
    ST_MRS_RST_ISSUE  = 6'd10,
    ST_WAIT_MRS_RST   = 6'd11,
    ST_PRE2_ADDR      = 6'd12,
    ST_PRE2_CMD       = 6'd13,
    ST_PRE2_ISSUE     = 6'd14,
    ST_WAIT_PRE2      = 6'd15,
    ST_REF1_ADDR      = 6'd16,
    ST_REF1_CMD       = 6'd17,
    ST_REF1_ISSUE     = 6'd18,
    ST_WAIT_REF1      = 6'd19,
    ST_REF2_CMD       = 6'd20,
    ST_REF2_ISSUE     = 6'd21,
    ST_WAIT_REF2      = 6'd22,
    ST_MRS_ADDR       = 6'd23,
    ST_MRS_CMD        = 6'd24,
    ST_MRS_ISSUE      = 6'd25,
    ST_WAIT_MRS       = 6'd26,
    ST_SELECT         = 6'd27,
    ST_INIT_DONE      = 6'd28,
    ST_DONE           = 6'd29,
    ST_BIST_SET_MRS_ADDR  = 6'd30,
    ST_BIST_SET_MRS_CMD   = 6'd31,
    ST_BIST_SET_MRS_ISSUE = 6'd32,
    ST_WAIT_BIST_SET_MRS  = 6'd33,
    ST_BIST_ACT_ADDR      = 6'd34,
    ST_BIST_ACT_BA        = 6'd35,
    ST_BIST_ACT_CMD       = 6'd36,
    ST_BIST_ACT_ISSUE     = 6'd37,
    ST_WAIT_BIST_ACT      = 6'd38,
    ST_BIST_WRDATA        = 6'd39,
    ST_BIST_WR_ADDR       = 6'd40,
    ST_BIST_WR_CMD        = 6'd41,
    ST_BIST_WR_ISSUE      = 6'd42,
    ST_WAIT_BIST_WR       = 6'd43,
    ST_BIST_PRE_ADDR      = 6'd44,
    ST_BIST_PRE_CMD       = 6'd45,
    ST_BIST_PRE_ISSUE     = 6'd46,
    ST_WAIT_BIST_PRE      = 6'd47,
    ST_BIST_RACT_ADDR     = 6'd48,
    ST_BIST_RACT_BA       = 6'd49,
    ST_BIST_RACT_CMD      = 6'd50,
    ST_BIST_RACT_ISSUE    = 6'd51,
    ST_WAIT_BIST_RACT     = 6'd52,
    ST_BIST_RD_ADDR       = 6'd53,
    ST_BIST_RD_CMD        = 6'd54,
    ST_BIST_RD_ISSUE      = 6'd55,
    ST_WAIT_BIST_RD       = 6'd56,
    ST_BIST_RDDATA        = 6'd57,
    ST_BIST_CHECK         = 6'd58,
    ST_BIST_BST_CMD       = 6'd59,
    ST_BIST_BST_ISSUE     = 6'd60,
    ST_WAIT_BIST_BST      = 6'd61,
    ST_BIST_NEXT_BL       = 6'd62;

reg [5:0]  state = ST_CONTROL;
reg [5:0]  after_write_state = ST_CONTROL;
reg [31:0] after_write_delay = 32'd0;
reg [31:0] delay_count = 32'd0;
reg [31:0] last_read_data = 32'd0;
reg [2:0]  bist_bl_sel = 3'd0;
reg [3:0]  bist_col = 4'd0;
reg        bist_fill_done = 1'b0;
reg        bist_precharge_after_read = 1'b0;

function [2:0] bist_bl_code;
    input [2:0] sel;
    begin
        case (sel)
            3'd0: bist_bl_code = 3'b000; // BL=1
            3'd1: bist_bl_code = 3'b001; // BL=2
            3'd2: bist_bl_code = 3'b010; // BL=4
            3'd3: bist_bl_code = 3'b011; // BL=8
            default: bist_bl_code = 3'b111; // Full-page
        endcase
    end
endfunction

function [12:0] bist_mode_register;
    input [2:0] sel;
    begin
        bist_mode_register = {6'd0, CAS_LATENCY[2:0], 1'b0, bist_bl_code(sel)};
    end
endfunction

function [15:0] bist_pattern;
    input [3:0] col;
    begin
        bist_pattern = DFI_BIST_PATTERN ^ {12'd0, col};
    end
endfunction

function [3:0] bist_expected_col;
    input [2:0] sel;
    begin
        case (sel)
            3'd0: bist_expected_col = 4'd0; // BL1
            3'd1: bist_expected_col = 4'd0; // BL2
            3'd2: bist_expected_col = 4'd0; // BL4
            3'd3: bist_expected_col = 4'd0; // BL8
            default: bist_expected_col = 4'd0; // full-page: data compare skipped
        endcase
    end
endfunction

function [31:0] bist_write_wait_cycles;
    input [2:0] sel;
    begin
        case (sel)
            3'd0: bist_write_wait_cycles = T_WR_CYCLES[31:0] + 32'd1;
            3'd1: bist_write_wait_cycles = T_WR_CYCLES[31:0] + 32'd2;
            3'd2: bist_write_wait_cycles = T_WR_CYCLES[31:0] + 32'd4;
            default: bist_write_wait_cycles = T_WR_CYCLES[31:0] + 32'd8;
        endcase
    end
endfunction

assign wb_bte = 2'd0;
assign wb_cti = 3'd0;
assign wb_sel = 4'hf;
assign debug_read_data = last_read_data[15:0];

task start_write;
    input [29:0] addr;
    input [31:0] data;
    input [5:0]  next_state;
    input [31:0] next_delay;
    begin
        wb_adr            <= addr;
        wb_dat_w          <= data;
        wb_cyc            <= 1'b1;
        wb_stb            <= 1'b1;
        wb_we             <= 1'b1;
        after_write_state <= next_state;
        after_write_delay <= next_delay;
    end
endtask

task start_read;
    input [29:0] addr;
    input [5:0]  next_state;
    input [31:0] next_delay;
    begin
        wb_adr            <= addr;
        wb_dat_w          <= 32'd0;
        wb_cyc            <= 1'b1;
        wb_stb            <= 1'b1;
        wb_we             <= 1'b0;
        after_write_state <= next_state;
        after_write_delay <= next_delay;
    end
endtask

always @(posedge clk) begin
    if (rst) begin
        state             <= ST_CONTROL;
        after_write_state <= ST_CONTROL;
        after_write_delay <= 32'd0;
        delay_count       <= 32'd0;
        done              <= 1'b0;
        error             <= 1'b0;
        wb_adr            <= 30'd0;
        wb_cyc            <= 1'b0;
        wb_dat_w          <= 32'd0;
        wb_stb            <= 1'b0;
        wb_we             <= 1'b0;
        last_read_data    <= 32'd0;
        bist_bl_sel       <= 3'd0;
        bist_col          <= 4'd0;
        bist_fill_done    <= 1'b0;
        bist_precharge_after_read <= 1'b0;
    end else begin
        if (wb_cyc) begin
            if (wb_ack || wb_err) begin
                wb_cyc      <= 1'b0;
                wb_stb      <= 1'b0;
                wb_we       <= 1'b0;
                state       <= after_write_state;
                delay_count <= after_write_delay;
                if (!wb_we) begin
                    last_read_data <= wb_dat_r;
                end
            end
        end else begin
            case (state)
                ST_CONTROL: begin
                    start_write(
                        CSR_SDRAM_DFII_CONTROL,
                        DFII_CONTROL_CKE | DFII_CONTROL_ODT | DFII_CONTROL_RESET_N,
                        ST_WAIT_POWERUP,
                        POWERUP_CYCLES[31:0]
                    );
                end

                ST_WAIT_POWERUP: begin
                    if (delay_count == 32'd0) begin
                        state <= ST_PRE1_ADDR;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_PRE1_ADDR:  start_write(CSR_SDRAM_DFII_PI0_ADDRESS, 32'h00000400, ST_PRE1_BA, 32'd0);
                ST_PRE1_BA:    start_write(CSR_SDRAM_DFII_PI0_BA,      32'h00000000, ST_PRE1_CMD, 32'd0);
                ST_PRE1_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_WE | DFII_COMMAND_CS, ST_PRE1_ISSUE, 32'd0);
                ST_PRE1_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_PRE1, T_RP_CYCLES[31:0]);

                ST_WAIT_PRE1: begin
                    if (delay_count == 32'd0) begin
                        state <= ST_REF1_ADDR;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                // First MRS after power-up must set A8=1 to reset the SDRAM DLL.
                ST_MRS_RST_ADDR:  start_write(CSR_SDRAM_DFII_PI0_ADDRESS, {19'd0, SDR_MODE_REGISTER_DLL_RESET}, ST_MRS_RST_BA, 32'd0);
                ST_MRS_RST_BA:    start_write(CSR_SDRAM_DFII_PI0_BA,      32'h00000000, ST_MRS_RST_CMD, 32'd0);
                ST_MRS_RST_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_CAS | DFII_COMMAND_WE | DFII_COMMAND_CS, ST_MRS_RST_ISSUE, 32'd0);
                ST_MRS_RST_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_MRS_RST, T_MRD_CYCLES[31:0]);

                ST_WAIT_MRS_RST: begin
                    if (delay_count == 32'd0) begin
                        state <= ST_PRE2_ADDR;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_PRE2_ADDR:  start_write(CSR_SDRAM_DFII_PI0_ADDRESS, 32'h00000400, ST_PRE2_CMD, 32'd0);
                ST_PRE2_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_WE | DFII_COMMAND_CS, ST_PRE2_ISSUE, 32'd0);
                ST_PRE2_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_PRE2, T_RP_CYCLES[31:0]);

                ST_WAIT_PRE2: begin
                    if (delay_count == 32'd0) begin
                        state <= ST_REF1_ADDR;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_REF1_ADDR:  start_write(CSR_SDRAM_DFII_PI0_ADDRESS, 32'h00000000, ST_REF1_CMD, 32'd0);
                ST_REF1_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_CAS | DFII_COMMAND_CS, ST_REF1_ISSUE, 32'd0);
                ST_REF1_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_REF1, T_RFC_CYCLES[31:0]);

                ST_WAIT_REF1: begin
                    if (delay_count == 32'd0) begin
                        state <= ST_REF2_CMD;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_REF2_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_CAS | DFII_COMMAND_CS, ST_REF2_ISSUE, 32'd0);
                ST_REF2_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_REF2, T_RFC_CYCLES[31:0]);

                ST_WAIT_REF2: begin
                    if (delay_count == 32'd0) begin
                        state <= ST_MRS_ADDR;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_MRS_ADDR:  start_write(CSR_SDRAM_DFII_PI0_ADDRESS, {19'd0, SDR_MODE_REGISTER}, ST_MRS_CMD, 32'd0);
                ST_MRS_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_CAS | DFII_COMMAND_WE | DFII_COMMAND_CS, ST_MRS_ISSUE, 32'd0);
                ST_MRS_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_MRS, T_MRD_CYCLES[31:0]);

                ST_WAIT_MRS: begin
                    if (delay_count == 32'd0) begin
                        if (DFI_BIST) begin
                            bist_bl_sel <= 3'd0;
                            state <= ST_BIST_SET_MRS_ADDR;
                        end else begin
                            state <= ST_SELECT;
                        end
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_BIST_SET_MRS_ADDR: begin
                    bist_col <= 4'd0;
                    bist_fill_done <= (bist_bl_sel != 3'd0);
                    bist_precharge_after_read <= 1'b0;
                    start_write(CSR_SDRAM_DFII_PI0_ADDRESS, {19'd0, bist_mode_register(bist_bl_sel)}, ST_BIST_SET_MRS_CMD, 32'd0);
                end
                ST_BIST_SET_MRS_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_CAS | DFII_COMMAND_WE | DFII_COMMAND_CS, ST_BIST_SET_MRS_ISSUE, 32'd0);
                ST_BIST_SET_MRS_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_BIST_SET_MRS, T_MRD_CYCLES[31:0]);

                ST_WAIT_BIST_SET_MRS: begin
                    if (delay_count == 32'd0) begin
                        state <= ST_BIST_ACT_ADDR;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_BIST_ACT_ADDR: begin
                    start_write(CSR_SDRAM_DFII_PI0_ADDRESS, 32'h00000000, ST_BIST_ACT_BA, 32'd0);
                end
                ST_BIST_ACT_BA:    start_write(CSR_SDRAM_DFII_PI0_BA,      32'h00000000, ST_BIST_ACT_CMD, 32'd0);
                ST_BIST_ACT_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_CS, ST_BIST_ACT_ISSUE, 32'd0);
                ST_BIST_ACT_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_BIST_ACT, T_RCD_CYCLES[31:0]);

                ST_WAIT_BIST_ACT: begin
                    if (delay_count == 32'd0) begin
                        if (!bist_fill_done) begin
                            state <= ST_BIST_WRDATA;
                        end else begin
                            // Start at column 0 so expected last-beat sampling is deterministic.
                            bist_col <= 4'd0;
                            state <= ST_BIST_RD_ADDR;
                        end
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                // BL=1 fill phase only: write distinct values into columns 0..7.
                ST_BIST_WRDATA:   start_write(CSR_SDRAM_DFII_PI0_WRDATA,  {16'd0, bist_pattern(bist_col)}, ST_BIST_WR_ADDR, 32'd0);
                ST_BIST_WR_ADDR:  start_write(CSR_SDRAM_DFII_PI0_ADDRESS, {28'd0, bist_col}, ST_BIST_WR_CMD, 32'd0);
                ST_BIST_WR_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_CAS | DFII_COMMAND_WE | DFII_COMMAND_CS | DFII_COMMAND_WREN, ST_BIST_WR_ISSUE, 32'd0);
                ST_BIST_WR_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_BIST_WR, bist_write_wait_cycles(3'd0));

                ST_WAIT_BIST_WR: begin
                    if (delay_count == 32'd0) begin
                        if (bist_col == 4'd7) begin
                            bist_fill_done <= 1'b1;
                            bist_precharge_after_read <= 1'b0;
                            state <= ST_BIST_PRE_ADDR;
                        end else begin
                            bist_col <= bist_col + 1'b1;
                            state <= ST_BIST_WRDATA;
                        end
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_BIST_PRE_ADDR:  start_write(CSR_SDRAM_DFII_PI0_ADDRESS, 32'h00000400, ST_BIST_PRE_CMD, 32'd0);
                ST_BIST_PRE_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_WE | DFII_COMMAND_CS, ST_BIST_PRE_ISSUE, 32'd0);
                ST_BIST_PRE_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_BIST_PRE, T_RP_CYCLES[31:0]);

                ST_WAIT_BIST_PRE: begin
                    if (delay_count == 32'd0) begin
                        if (bist_precharge_after_read) begin
                            state <= ST_BIST_NEXT_BL;
                        end else begin
                            state <= ST_BIST_RACT_ADDR;
                        end
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_BIST_RACT_ADDR:  start_write(CSR_SDRAM_DFII_PI0_ADDRESS, 32'h00000000, ST_BIST_RACT_BA, 32'd0);
                ST_BIST_RACT_BA:    start_write(CSR_SDRAM_DFII_PI0_BA,      32'h00000000, ST_BIST_RACT_CMD, 32'd0);
                ST_BIST_RACT_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_RAS | DFII_COMMAND_CS, ST_BIST_RACT_ISSUE, 32'd0);
                ST_BIST_RACT_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_BIST_RACT, T_RCD_CYCLES[31:0]);

                ST_WAIT_BIST_RACT: begin
                    if (delay_count == 32'd0) begin
                        bist_col <= 4'd0;
                        state <= ST_BIST_RD_ADDR;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_BIST_RD_ADDR:  start_write(CSR_SDRAM_DFII_PI0_ADDRESS, {28'd0, bist_col}, ST_BIST_RD_CMD, 32'd0);
                ST_BIST_RD_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_CAS | DFII_COMMAND_CS | DFII_COMMAND_RDEN, ST_BIST_RD_ISSUE, 32'd0);
                ST_BIST_RD_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_BIST_RD, T_READ_CYCLES[31:0]);

                ST_WAIT_BIST_RD: begin
                    if (delay_count == 32'd0) begin
                        state <= ST_BIST_RDDATA;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_BIST_RDDATA: start_read(CSR_SDRAM_DFII_PI0_RDDATA, ST_BIST_CHECK, 32'd0);

                ST_BIST_CHECK: begin
                    if (DFI_BIST_COMPARE &&
                        ((DFI_BIST_COMPARE_SEL == 7) || (bist_bl_sel == DFI_BIST_COMPARE_SEL[2:0])) &&
                        (bist_bl_sel != 3'd4) &&
                        (last_read_data[15:0] != bist_pattern(bist_expected_col(bist_bl_sel)))) begin
                        error <= 1'b1;
                    end

                    if (bist_bl_sel == 3'd4) begin
                        state <= ST_BIST_BST_CMD;
                    end else begin
                        bist_precharge_after_read <= 1'b1;
                        state <= ST_BIST_PRE_ADDR;
                    end
                end

                ST_BIST_BST_CMD:   start_write(CSR_SDRAM_DFII_PI0_COMMAND, DFII_COMMAND_WE | DFII_COMMAND_CS, ST_BIST_BST_ISSUE, 32'd0);
                ST_BIST_BST_ISSUE: start_write(CSR_SDRAM_DFII_PI0_ISSUE,   32'h00000001, ST_WAIT_BIST_BST, 32'd8);

                ST_WAIT_BIST_BST: begin
                    if (delay_count == 32'd0) begin
                        bist_precharge_after_read <= 1'b1;
                        state <= ST_BIST_PRE_ADDR;
                    end else begin
                        delay_count <= delay_count - 1'b1;
                    end
                end

                ST_BIST_NEXT_BL: begin
                    if (bist_bl_sel == 3'd4) begin
                        state <= ST_SELECT;
                    end else begin
                        bist_bl_sel <= bist_bl_sel + 1'b1;
                        state <= ST_BIST_SET_MRS_ADDR;
                    end
                end

                // Return DFI control to normal hardware mode with CKE asserted.
                ST_SELECT:    start_write(
                                  CSR_SDRAM_DFII_CONTROL,
                                  DFII_CONTROL_CKE | DFII_CONTROL_ODT | DFII_CONTROL_RESET_N,
                                  ST_INIT_DONE,
                                  32'd16
                              );
                ST_INIT_DONE: start_write(CSR_DDRCTRL_INIT_DONE,  32'h00000001, ST_DONE, 32'd0);

                default: begin
                    done  <= 1'b1;
                    state <= ST_DONE;
                end
            endcase
        end
    end
end

endmodule

`default_nettype wire
