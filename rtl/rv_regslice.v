`default_nettype none

module rv_regslice #(
    parameter integer DATA_WIDTH = 8
) (
    input  wire                  clk,
    input  wire                  rst,
    input  wire                  s_valid,
    output wire                  s_ready,
    input  wire [DATA_WIDTH-1:0] s_data,
    output wire                  m_valid,
    input  wire                  m_ready,
    output wire [DATA_WIDTH-1:0] m_data
);

reg                  full;
reg [DATA_WIDTH-1:0] data_q;

assign s_ready = ~full;
assign m_valid = full;
assign m_data  = data_q;

always @(posedge clk) begin
    if (rst) begin
        full   <= 1'b0;
        data_q <= {DATA_WIDTH{1'b0}};
    end else begin
        if (!full && s_valid) begin
            full   <= 1'b1;
            data_q <= s_data;
        end else if (full && m_ready) begin
            full <= 1'b0;
        end
    end
end

endmodule

`default_nettype wire
