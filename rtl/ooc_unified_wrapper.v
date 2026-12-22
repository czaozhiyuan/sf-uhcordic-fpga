// Unified Registered-Boundary OOC Test Wrapper for Fair 6-Config Comparison Matrix
// Ensures 100% identical input/output register boundaries, 0 unconstrained input paths,
// and identical SAIF hierarchy across all compared architectures:
//   ARCH_SEL = 0 : Config A - Pre-scaled Unified CORDIC (21 core + 1 wrap = 22 cyc)
//   ARCH_SEL = 1 : Config B/C - PWL-64 LUT (5 core + 1 wrap = 6 cyc; B=DSP/BRAM, C=0-DSP/0-BRAM)
//   ARCH_SEL = 2 : Config D - SF-UHCORDIC CSD 8-cyc (8 core + 1 wrap = 9 cyc)
//   ARCH_SEL = 3 : Config E - SF-UHCORDIC Threshold 8-cyc (8 core + 1 wrap = 9 cyc)
//   ARCH_SEL = 4 : Config F - SF-UHCORDIC Pipelined Threshold 9-cyc (9 core + 1 wrap = 10 cyc)

module ooc_unified_wrapper #(
    parameter integer ARCH_SEL   = 3,
    parameter integer DATA_WIDTH = 16
)(
    input  wire                         clk,
    input  wire                         rst,
    input  wire                         valid_in,
    input  wire                         mode_in,
    input  wire signed [DATA_WIDTH-1:0] theta_in,

    output wire                         valid_out,
    output wire signed [DATA_WIDTH-1:0] x_out,
    output wire signed [DATA_WIDTH-1:0] y_out,
    output wire signed [4:0]            exp_k_out
);

    // Identical 1-cycle input boundary registers for ALL architectures
    reg                         v_reg;
    reg                         m_reg;
    reg signed [DATA_WIDTH-1:0] th_reg;

    always @(posedge clk) begin
        if (rst) begin
            v_reg  <= 1'b0;
            m_reg  <= 1'b0;
            th_reg <= {DATA_WIDTH{1'b0}};
        end else begin
            v_reg  <= valid_in;
            m_reg  <= mode_in;
            th_reg <= theta_in;
        end
    end

    generate
        if (ARCH_SEL == 0) begin : gen_arch_a
            baseline_prescaled_cordic #(.DATA_WIDTH(DATA_WIDTH), .RR_MODE(1)) u_core (
                .clk(clk), .rst(rst), .valid_in(v_reg), .mode_in(m_reg), .theta_in(th_reg),
                .valid_out(valid_out), .x_out(x_out), .y_out(y_out), .exp_k_out(exp_k_out)
            );
        end else if (ARCH_SEL == 1) begin : gen_arch_bc
            baseline_pwl_lut #(.DATA_WIDTH(DATA_WIDTH)) u_core (
                .clk(clk), .rst(rst), .valid_in(v_reg), .mode_in(m_reg), .theta_in(th_reg),
                .valid_out(valid_out), .x_out(x_out), .y_out(y_out), .exp_k_out(exp_k_out)
            );
        end else if (ARCH_SEL == 2) begin : gen_arch_d
            sf_uhcordic_core #(.DATA_WIDTH(DATA_WIDTH), .RR_MODE(0)) u_core (
                .clk(clk), .rst(rst), .valid_in(v_reg), .mode_in(m_reg), .theta_in(th_reg),
                .valid_out(valid_out), .x_out(x_out), .y_out(y_out), .exp_k_out(exp_k_out)
            );
        end else if (ARCH_SEL == 3) begin : gen_arch_e
            sf_uhcordic_core #(.DATA_WIDTH(DATA_WIDTH), .RR_MODE(1)) u_core (
                .clk(clk), .rst(rst), .valid_in(v_reg), .mode_in(m_reg), .theta_in(th_reg),
                .valid_out(valid_out), .x_out(x_out), .y_out(y_out), .exp_k_out(exp_k_out)
            );
        end else begin : gen_arch_f
            sf_uhcordic_core #(.DATA_WIDTH(DATA_WIDTH), .RR_MODE(2)) u_core (
                .clk(clk), .rst(rst), .valid_in(v_reg), .mode_in(m_reg), .theta_in(th_reg),
                .valid_out(valid_out), .x_out(x_out), .y_out(y_out), .exp_k_out(exp_k_out)
            );
        end
    endgenerate

endmodule
