`default_nettype none

module litedram_test_master #(
    parameter integer ADDR_WIDTH = 23,
    parameter integer DATA_WIDTH = 32,
    parameter integer SEQ_WORDS = 4096,
    parameter integer BURST_LEN = 8,
    parameter integer BURST_WINDOWS = 2048,
    parameter integer STRESS_ITERS = 2048,
    parameter integer SOAK_LOOPS = 4,
    parameter integer SOAK_WAIT_CYCLES = 12500000
) (
    input  wire                      clk,
    input  wire                      rst,

    output reg                       cmd_valid,
    input  wire                      cmd_ready,
    output reg                       cmd_we,
    output reg  [ADDR_WIDTH-1:0]     cmd_addr,

    output reg                       wdata_valid,
    input  wire                      wdata_ready,
    output reg  [DATA_WIDTH-1:0]     wdata_data,
    output reg  [DATA_WIDTH/8-1:0]   wdata_we,

    input  wire                      rdata_valid,
    output wire                      rdata_ready,
    input  wire [DATA_WIDTH-1:0]     rdata_data,

    output reg                       done,
    output wire                      fail,
    output reg  [31:0]               error_count,
    output wire                      heartbeat,

    output reg  [DATA_WIDTH-1:0]     dbg_got,
    output reg  [DATA_WIDTH-1:0]     dbg_expected,
    output reg  [ADDR_WIDTH-1:0]     dbg_err_addr,
    output reg  [31:0]               dbg_write_cmd_count,
    output reg  [31:0]               dbg_write_data_count,
    output reg  [31:0]               dbg_read_cmd_count,
    output reg  [31:0]               dbg_read_data_count,
    output reg  [DATA_WIDTH-1:0]     dbg_first_read_got,
    output reg  [DATA_WIDTH-1:0]     dbg_first_read_expected,
    output reg  [ADDR_WIDTH-1:0]     dbg_first_read_addr,
    output reg  [DATA_WIDTH-1:0]     dbg_read_sample0,
    output reg  [DATA_WIDTH-1:0]     dbg_read_sample1,
    output reg  [DATA_WIDTH-1:0]     dbg_read_sample2,
    output reg  [DATA_WIDTH-1:0]     dbg_read_sample3,
    output reg  [7:0]                dbg_phase
);

localparam integer BYTE_LANES = DATA_WIDTH / 8;
localparam integer DATA_LFSR_TAP = (DATA_WIDTH > 21) ? 21 : (DATA_WIDTH - 2);
localparam [31:0] FULL_RANGE_WORDS = (32'd1 << ADDR_WIDTH);
localparam [31:0] SEQ_WORDS_32 = SEQ_WORDS[31:0];
localparam [31:0] SEQ_WORDS_ADDR = SEQ_WORDS_32;

localparam [5:0] ST_SEQ0_WR_CMD     = 6'd0;
localparam [5:0] ST_SEQ0_WR_WAIT    = 6'd1;
localparam [5:0] ST_SEQ0_RD_CMD     = 6'd2;
localparam [5:0] ST_SEQ0_RD_WAIT    = 6'd3;
localparam [5:0] ST_SEQ1_WR_CMD     = 6'd4;
localparam [5:0] ST_SEQ1_WR_WAIT    = 6'd5;
localparam [5:0] ST_SEQ1_RD_CMD     = 6'd6;
localparam [5:0] ST_SEQ1_RD_WAIT    = 6'd7;
localparam [5:0] ST_BURST_WR_CMD    = 6'd8;
localparam [5:0] ST_BURST_WR_WAIT   = 6'd9;
localparam [5:0] ST_BURST_RD_CMD    = 6'd10;
localparam [5:0] ST_BURST_RD_WAIT   = 6'd11;
localparam [5:0] ST_ALIAS_WR_CMD    = 6'd12;
localparam [5:0] ST_ALIAS_WR_WAIT   = 6'd13;
localparam [5:0] ST_ALIAS_RD_CMD    = 6'd14;
localparam [5:0] ST_ALIAS_RD_WAIT   = 6'd15;
localparam [5:0] ST_BE_BASE_WR_CMD  = 6'd16;
localparam [5:0] ST_BE_BASE_WR_WAIT = 6'd17;
localparam [5:0] ST_BE_SUB_WR_CMD   = 6'd18;
localparam [5:0] ST_BE_SUB_WR_WAIT  = 6'd19;
localparam [5:0] ST_BE_RD_CMD       = 6'd20;
localparam [5:0] ST_BE_RD_WAIT      = 6'd21;
localparam [5:0] ST_STRESS_WR_CMD   = 6'd22;
localparam [5:0] ST_STRESS_WR_WAIT  = 6'd23;
localparam [5:0] ST_STRESS_RD_CMD   = 6'd24;
localparam [5:0] ST_STRESS_RD_WAIT  = 6'd25;
localparam [5:0] ST_SOAK_PREP_WR_CMD  = 6'd26;
localparam [5:0] ST_SOAK_PREP_WR_WAIT = 6'd27;
localparam [5:0] ST_SOAK_WAIT         = 6'd28;
localparam [5:0] ST_SOAK_RD_CMD       = 6'd29;
localparam [5:0] ST_SOAK_RD_WAIT      = 6'd30;
localparam [5:0] ST_DONE              = 6'd31;

localparam [3:0] PHASE_SEQ0   = 4'd1;
localparam [3:0] PHASE_SEQ1   = 4'd2;
localparam [3:0] PHASE_BURST  = 4'd3;
localparam [3:0] PHASE_ALIAS  = 4'd4;
localparam [3:0] PHASE_BE     = 4'd5;
localparam [3:0] PHASE_STRESS = 4'd6;
localparam [3:0] PHASE_SOAK   = 4'd7;
localparam [3:0] PHASE_DONE   = 4'd8;

reg [5:0] state = ST_SEQ0_WR_CMD;
reg [31:0] idx = 32'd0;
reg [31:0] inner_idx = 32'd0;
reg [31:0] soak_loop = 32'd0;
reg [31:0] soak_wait = 32'd0;
reg [31:0] stress_iter = 32'd0;
reg [31:0] sample_reads = 32'd0;
reg [31:0] burst_window = 32'd0;
reg [31:0] burst_word = 32'd0;
reg [ADDR_WIDTH-1:0] burst_base = {ADDR_WIDTH{1'b0}};

reg [ADDR_WIDTH-1:0] active_addr = {ADDR_WIDTH{1'b0}};
reg [DATA_WIDTH-1:0] expected_data = {DATA_WIDTH{1'b0}};
reg [DATA_WIDTH-1:0] be_expected = {DATA_WIDTH{1'b0}};
reg [DATA_WIDTH-1:0] be_write_data = {DATA_WIDTH{1'b0}};
reg [BYTE_LANES-1:0] active_we = {BYTE_LANES{1'b0}};

reg cmd_pending = 1'b0;
reg wdata_pending = 1'b0;

reg [ADDR_WIDTH-1:0] lfsr_addr = {{(ADDR_WIDTH-1){1'b0}}, 1'b1};
reg [DATA_WIDTH-1:0] lfsr_data = 32'h1ACE_B00C;

reg [25:0] hb_counter = 26'd0;

function [ADDR_WIDTH-1:0] seq_addr0;
    input [31:0] i;
    begin
        seq_addr0 = i[ADDR_WIDTH-1:0];
    end
endfunction

function [ADDR_WIDTH-1:0] seq_addr1;
    input [31:0] i;
    reg [ADDR_WIDTH-1:0] base;
    begin
        if (SEQ_WORDS_32 >= FULL_RANGE_WORDS) begin
            seq_addr1 = i[ADDR_WIDTH-1:0];
        end else begin
            base = ({ADDR_WIDTH{1'b1}} - SEQ_WORDS_ADDR[ADDR_WIDTH-1:0]);
            seq_addr1 = base + i[ADDR_WIDTH-1:0];
        end
    end
endfunction

function [ADDR_WIDTH-1:0] burst_addr;
    input [31:0] word_idx;
    begin
        burst_addr = burst_base + word_idx[ADDR_WIDTH-1:0];
    end
endfunction

function [ADDR_WIDTH-1:0] next_burst_base;
    input [ADDR_WIDTH-1:0] base;
    reg feedback;
    begin
        feedback = base[ADDR_WIDTH-1] ^ base[7];
        next_burst_base = {base[ADDR_WIDTH-2:0], feedback};
    end
endfunction

function [ADDR_WIDTH-1:0] alias_addr;
    input [4:0] i;
    reg [ADDR_WIDTH-1:0] maxa;
    reg [ADDR_WIDTH-1:0] one;
    begin
        maxa = {ADDR_WIDTH{1'b1}};
        one = {{(ADDR_WIDTH-1){1'b0}}, 1'b1};
        case (i)
            5'd0:  alias_addr = {ADDR_WIDTH{1'b0}};
            5'd1:  alias_addr = one << 0;
            5'd2:  alias_addr = one << 1;
            5'd3:  alias_addr = one << 2;
            5'd4:  alias_addr = one << 3;
            5'd5:  alias_addr = one << 4;
            5'd6:  alias_addr = one << 5;
            5'd7:  alias_addr = one << 6;
            5'd8:  alias_addr = one << 7;
            5'd9:  alias_addr = one << 8;
            5'd10: alias_addr = one << 9;
            5'd11: alias_addr = one << 10;
            5'd12: alias_addr = one << 11;
            5'd13: alias_addr = one << 12;
            5'd14: alias_addr = one << 13;
            5'd15: alias_addr = one << 14;
            5'd16: alias_addr = one << 15;
            5'd17: alias_addr = one << 16;
            5'd18: alias_addr = one << 17;
            5'd19: alias_addr = one << 18;
            5'd20: alias_addr = one << 19;
            5'd21: alias_addr = one << 20;
            5'd22: alias_addr = one << 21;
            5'd23: alias_addr = {{(ADDR_WIDTH-1){1'b1}}, 1'b0};
            5'd24: alias_addr = maxa;
            default: alias_addr = (maxa >> 1) + i;
        endcase
    end
endfunction

function [DATA_WIDTH-1:0] data_pattern;
    input [ADDR_WIDTH-1:0] addr;
    input [7:0] salt;
    reg [31:0] seed;
    begin
        seed = {8'hA5, addr[15:0], salt};
        data_pattern = seed ^ {seed[7:0], seed[15:8], seed[23:16], seed[31:24]};
    end
endfunction

function [DATA_WIDTH-1:0] soak_pattern;
    input [ADDR_WIDTH-1:0] addr;
    input [4:0] i;
    begin
        soak_pattern = data_pattern(addr, 8'h80 ^ {3'd0, i});
    end
endfunction

function [DATA_WIDTH-1:0] apply_we;
    input [DATA_WIDTH-1:0] base;
    input [DATA_WIDTH-1:0] wr;
    input [BYTE_LANES-1:0] we;
    integer b;
    reg [DATA_WIDTH-1:0] tmp;
    begin
        tmp = base;
        for (b = 0; b < BYTE_LANES; b = b + 1) begin
            if (we[b]) begin
                tmp[b*8 +: 8] = wr[b*8 +: 8];
            end
        end
        apply_we = tmp;
    end
endfunction

function [DATA_WIDTH-1:0] next_lfsr_data;
    input [DATA_WIDTH-1:0] value;
    begin
        next_lfsr_data = {value[DATA_WIDTH-2:0], value[DATA_WIDTH-1] ^ value[DATA_LFSR_TAP] ^ value[1]};
    end
endfunction

function [BYTE_LANES-1:0] be_mask;
    input [2:0] step;
    begin
        case (step)
            3'd0: be_mask = 4'b0001;
            3'd1: be_mask = 4'b0010;
            3'd2: be_mask = 4'b0100;
            3'd3: be_mask = 4'b1000;
            3'd4: be_mask = 4'b0011;
            3'd5: be_mask = 4'b1100;
            3'd6: be_mask = 4'b0101;
            default: be_mask = 4'b1010;
        endcase
    end
endfunction

function [DATA_WIDTH-1:0] be_data;
    input [ADDR_WIDTH-1:0] addr;
    input [2:0] step;
    reg [7:0] b0;
    reg [7:0] b1;
    reg [7:0] b2;
    reg [7:0] b3;
    begin
        b0 = 8'h10 + {5'd0, step};
        b1 = 8'h40 ^ addr[7:0] ^ {5'd0, step};
        b2 = 8'h80 ^ addr[15:8] ^ {5'd0, step};
        b3 = 8'hC0 + {5'd0, step};
        be_data = {b3, b2, b1, b0};
    end
endfunction

assign rdata_ready = 1'b1;
assign heartbeat = hb_counter[25];
assign fail = done && (error_count != 32'd0);

initial begin
    cmd_valid = 1'b0;
    cmd_we = 1'b0;
    cmd_addr = {ADDR_WIDTH{1'b0}};
    wdata_valid = 1'b0;
    wdata_data = {DATA_WIDTH{1'b0}};
    wdata_we = {BYTE_LANES{1'b0}};
    done = 1'b0;
    error_count = 32'd0;
    dbg_got = {DATA_WIDTH{1'b0}};
    dbg_expected = {DATA_WIDTH{1'b0}};
    dbg_err_addr = {ADDR_WIDTH{1'b0}};
    dbg_write_cmd_count = 32'd0;
    dbg_write_data_count = 32'd0;
    dbg_read_cmd_count = 32'd0;
    dbg_read_data_count = 32'd0;
    dbg_first_read_got = {DATA_WIDTH{1'b0}};
    dbg_first_read_expected = {DATA_WIDTH{1'b0}};
    dbg_first_read_addr = {ADDR_WIDTH{1'b0}};
    dbg_read_sample0 = {DATA_WIDTH{1'b0}};
    dbg_read_sample1 = {DATA_WIDTH{1'b0}};
    dbg_read_sample2 = {DATA_WIDTH{1'b0}};
    dbg_read_sample3 = {DATA_WIDTH{1'b0}};
    dbg_phase = 8'd0;
end

always @(posedge clk) begin
    if (rst) begin
        state <= ST_SEQ0_WR_CMD;
        idx <= 32'd0;
        inner_idx <= 32'd0;
        soak_loop <= 32'd0;
        soak_wait <= 32'd0;
        stress_iter <= 32'd0;
        sample_reads <= 32'd0;
        burst_window <= 32'd0;
        burst_word <= 32'd0;
        burst_base <= {ADDR_WIDTH{1'b0}};
        active_addr <= {ADDR_WIDTH{1'b0}};
        expected_data <= {DATA_WIDTH{1'b0}};
        be_expected <= {DATA_WIDTH{1'b0}};
        be_write_data <= {DATA_WIDTH{1'b0}};
        active_we <= {BYTE_LANES{1'b0}};
        cmd_valid <= 1'b0;
        cmd_we <= 1'b0;
        cmd_addr <= {ADDR_WIDTH{1'b0}};
        wdata_valid <= 1'b0;
        wdata_data <= {DATA_WIDTH{1'b0}};
        wdata_we <= {BYTE_LANES{1'b0}};
        done <= 1'b0;
        error_count <= 32'd0;
        dbg_got <= {DATA_WIDTH{1'b0}};
        dbg_expected <= {DATA_WIDTH{1'b0}};
        dbg_err_addr <= {ADDR_WIDTH{1'b0}};
        dbg_write_cmd_count <= 32'd0;
        dbg_write_data_count <= 32'd0;
        dbg_read_cmd_count <= 32'd0;
        dbg_read_data_count <= 32'd0;
        dbg_first_read_got <= {DATA_WIDTH{1'b0}};
        dbg_first_read_expected <= {DATA_WIDTH{1'b0}};
        dbg_first_read_addr <= {ADDR_WIDTH{1'b0}};
        dbg_read_sample0 <= {DATA_WIDTH{1'b0}};
        dbg_read_sample1 <= {DATA_WIDTH{1'b0}};
        dbg_read_sample2 <= {DATA_WIDTH{1'b0}};
        dbg_read_sample3 <= {DATA_WIDTH{1'b0}};
        dbg_phase <= 8'd0;
        cmd_pending <= 1'b0;
        wdata_pending <= 1'b0;
        lfsr_addr <= {{(ADDR_WIDTH-1){1'b0}}, 1'b1};
        lfsr_data <= 32'h1ACE_B00C;
        hb_counter <= 26'd0;
    end else begin
        hb_counter <= hb_counter + 1'b1;
        if (state != ST_DONE) begin
            done <= 1'b0;
        end

        if (cmd_valid && cmd_ready) begin
            cmd_valid <= 1'b0;
            cmd_pending <= 1'b0;
            if (cmd_we) begin
                dbg_write_cmd_count <= dbg_write_cmd_count + 1'b1;
            end else begin
                dbg_read_cmd_count <= dbg_read_cmd_count + 1'b1;
            end
        end

        if (wdata_valid && wdata_ready) begin
            wdata_valid <= 1'b0;
            wdata_pending <= 1'b0;
            dbg_write_data_count <= dbg_write_data_count + 1'b1;
        end

`ifdef LITEDRAM_ORDERED_WRITE_DATA
        if (wdata_pending && !wdata_valid && !cmd_pending) begin
            wdata_valid <= 1'b1;
        end
