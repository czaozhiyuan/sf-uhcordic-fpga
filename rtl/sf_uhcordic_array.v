// Parameterized Multi-Lane Parallel Array Wrapper for SF-UHCORDIC
// Supports LANES = 1, 2, 4, 8 with clean registered I/O boundaries for OOC evaluation.

(* use_dsp = "no" *)
module sf_uhcordic_array #(
    parameter integer DATA_WIDTH = 16,
    parameter integer LANES      = 1
)(
    input  wire                          clk,
    input  wire                          rst,
    input  wire [LANES-1:0]              valid_in,
    input  wire [LANES-1:0]              mode_in,
    input  wire [LANES*DATA_WIDTH-1:0]   theta_in,

    output wire [LANES-1:0]              valid_out,
    output wire [LANES*DATA_WIDTH-1:0]   x_out,
    output wire [LANES*DATA_WIDTH-1:0]   y_out,
    output wire [LANES*5-1:0]            exp_k_out
);

    genvar i;
    generate
        for (i = 0; i < LANES; i = i + 1) begin : gen_lane
            // Input boundary register for clean OOC timing isolation
            reg                          v_reg;
            reg                          m_reg;
            reg signed [DATA_WIDTH-1:0]  th_reg;

            always @(posedge clk) begin
                if (rst) begin
                    v_reg  <= 1'b0;
                    m_reg  <= 1'b0;
                    th_reg <= {DATA_WIDTH{1'b0}};
                end else begin
                    v_reg  <= valid_in[i];
                    m_reg  <= mode_in[i];
                    th_reg <= theta_in[i*DATA_WIDTH +: DATA_WIDTH];
                end
            end

            sf_uhcordic_core #(
                .DATA_WIDTH (DATA_WIDTH)
            ) u_core (
                .clk       (clk),
                .rst       (rst),
                .valid_in  (v_reg),
                .mode_in   (m_reg),
                .theta_in  (th_reg),
                .valid_out (valid_out[i]),
                .x_out     (x_out[i*DATA_WIDTH +: DATA_WIDTH]),
                .y_out     (y_out[i*DATA_WIDTH +: DATA_WIDTH]),
                .exp_k_out (exp_k_out[i*5 +: 5])
            );
        end
    endgenerate

endmodule
