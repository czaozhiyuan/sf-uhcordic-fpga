// Multiplierless CSD Range Reduction for SF-UHCORDIC (Pure Verilog-2001)
// Supports DATA_WIDTH = 16 (Q4.12 -> F_INT=17) and DATA_WIDTH = 24 (Q4.20 -> F_INT=26).
// 2-stage pipelined architecture to keep critical path balanced for high fmax.
// Latency: 2 clock cycles. Zero DSP48, Zero BRAM.

(* use_dsp = "no" *)
module range_reduction #(
    parameter integer DATA_WIDTH = 16,
    parameter integer F_IN       = 12,
    parameter integer F_INT      = 17,
    parameter integer W_INT      = 20
)(
    input  wire                         clk,
    input  wire                         rst,
    input  wire                         valid_in,
    input  wire                         mode_in,      // 0: circular, 1: hyperbolic
    input  wire signed [DATA_WIDTH-1:0] theta_in,     // Q4.F_IN

    output reg                          valid_out,
    output reg                          mode_out,
    output reg         [F_INT-1:0]      u_out,        // Unsigned reduced angle in [0, pi/4]
    output reg                          neg_r_out,    // 1 if signed reduced angle r < 0
    output reg         [1:0]            quad_out,     // Circular quadrant {0,1,2,3}
    output reg  signed [4:0]            exp_k_out     // Hyperbolic shift exponent in [-12, 11]
);

    localparam integer W_RR     = W_INT + 4;
    localparam integer SHIFT_UP = F_INT - F_IN;

    // Exact fixed-point constants matching sim_py/golden_model.py
    localparam signed [W_RR-1:0] C_PI_DIV_4       = (DATA_WIDTH == 16) ? 102944    : 52707179;
    localparam signed [W_RR-1:0] C_PI_DIV_2       = (DATA_WIDTH == 16) ? 205887    : 105414357;
    localparam signed [W_RR-1:0] C_THREE_PI_DIV_4 = (DATA_WIDTH == 16) ? 308831    : 158121536;
    localparam signed [W_RR-1:0] C_PI             = (DATA_WIDTH == 16) ? 411775    : 210828714;

    localparam signed [W_RR-1:0] C_KLN2_M12 = (DATA_WIDTH == 16) ? -1090226 : -558195838;
    localparam signed [W_RR-1:0] C_KLN2_M11 = (DATA_WIDTH == 16) ? -999374  : -511679519;
    localparam signed [W_RR-1:0] C_KLN2_M10 = (DATA_WIDTH == 16) ? -908522  : -465163199;
    localparam signed [W_RR-1:0] C_KLN2_M9  = (DATA_WIDTH == 16) ? -817670  : -418646879;
    localparam signed [W_RR-1:0] C_KLN2_M8  = (DATA_WIDTH == 16) ? -726817  : -372130559;
    localparam signed [W_RR-1:0] C_KLN2_M7  = (DATA_WIDTH == 16) ? -635965  : -325614239;
    localparam signed [W_RR-1:0] C_KLN2_M6  = (DATA_WIDTH == 16) ? -545113  : -279097919;
    localparam signed [W_RR-1:0] C_KLN2_M5  = (DATA_WIDTH == 16) ? -454261  : -232581599;
    localparam signed [W_RR-1:0] C_KLN2_M4  = (DATA_WIDTH == 16) ? -363409  : -186065279;
    localparam signed [W_RR-1:0] C_KLN2_M3  = (DATA_WIDTH == 16) ? -272557  : -139548960;
    localparam signed [W_RR-1:0] C_KLN2_M2  = (DATA_WIDTH == 16) ? -181704  : -93032640;
    localparam signed [W_RR-1:0] C_KLN2_M1  = (DATA_WIDTH == 16) ? -90852   : -46516320;
    localparam signed [W_RR-1:0] C_KLN2_P0  = 0;
    localparam signed [W_RR-1:0] C_KLN2_P1  = (DATA_WIDTH == 16) ?  90852   :  46516320;
    localparam signed [W_RR-1:0] C_KLN2_P2  = (DATA_WIDTH == 16) ?  181704  :  93032640;
    localparam signed [W_RR-1:0] C_KLN2_P3  = (DATA_WIDTH == 16) ?  272557  :  139548960;
    localparam signed [W_RR-1:0] C_KLN2_P4  = (DATA_WIDTH == 16) ?  363409  :  186065279;
    localparam signed [W_RR-1:0] C_KLN2_P5  = (DATA_WIDTH == 16) ?  454261  :  232581599;
    localparam signed [W_RR-1:0] C_KLN2_P6  = (DATA_WIDTH == 16) ?  545113  :  279097919;
    localparam signed [W_RR-1:0] C_KLN2_P7  = (DATA_WIDTH == 16) ?  635965  :  325614239;
    localparam signed [W_RR-1:0] C_KLN2_P8  = (DATA_WIDTH == 16) ?  726817  :  372130559;
    localparam signed [W_RR-1:0] C_KLN2_P9  = (DATA_WIDTH == 16) ?  817670  :  418646879;
    localparam signed [W_RR-1:0] C_KLN2_P10 = (DATA_WIDTH == 16) ?  908522  :  465163199;
    localparam signed [W_RR-1:0] C_KLN2_P11 = (DATA_WIDTH == 16) ?  999374  :  511679519;

    // -------------------------------------------------------------------------
    // Stage 0A: Align input, CSD multiply for k (hyperbolic), threshold compare (circular)
    // -------------------------------------------------------------------------
    wire signed [W_RR-1:0] x_ext = {{(W_RR-DATA_WIDTH){theta_in[DATA_WIDTH-1]}}, theta_in};
    wire signed [W_RR-1:0] x_int = x_ext <<< SHIFT_UP;

    // CSD approximation of 1/ln(2) = 1 + 2^-1 - 2^-4 + 2^-7 - 2^-9 - 2^-12
    wire signed [W_RR-1:0] prod_s0 =
          x_int
        + (x_int >>> 1)
        - (x_int >>> 4)
        + (x_int >>> 7)
        - (x_int >>> 9)
        - (x_int >>> 12);

    wire                   prod_neg = prod_s0[W_RR-1];
    wire signed [W_RR-1:0] prod_abs = prod_neg ? (-prod_s0) : prod_s0;
    wire signed [W_RR-1:0] half_one = {{(W_RR-F_INT){1'b0}}, 1'b1, {(F_INT-1){1'b0}}};
    wire signed [W_RR-1:0] prod_rnd = prod_abs + half_one;
    wire signed [6:0]      k_mag    = $signed({1'b0, prod_rnd[F_INT +: 6]});
    wire signed [6:0]      k_raw    = prod_neg ? (-k_mag) : k_mag;

    reg signed [4:0] k_clamped;
    always @(*) begin
        if (k_raw > 7'sd11)
            k_clamped = 5'sd11;
        else if (k_raw < -7'sd12)
            k_clamped = -5'sd12;
        else
            k_clamped = k_raw[4:0];
    end

    reg [1:0]              circ_quad_comb;
    reg signed [W_RR-1:0]  circ_offset_comb;
    always @(*) begin
        if (x_int >= C_THREE_PI_DIV_4) begin
            circ_quad_comb   = 2'd2;
            circ_offset_comb = C_PI;
        end else if (x_int >= C_PI_DIV_4) begin
            circ_quad_comb   = 2'd1;
            circ_offset_comb = C_PI_DIV_2;
        end else if (x_int < -C_THREE_PI_DIV_4) begin
            circ_quad_comb   = 2'd2;
            circ_offset_comb = -C_PI;
        end else if (x_int < -C_PI_DIV_4) begin
            circ_quad_comb   = 2'd3;
            circ_offset_comb = -C_PI_DIV_2;
        end else begin
            circ_quad_comb   = 2'd0;
            circ_offset_comb = {W_RR{1'b0}};
        end
    end

    // Stage 0A pipeline registers
    reg                    valid_s0a;
    reg                    mode_s0a;
    reg signed [W_RR-1:0]  x_s0a;
    reg [1:0]              quad_s0a;
    reg signed [W_RR-1:0]  circ_offset_s0a;
    reg signed [4:0]       exp_k_s0a;

    always @(posedge clk) begin
        if (rst) begin
            valid_s0a       <= 1'b0;
            mode_s0a        <= 1'b0;
            x_s0a           <= {W_RR{1'b0}};
            quad_s0a        <= 2'd0;
            circ_offset_s0a <= {W_RR{1'b0}};
            exp_k_s0a       <= 5'sd0;
        end else begin
            valid_s0a       <= valid_in;
            mode_s0a        <= mode_in;
            x_s0a           <= x_int;
            quad_s0a        <= mode_in ? 2'd0 : circ_quad_comb;
            circ_offset_s0a <= circ_offset_comb;
            exp_k_s0a       <= mode_in ? k_clamped : 5'sd0;
        end
    end

    // -------------------------------------------------------------------------
    // Stage 0B: Select constant offset (k*ln2 or quadrant multiple of pi/2),
    //           subtract to get r, take abs to get unsigned u and neg_r
    // -------------------------------------------------------------------------
    reg signed [W_RR-1:0] k_ln2_val;
    always @(*) begin
        case (exp_k_s0a)
            -5'sd12: k_ln2_val = C_KLN2_M12;
            -5'sd11: k_ln2_val = C_KLN2_M11;
            -5'sd10: k_ln2_val = C_KLN2_M10;
            -5'sd9:  k_ln2_val = C_KLN2_M9;
            -5'sd8:  k_ln2_val = C_KLN2_M8;
            -5'sd7:  k_ln2_val = C_KLN2_M7;
            -5'sd6:  k_ln2_val = C_KLN2_M6;
            -5'sd5:  k_ln2_val = C_KLN2_M5;
            -5'sd4:  k_ln2_val = C_KLN2_M4;
            -5'sd3:  k_ln2_val = C_KLN2_M3;
            -5'sd2:  k_ln2_val = C_KLN2_M2;
            -5'sd1:  k_ln2_val = C_KLN2_M1;
             5'sd0:  k_ln2_val = C_KLN2_P0;
             5'sd1:  k_ln2_val = C_KLN2_P1;
             5'sd2:  k_ln2_val = C_KLN2_P2;
             5'sd3:  k_ln2_val = C_KLN2_P3;
             5'sd4:  k_ln2_val = C_KLN2_P4;
             5'sd5:  k_ln2_val = C_KLN2_P5;
             5'sd6:  k_ln2_val = C_KLN2_P6;
             5'sd7:  k_ln2_val = C_KLN2_P7;
             5'sd8:  k_ln2_val = C_KLN2_P8;
             5'sd9:  k_ln2_val = C_KLN2_P9;
             5'sd10: k_ln2_val = C_KLN2_P10;
             5'sd11: k_ln2_val = C_KLN2_P11;
            default: k_ln2_val = C_KLN2_P0;
        endcase
    end

    wire signed [W_RR-1:0] offset_s0b = mode_s0a ? k_ln2_val : circ_offset_s0a;
    wire signed [W_RR-1:0] r_s0b      = x_s0a - offset_s0b;
    wire                   r_neg_s0b  = r_s0b[W_RR-1];
    wire signed [W_RR-1:0] u_abs_s0b  = r_neg_s0b ? (-r_s0b) : r_s0b;

    always @(posedge clk) begin
        if (rst) begin
            valid_out <= 1'b0;
            mode_out  <= 1'b0;
            u_out     <= {F_INT{1'b0}};
            neg_r_out <= 1'b0;
            quad_out  <= 2'd0;
            exp_k_out <= 5'sd0;
        end else begin
            valid_out <= valid_s0a;
            mode_out  <= mode_s0a;
            u_out     <= u_abs_s0b[F_INT-1:0];
            neg_r_out <= r_neg_s0b;
            quad_out  <= quad_s0a;
            exp_k_out <= exp_k_s0a;
        end
    end

endmodule