`endif

        case (state)
            ST_SEQ0_WR_CMD: begin
                dbg_phase <= PHASE_SEQ0;
                active_addr <= seq_addr0(idx);
                expected_data <= data_pattern(seq_addr0(idx), 8'h11);
                active_we <= {BYTE_LANES{1'b1}};
                cmd_we <= 1'b1;
                cmd_addr <= seq_addr0(idx);
                wdata_data <= data_pattern(seq_addr0(idx), 8'h11);
                wdata_we <= {BYTE_LANES{1'b1}};
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
`ifdef LITEDRAM_ORDERED_WRITE_DATA
                    wdata_valid <= 1'b0;
`else
                    wdata_valid <= 1'b1;
`endif
                    wdata_pending <= 1'b1;
                end
                state <= ST_SEQ0_WR_WAIT;
            end

            ST_SEQ0_WR_WAIT: begin
                if (!cmd_pending && !wdata_pending) begin
                    if (idx == (SEQ_WORDS-1)) begin
                        idx <= 32'd0;
                        state <= ST_SEQ0_RD_CMD;
                    end else begin
                        idx <= idx + 1'b1;
                        state <= ST_SEQ0_WR_CMD;
                    end
                end
            end

            ST_SEQ0_RD_CMD: begin
                dbg_phase <= PHASE_SEQ0;
                active_addr <= seq_addr0(idx);
                expected_data <= data_pattern(seq_addr0(idx), 8'h11);
                cmd_we <= 1'b0;
                cmd_addr <= seq_addr0(idx);
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
                end
                state <= ST_SEQ0_RD_WAIT;
            end

            ST_SEQ0_RD_WAIT: begin
                if (rdata_valid) begin
                    if (dbg_read_data_count == 32'd0) begin
                        dbg_first_read_got <= rdata_data;
                        dbg_first_read_expected <= expected_data;
                        dbg_first_read_addr <= active_addr;
                    end
                    if (sample_reads == 32'd0) dbg_read_sample0 <= rdata_data;
                    if (sample_reads == 32'd1) dbg_read_sample1 <= rdata_data;
                    if (sample_reads == 32'd2) dbg_read_sample2 <= rdata_data;
                    if (sample_reads == 32'd3) dbg_read_sample3 <= rdata_data;
                    sample_reads <= sample_reads + 1'b1;
                    dbg_read_data_count <= dbg_read_data_count + 1'b1;
                    if (rdata_data != expected_data) begin
                        if (error_count == 32'd0) begin
                            dbg_got <= rdata_data;
                            dbg_expected <= expected_data;
                            dbg_err_addr <= active_addr;
                        end
                        error_count <= error_count + 1'b1;
                    end
                    if (idx == (SEQ_WORDS-1)) begin
                        idx <= 32'd0;
                        state <= ST_SEQ1_WR_CMD;
                    end else begin
                        idx <= idx + 1'b1;
                        state <= ST_SEQ0_RD_CMD;
                    end
                end
            end

            ST_SEQ1_WR_CMD: begin
                dbg_phase <= PHASE_SEQ1;
                active_addr <= seq_addr1(idx);
                expected_data <= data_pattern(seq_addr1(idx), 8'h22);
                active_we <= {BYTE_LANES{1'b1}};
                cmd_we <= 1'b1;
                cmd_addr <= seq_addr1(idx);
                wdata_data <= data_pattern(seq_addr1(idx), 8'h22);
                wdata_we <= {BYTE_LANES{1'b1}};
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
`ifdef LITEDRAM_ORDERED_WRITE_DATA
                    wdata_valid <= 1'b0;
`else
                    wdata_valid <= 1'b1;
`endif
                    wdata_pending <= 1'b1;
                end
                state <= ST_SEQ1_WR_WAIT;
            end

            ST_SEQ1_WR_WAIT: begin
                if (!cmd_pending && !wdata_pending) begin
                    if (idx == (SEQ_WORDS-1)) begin
                        idx <= 32'd0;
                        state <= ST_SEQ1_RD_CMD;
                    end else begin
                        idx <= idx + 1'b1;
                        state <= ST_SEQ1_WR_CMD;
                    end
                end
            end

            ST_SEQ1_RD_CMD: begin
                dbg_phase <= PHASE_SEQ1;
                active_addr <= seq_addr1(idx);
                expected_data <= data_pattern(seq_addr1(idx), 8'h22);
                cmd_we <= 1'b0;
                cmd_addr <= seq_addr1(idx);
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
                end
                state <= ST_SEQ1_RD_WAIT;
            end

            ST_SEQ1_RD_WAIT: begin
                if (rdata_valid) begin
                    dbg_read_data_count <= dbg_read_data_count + 1'b1;
                    if (rdata_data != expected_data) begin
                        if (error_count == 32'd0) begin
                            dbg_got <= rdata_data;
                            dbg_expected <= expected_data;
                            dbg_err_addr <= active_addr;
                        end
                        error_count <= error_count + 1'b1;
                    end
                    if (idx == (SEQ_WORDS-1)) begin
                        idx <= 32'd0;
                        burst_window <= 32'd0;
                        burst_word <= 32'd0;
                        burst_base <= {{(ADDR_WIDTH-1){1'b0}}, 1'b1};
                        state <= ST_BURST_WR_CMD;
                    end else begin
                        idx <= idx + 1'b1;
                        state <= ST_SEQ1_RD_CMD;
                    end
                end
            end

            ST_BURST_WR_CMD: begin
                dbg_phase <= PHASE_BURST;
                active_addr <= burst_addr(burst_word) ^ burst_window[ADDR_WIDTH-1:0];
                expected_data <= data_pattern(
                    burst_addr(burst_word) ^ burst_window[ADDR_WIDTH-1:0],
                    8'h33 ^ burst_window[7:0] ^ burst_word[7:0]
                );
                cmd_we <= 1'b1;
                cmd_addr <= burst_addr(burst_word) ^ burst_window[ADDR_WIDTH-1:0];
                wdata_data <= data_pattern(
                    burst_addr(burst_word) ^ burst_window[ADDR_WIDTH-1:0],
                    8'h33 ^ burst_window[7:0] ^ burst_word[7:0]
                );
                wdata_we <= {BYTE_LANES{1'b1}};
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
`ifdef LITEDRAM_ORDERED_WRITE_DATA
                    wdata_valid <= 1'b0;
`else
                    wdata_valid <= 1'b1;
`endif
                    wdata_pending <= 1'b1;
                end
                state <= ST_BURST_WR_WAIT;
            end

            ST_BURST_WR_WAIT: begin
                if (!cmd_pending && !wdata_pending) begin
                    if (burst_word == (BURST_LEN-1)) begin
                        burst_word <= 32'd0;
                        state <= ST_BURST_RD_CMD;
                    end else begin
                        burst_word <= burst_word + 1'b1;
                        state <= ST_BURST_WR_CMD;
                    end
                end
            end

            ST_BURST_RD_CMD: begin
                dbg_phase <= PHASE_BURST;
                active_addr <= burst_addr(burst_word) ^ burst_window[ADDR_WIDTH-1:0];
                expected_data <= data_pattern(
                    burst_addr(burst_word) ^ burst_window[ADDR_WIDTH-1:0],
                    8'h33 ^ burst_window[7:0] ^ burst_word[7:0]
                );
                cmd_we <= 1'b0;
                cmd_addr <= burst_addr(burst_word) ^ burst_window[ADDR_WIDTH-1:0];
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
                end
                state <= ST_BURST_RD_WAIT;
            end

            ST_BURST_RD_WAIT: begin
                if (rdata_valid) begin
                    dbg_read_data_count <= dbg_read_data_count + 1'b1;
                    if (rdata_data != expected_data) begin
                        if (error_count == 32'd0) begin
                            dbg_got <= rdata_data;
                            dbg_expected <= expected_data;
                            dbg_err_addr <= active_addr;
                        end
                        error_count <= error_count + 1'b1;
                    end
                    if (burst_word == (BURST_LEN-1)) begin
                        if (burst_window == (BURST_WINDOWS-1)) begin
                            idx <= 32'd0;
                            state <= ST_ALIAS_WR_CMD;
                        end else begin
                            burst_window <= burst_window + 1'b1;
                            burst_word <= 32'd0;
                            burst_base <= next_burst_base(burst_base) ^ {burst_window[0], {(ADDR_WIDTH-1){1'b0}}};
                            state <= ST_BURST_WR_CMD;
                        end
                    end else begin
                        burst_word <= burst_word + 1'b1;
                        state <= ST_BURST_RD_CMD;
                    end
                end
            end

            ST_ALIAS_WR_CMD: begin
                dbg_phase <= PHASE_ALIAS;
                active_addr <= alias_addr(idx[4:0]);
                expected_data <= data_pattern(alias_addr(idx[4:0]), {3'd0, idx[4:0]});
                cmd_we <= 1'b1;
                cmd_addr <= alias_addr(idx[4:0]);
                wdata_data <= data_pattern(alias_addr(idx[4:0]), {3'd0, idx[4:0]});
                wdata_we <= {BYTE_LANES{1'b1}};
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
`ifdef LITEDRAM_ORDERED_WRITE_DATA
                    wdata_valid <= 1'b0;
`else
                    wdata_valid <= 1'b1;
`endif
                    wdata_pending <= 1'b1;
                end
                state <= ST_ALIAS_WR_WAIT;
            end

            ST_ALIAS_WR_WAIT: begin
                if (!cmd_pending && !wdata_pending) begin
                    if (idx == 32'd24) begin
                        idx <= 32'd0;
                        state <= ST_ALIAS_RD_CMD;
                    end else begin
                        idx <= idx + 1'b1;
                        state <= ST_ALIAS_WR_CMD;
                    end
                end
            end

            ST_ALIAS_RD_CMD: begin
                dbg_phase <= PHASE_ALIAS;
                active_addr <= alias_addr(idx[4:0]);
                expected_data <= data_pattern(alias_addr(idx[4:0]), {3'd0, idx[4:0]});
                cmd_we <= 1'b0;
                cmd_addr <= alias_addr(idx[4:0]);
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
                end
                state <= ST_ALIAS_RD_WAIT;
            end

            ST_ALIAS_RD_WAIT: begin
                if (rdata_valid) begin
                    dbg_read_data_count <= dbg_read_data_count + 1'b1;
                    if (rdata_data != expected_data) begin
                        if (error_count == 32'd0) begin
                            dbg_got <= rdata_data;
                            dbg_expected <= expected_data;
                            dbg_err_addr <= active_addr;
                        end
                        error_count <= error_count + 1'b1;
                    end
                    if (idx == 32'd24) begin
                        idx <= 32'd0;
                        inner_idx <= 32'd0;
                        state <= ST_BE_BASE_WR_CMD;
                    end else begin
                        idx <= idx + 1'b1;
                        state <= ST_ALIAS_RD_CMD;
                    end
                end
            end

            ST_BE_BASE_WR_CMD: begin
                dbg_phase <= PHASE_BE;
                active_addr <= alias_addr(idx[4:0]);
                be_expected <= data_pattern(alias_addr(idx[4:0]), 8'h5A);
                cmd_we <= 1'b1;
                cmd_addr <= alias_addr(idx[4:0]);
                wdata_data <= data_pattern(alias_addr(idx[4:0]), 8'h5A);
                wdata_we <= {BYTE_LANES{1'b1}};
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
`ifdef LITEDRAM_ORDERED_WRITE_DATA
                    wdata_valid <= 1'b0;
`else
                    wdata_valid <= 1'b1;
`endif
                    wdata_pending <= 1'b1;
                end
                state <= ST_BE_BASE_WR_WAIT;
            end

            ST_BE_BASE_WR_WAIT: begin
                if (!cmd_pending && !wdata_pending) begin
                    inner_idx <= 32'd0;
                    state <= ST_BE_SUB_WR_CMD;
                end
            end

            ST_BE_SUB_WR_CMD: begin
                dbg_phase <= PHASE_BE;
                active_we <= be_mask(inner_idx[2:0]);
                be_write_data <= be_data(active_addr, inner_idx[2:0]);
                be_expected <= apply_we(be_expected, be_data(active_addr, inner_idx[2:0]), be_mask(inner_idx[2:0]));
                cmd_we <= 1'b1;
                cmd_addr <= active_addr;
                wdata_data <= be_data(active_addr, inner_idx[2:0]);
                wdata_we <= be_mask(inner_idx[2:0]);
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
`ifdef LITEDRAM_ORDERED_WRITE_DATA
                    wdata_valid <= 1'b0;
`else
                    wdata_valid <= 1'b1;
`endif
                    wdata_pending <= 1'b1;
                end
                state <= ST_BE_SUB_WR_WAIT;
            end

            ST_BE_SUB_WR_WAIT: begin
                if (!cmd_pending && !wdata_pending) begin
                    if (inner_idx == 32'd7) begin
                        state <= ST_BE_RD_CMD;
                    end else begin
                        inner_idx <= inner_idx + 1'b1;
                        state <= ST_BE_SUB_WR_CMD;
                    end
                end
            end

            ST_BE_RD_CMD: begin
                dbg_phase <= PHASE_BE;
                expected_data <= be_expected;
                cmd_we <= 1'b0;
                cmd_addr <= active_addr;
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
                end
                state <= ST_BE_RD_WAIT;
            end

            ST_BE_RD_WAIT: begin
                if (rdata_valid) begin
                    dbg_read_data_count <= dbg_read_data_count + 1'b1;
                    if (rdata_data != expected_data) begin
                        if (error_count == 32'd0) begin
                            dbg_got <= rdata_data;
                            dbg_expected <= expected_data;
                            dbg_err_addr <= active_addr;
                        end
                        error_count <= error_count + 1'b1;
                    end
                    if (idx == 32'd24) begin
                        stress_iter <= 32'd0;
                        state <= ST_STRESS_WR_CMD;
                    end else begin
                        idx <= idx + 1'b1;
                        state <= ST_BE_BASE_WR_CMD;
                    end
                end
            end

            ST_STRESS_WR_CMD: begin
                dbg_phase <= PHASE_STRESS;
                active_addr <= lfsr_addr;
                expected_data <= lfsr_data;
                cmd_we <= 1'b1;
                cmd_addr <= lfsr_addr;
                wdata_data <= lfsr_data;
                wdata_we <= {BYTE_LANES{1'b1}};
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
`ifdef LITEDRAM_ORDERED_WRITE_DATA
                    wdata_valid <= 1'b0;
`else
                    wdata_valid <= 1'b1;
`endif
                    wdata_pending <= 1'b1;
                end
                state <= ST_STRESS_WR_WAIT;
            end

            ST_STRESS_WR_WAIT: begin
                if (!cmd_pending && !wdata_pending) begin
                    state <= ST_STRESS_RD_CMD;
                end
            end

            ST_STRESS_RD_CMD: begin
                dbg_phase <= PHASE_STRESS;
                cmd_we <= 1'b0;
                cmd_addr <= active_addr;
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
                end
                state <= ST_STRESS_RD_WAIT;
            end

            ST_STRESS_RD_WAIT: begin
                if (rdata_valid) begin
                    dbg_read_data_count <= dbg_read_data_count + 1'b1;
                    if (rdata_data != expected_data) begin
                        if (error_count == 32'd0) begin
                            dbg_got <= rdata_data;
                            dbg_expected <= expected_data;
                            dbg_err_addr <= active_addr;
                        end
                        error_count <= error_count + 1'b1;
                    end
                    lfsr_addr <= {lfsr_addr[ADDR_WIDTH-2:0], lfsr_addr[ADDR_WIDTH-1] ^ lfsr_addr[7]};
                    lfsr_data <= next_lfsr_data(lfsr_data);
                    if (stress_iter == (STRESS_ITERS-1)) begin
                        idx <= 32'd0;
                        soak_loop <= 32'd0;
                        soak_wait <= 32'd0;
                        state <= ST_SOAK_PREP_WR_CMD;
                    end else begin
                        stress_iter <= stress_iter + 1'b1;
                        state <= ST_STRESS_WR_CMD;
                    end
                end
            end

            ST_SOAK_PREP_WR_CMD: begin
                dbg_phase <= PHASE_SOAK;
                active_addr <= alias_addr(idx[4:0]);
                expected_data <= soak_pattern(alias_addr(idx[4:0]), idx[4:0]);
                cmd_we <= 1'b1;
                cmd_addr <= alias_addr(idx[4:0]);
                wdata_data <= soak_pattern(alias_addr(idx[4:0]), idx[4:0]);
                wdata_we <= {BYTE_LANES{1'b1}};
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
`ifdef LITEDRAM_ORDERED_WRITE_DATA
                    wdata_valid <= 1'b0;
`else
                    wdata_valid <= 1'b1;
`endif
                    wdata_pending <= 1'b1;
                end
                state <= ST_SOAK_PREP_WR_WAIT;
            end

            ST_SOAK_PREP_WR_WAIT: begin
                if (!cmd_pending && !wdata_pending) begin
                    if (idx == 32'd24) begin
                        idx <= 32'd0;
                        soak_wait <= 32'd0;
                        state <= ST_SOAK_WAIT;
                    end else begin
                        idx <= idx + 1'b1;
                        state <= ST_SOAK_PREP_WR_CMD;
                    end
                end
            end

            ST_SOAK_WAIT: begin
                dbg_phase <= PHASE_SOAK;
                if (soak_wait == (SOAK_WAIT_CYCLES-1)) begin
                    soak_wait <= 32'd0;
                    idx <= 32'd0;
                    state <= ST_SOAK_RD_CMD;
                end else begin
                    soak_wait <= soak_wait + 1'b1;
                end
            end

            ST_SOAK_RD_CMD: begin
                dbg_phase <= PHASE_SOAK;
                active_addr <= alias_addr(idx[4:0]);
                expected_data <= soak_pattern(alias_addr(idx[4:0]), idx[4:0]);
                cmd_we <= 1'b0;
                cmd_addr <= alias_addr(idx[4:0]);
                if (!cmd_pending) begin
                    cmd_valid <= 1'b1;
                    cmd_pending <= 1'b1;
                end
                state <= ST_SOAK_RD_WAIT;
            end

            ST_SOAK_RD_WAIT: begin
                if (rdata_valid) begin
                    dbg_read_data_count <= dbg_read_data_count + 1'b1;
                    if (rdata_data != expected_data) begin
                        if (error_count == 32'd0) begin
                            dbg_got <= rdata_data;
                            dbg_expected <= expected_data;
                            dbg_err_addr <= active_addr;
                        end
                        error_count <= error_count + 1'b1;
                    end
                    if (idx == 32'd24) begin
                        if (soak_loop == (SOAK_LOOPS-1)) begin
                            done <= 1'b1;
                            dbg_phase <= PHASE_DONE;
                            state <= ST_DONE;
                        end else begin
                            soak_loop <= soak_loop + 1'b1;
                            idx <= 32'd0;
                            state <= ST_SOAK_WAIT;
                        end
                    end else begin
                        idx <= idx + 1'b1;
                        state <= ST_SOAK_RD_CMD;
                    end
                end
            end

            ST_DONE: begin
                done <= 1'b1;
                dbg_phase <= PHASE_DONE;
                cmd_valid <= 1'b0;
                wdata_valid <= 1'b0;
            end

            default: begin
                done <= 1'b0;
                cmd_valid <= 1'b0;
                wdata_valid <= 1'b0;
                state <= ST_DONE;
            end
        endcase
    end
end

endmodule

`default_nettype wire
