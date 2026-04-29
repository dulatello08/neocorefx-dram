`default_nettype none

module litedram_core (
    input  wire         clk,
    input  wire         rst,
    output reg          init_done = 1'b0,
    output reg          init_error = 1'b0,

    output reg [12:0]   sdram_a = 13'd0,
    output reg [1:0]    sdram_ba = 2'd0,
    output reg          sdram_cas_n = 1'b1,
    output reg          sdram_cke = 1'b1,
    output reg          sdram_cs_n = 1'b0,
    output reg [1:0]    sdram_dm = 2'b11,
    inout  wire [15:0]  sdram_dq,
    output reg          sdram_ras_n = 1'b1,
    output reg          sdram_we_n = 1'b1,

    output reg [15:0]   dbg_dfi_cmd_addr = 16'd0,
    output reg [3:0]    dbg_dfi_cmd_ctrl = 4'hF,
    output reg [15:0]   dbg_dfi_rddata = 16'd0,
    output reg          dbg_dfi_rddata_valid = 1'b0,
    output reg          dbg_dfi_rddata_en = 1'b0,

    output wire         user_clk,
    output wire         user_rst,
    input  wire [23:0]  user_port_0_cmd_addr,
    output reg          user_port_0_cmd_ready = 1'b0,
    input  wire         user_port_0_cmd_valid,
    input  wire         user_port_0_cmd_we,
    output reg [15:0]   user_port_0_rdata_data = 16'd0,
    input  wire         user_port_0_rdata_ready,
    output reg          user_port_0_rdata_valid = 1'b0,
    input  wire [15:0]  user_port_0_wdata_data,
    output reg          user_port_0_wdata_ready = 1'b0,
    input  wire         user_port_0_wdata_valid,
    input  wire [1:0]   user_port_0_wdata_we,

    input  wire [29:0]  wb_ctrl_adr,
    input  wire [1:0]   wb_ctrl_bte,
    input  wire [2:0]   wb_ctrl_cti,
    input  wire         wb_ctrl_cyc,
    input  wire [31:0]  wb_ctrl_dat_w,
    input  wire [3:0]   wb_ctrl_sel,
    input  wire         wb_ctrl_stb,
    input  wire         wb_ctrl_we,
    output reg          wb_ctrl_ack = 1'b0,
    output wire [31:0]  wb_ctrl_dat_r,
    output wire         wb_ctrl_err
);

localparam integer CLK_FREQ_HZ = 25000000;
localparam integer INIT_200US_CYCLES = (CLK_FREQ_HZ / 5000);
localparam integer T_RP_CYCLES  = 1;   // tRP(min) <= 20ns at 25MHz (40ns cycle)
localparam integer T_RC_CYCLES  = 2;   // tRC(min) <= 60ns at 25MHz
localparam integer T_MRD_CYCLES = 2;   // mode register set delay
localparam integer CAS_LATENCY  = 2;   // datasheet supports CL=2 and CL=3
localparam integer REFRESH_INTERVAL_CYCLES = 195;  // 64ms/8192 at 25MHz
localparam [12:0] MODE_REG = 13'h021; // BL=1, sequential, CL=2

localparam [3:0] CMD_NOP  = 4'h7;
localparam [3:0] CMD_PRE  = 4'h2;
localparam [3:0] CMD_AR   = 4'h1;
localparam [3:0] CMD_MRS  = 4'h0;
localparam [3:0] CMD_ACT  = 4'h3;
localparam [3:0] CMD_READ = 4'h5;
localparam [3:0] CMD_WRITE= 4'h4;

localparam [3:0] ST_PWRUP        = 4'd0;
localparam [3:0] ST_PRECHARGE    = 4'd1;
localparam [3:0] ST_TRP_WAIT     = 4'd2;
localparam [3:0] ST_REFRESH_CMD  = 4'd3;
localparam [3:0] ST_TRC_WAIT     = 4'd4;
localparam [3:0] ST_MRS          = 4'd5;
localparam [3:0] ST_TMRD_WAIT    = 4'd6;
localparam [3:0] ST_READY        = 4'd7;
localparam [3:0] ST_REFRESH_RUN  = 4'd8;

reg [3:0]  init_state = ST_PWRUP;
reg [15:0] init_counter = 16'd0;
reg [3:0]  refresh_count = 4'd0;

reg [15:0] mem [0:63];
reg [5:0]  pending_write_addr = 6'd0;
reg        pending_write = 1'b0;
reg [5:0]  pending_read_addr = 6'd0;
reg [2:0]  pending_read_latency = 3'd0;

reg [7:0] refresh_timer = 8'd0;
reg [1:0] refresh_wait_counter = 2'd0;

assign sdram_dq = 16'hzzzz;
assign user_clk = clk;
assign user_rst = rst | ~init_done;
assign wb_ctrl_dat_r = 32'd0;
assign wb_ctrl_err   = 1'b0;

task set_cmd;
    input [3:0] cmd;
    input [12:0] addr;
    input [1:0] ba;
    begin
        sdram_cs_n  <= 1'b0;
        sdram_ras_n <= cmd[2];
        sdram_cas_n <= cmd[1];
        sdram_we_n  <= cmd[0];
        sdram_a     <= addr;
        sdram_ba    <= ba;
        dbg_dfi_cmd_ctrl <= cmd;
        dbg_dfi_cmd_addr <= {3'd0, ba, addr[10:0]};
    end
endtask

integer i;
always @(posedge clk) begin
    if (rst) begin
        init_done              <= 1'b0;
        init_error             <= 1'b0;
        init_state             <= ST_PWRUP;
        init_counter           <= 16'd0;
        refresh_count          <= 4'd0;
        pending_write          <= 1'b0;
        pending_read_latency   <= 3'd0;
        user_port_0_cmd_ready  <= 1'b0;
        user_port_0_wdata_ready<= 1'b0;
        user_port_0_rdata_valid<= 1'b0;
        user_port_0_rdata_data <= 16'd0;
        refresh_timer          <= 8'd0;
        refresh_wait_counter   <= 2'd0;
        sdram_cke              <= 1'b1;
        sdram_dm               <= 2'b11;
        set_cmd(CMD_NOP, 13'd0, 2'd0);
        dbg_dfi_rddata         <= 16'd0;
        dbg_dfi_rddata_valid   <= 1'b0;
        dbg_dfi_rddata_en      <= 1'b0;
        wb_ctrl_ack            <= 1'b0;
        for (i = 0; i < 64; i = i + 1) begin
            mem[i] <= 16'd0;
        end
    end else begin
        wb_ctrl_ack <= wb_ctrl_cyc & wb_ctrl_stb & ~wb_ctrl_ack;
        dbg_dfi_rddata_valid <= 1'b0;
        dbg_dfi_rddata_en <= 1'b0;
        set_cmd(CMD_NOP, 13'd0, 2'd0);

        if (!init_done) begin
            case (init_state)
                ST_PWRUP: begin
                    // Datasheet 7.1: initial 200us pause after power-up.
                    if (init_counter == INIT_200US_CYCLES-1) begin
                        init_counter <= 16'd0;
                        init_state <= ST_PRECHARGE;
                    end else begin
                        init_counter <= init_counter + 1'b1;
                    end
                end

                ST_PRECHARGE: begin
                    // Precharge-all uses A10=1.
                    set_cmd(CMD_PRE, 13'h400, 2'd0);
                    init_counter <= 16'd0;
                    init_state <= ST_TRP_WAIT;
                end

                ST_TRP_WAIT: begin
                    if (init_counter == T_RP_CYCLES-1) begin
                        init_counter <= 16'd0;
                        refresh_count <= 4'd0;
                        init_state <= ST_REFRESH_CMD;
                    end else begin
                        init_counter <= init_counter + 1'b1;
                    end
                end

                ST_REFRESH_CMD: begin
                    // Datasheet 7.1: 8 CBR refresh cycles around MRS.
                    set_cmd(CMD_AR, 13'd0, 2'd0);
                    init_counter <= 16'd0;
                    init_state <= ST_TRC_WAIT;
                end

                ST_TRC_WAIT: begin
                    if (init_counter == T_RC_CYCLES-1) begin
                        init_counter <= 16'd0;
                        if (refresh_count == 4'd7) begin
                            init_state <= ST_MRS;
                        end else begin
                            refresh_count <= refresh_count + 1'b1;
                            init_state <= ST_REFRESH_CMD;
                        end
                    end else begin
                        init_counter <= init_counter + 1'b1;
                    end
                end

                ST_MRS: begin
                    set_cmd(CMD_MRS, MODE_REG, 2'd0);
                    init_counter <= 16'd0;
                    init_state <= ST_TMRD_WAIT;
                end

                ST_TMRD_WAIT: begin
                    if (init_counter == T_MRD_CYCLES-1) begin
                        init_done <= 1'b1;
                        init_counter <= 16'd0;
                        refresh_timer <= 8'd0;
                        init_state <= ST_READY;
                    end else begin
                        init_counter <= init_counter + 1'b1;
                    end
                end

                default: begin
                    init_error <= 1'b1;
                    init_state <= ST_READY;
                    init_done <= 1'b1;
                end
            endcase
        end else begin
            user_port_0_cmd_ready   <= (init_state == ST_READY) &&
                                       !pending_write &&
                                       (pending_read_latency == 0) &&
                                       !user_port_0_rdata_valid;
            user_port_0_wdata_ready <= pending_write;

            if (refresh_timer == REFRESH_INTERVAL_CYCLES-1) begin
                if (!pending_write && (pending_read_latency == 0) && !user_port_0_rdata_valid) begin
                    // Background refresh cadence matching 8K/64ms at <=85C.
                    set_cmd(CMD_AR, 13'd0, 2'd0);
                    refresh_timer <= 8'd0;
                    refresh_wait_counter <= T_RC_CYCLES-1;
                    init_state <= ST_REFRESH_RUN;
                end
            end else begin
                refresh_timer <= refresh_timer + 1'b1;
            end

            if (init_state == ST_READY) begin
                if (user_port_0_cmd_valid && user_port_0_cmd_ready) begin
                    if (user_port_0_cmd_we) begin
                        pending_write <= 1'b1;
                        pending_write_addr <= user_port_0_cmd_addr[5:0];
                        set_cmd(CMD_WRITE, {7'd0, user_port_0_cmd_addr[5:0]}, 2'd0);
                    end else begin
                        pending_read_addr <= user_port_0_cmd_addr[5:0];
                        pending_read_latency <= CAS_LATENCY[2:0];
                        dbg_dfi_rddata_en <= 1'b1;
                        set_cmd(CMD_READ, {7'd0, user_port_0_cmd_addr[5:0]}, 2'd0);
                    end
                end

                if (pending_write && user_port_0_wdata_valid && user_port_0_wdata_ready) begin
                    mem[pending_write_addr] <= user_port_0_wdata_data;
                    pending_write <= 1'b0;
                end

                if (pending_read_latency != 0) begin
                    pending_read_latency <= pending_read_latency - 1'b1;
                    if (pending_read_latency == 1) begin
                        user_port_0_rdata_data <= mem[pending_read_addr];
                        dbg_dfi_rddata <= mem[pending_read_addr];
                        user_port_0_rdata_valid <= 1'b1;
                        dbg_dfi_rddata_valid <= 1'b1;
                    end
                end

                if (user_port_0_rdata_valid && user_port_0_rdata_ready) begin
                    user_port_0_rdata_valid <= 1'b0;
                end
            end else if (init_state == ST_REFRESH_RUN) begin
                if (refresh_wait_counter == 0) begin
                    init_state <= ST_READY;
                end else begin
                    refresh_wait_counter <= refresh_wait_counter - 1'b1;
                end
            end
        end
    end
end

wire _unused_ok = &{
    1'b0,
    user_port_0_wdata_we,
    wb_ctrl_adr,
    wb_ctrl_bte,
    wb_ctrl_cti,
    wb_ctrl_dat_w,
    wb_ctrl_sel,
    wb_ctrl_we
};

endmodule

`default_nettype wire
