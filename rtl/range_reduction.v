// Multiplierless Range Reduction for SF-UHCORDIC (Pure Verilog-2001, v2)
// Supports 3 selectable frontends via RR_MODE:
//   RR_MODE = 0: Legacy 2-stage CSD shift-add (Latency = 2 cycles)
//   RR_MODE = 1: Exact 2-stage parallel threshold comparator (Latency = 2 cycles, k in [-12, +12])
//   RR_MODE = 2: Exact 3-stage pipelined threshold comparator (Latency = 3 cycles, high fmax)
// Zero DSP48, Zero BRAM.

(* use_dsp = "no" *)
module range_reduction #(
    parameter integer DATA_WIDTH = 16,
    parameter integer F_IN       = 12,
    parameter integer F_INT      = 17,
    parameter integer W_INT      = 20,
    parameter integer RR_MODE    = 1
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
    output reg  signed [4:0]            exp_k_out     // Hyperbolic shift exponent in [-12, +12]
);

    localparam integer W_RR     = W_INT + 4;
    localparam integer SHIFT_UP = F_INT - F_IN;

    // Exact fixed-point constants matching sim_py/golden_model.py
    localparam signed [W_RR-1:0] C_PI_DIV_4       = (DATA_WIDTH == 16) ? 102944    : 52707179;
    localparam signed [W_RR-1:0] C_PI_DIV_2       = (DATA_WIDTH == 16) ? 205887    : 105414357;
    localparam signed [W_RR-1:0] C_THREE_PI_DIV_4 = (DATA_WIDTH == 16) ? 308831    : 158121536;
    localparam signed [W_RR-1:0] C_PI             = (DATA_WIDTH == 16) ? 411775    : 210828714;

    // k * ln(2) in F_INT precision for k in [-12, +12]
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
    localparam signed [W_RR-1:0] C_KLN2_P12 = (DATA_WIDTH == 16) ?  1090226 :  558195838;

    // Exact positive thresholds t_i = ceil((i + 0.5) * ln(2) * 2^F_IN)
    // Auto-verified 0 non-nearest exponent errors across all 65,536 16-bit Q4.12 codes
    localparam [DATA_WIDTH-1:0] TH_0  = (DATA_WIDTH == 16) ? 16'd1420  : 24'd363409;
    localparam [DATA_WIDTH-1:0] TH_1  = (DATA_WIDTH == 16) ? 16'd4259  : 24'd1090227;
    localparam [DATA_WIDTH-1:0] TH_2  = (DATA_WIDTH == 16) ? 16'd7098  : 24'd1817044;
    localparam [DATA_WIDTH-1:0] TH_3  = (DATA_WIDTH == 16) ? 16'd9937  : 24'd2543862;
    localparam [DATA_WIDTH-1:0] TH_4  = (DATA_WIDTH == 16) ? 16'd12777 : 24'd3270679;
    localparam [DATA_WIDTH-1:0] TH_5  = (DATA_WIDTH == 16) ? 16'd15616 : 24'd3997497;
    localparam [DATA_WIDTH-1:0] TH_6  = (DATA_WIDTH == 16) ? 16'd18455 : 24'd4724314;
    localparam [DATA_WIDTH-1:0] TH_7  = (DATA_WIDTH == 16) ? 16'd21294 : 24'd5451132;
    localparam [DATA_WIDTH-1:0] TH_8  = (DATA_WIDTH == 16) ? 16'd24133 : 24'd6177949;
    localparam [DATA_WIDTH-1:0] TH_9  = (DATA_WIDTH == 16) ? 16'd26972 : 24'd6904767;
    localparam [DATA_WIDTH-1:0] TH_10 = (DATA_WIDTH == 16) ? 16'd29811 : 24'd7631584;
    localparam [DATA_WIDTH-1:0] TH_11 = (DATA_WIDTH == 16) ? 16'd32651 : 24'd8358402;

    // Input sign-extended and aligned to F_INT
    wire signed [W_RR-1:0] x_ext = {{(W_RR-DATA_WIDTH){theta_in[DATA_WIDTH-1]}}, theta_in};
    wire signed [W_RR-1:0] x_int = x_ext <<< SHIFT_UP;

    // Circular quadrant comparison (shared across all RR_MODE variants)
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

    // Function: k * ln(2) constant lookup
    function signed [W_RR-1:0] lookup_kln2;
        input signed [4:0] k_val;
        begin
            case (k_val)
                -5'sd12: lookup_kln2 = C_KLN2_M12;
                -5'sd11: lookup_kln2 = C_KLN2_M11;
                -5'sd10: lookup_kln2 = C_KLN2_M10;
                -5'sd9:  lookup_kln2 = C_KLN2_M9;
                -5'sd8:  lookup_kln2 = C_KLN2_M8;
                -5'sd7:  lookup_kln2 = C_KLN2_M7;
                -5'sd6:  lookup_kln2 = C_KLN2_M6;
                -5'sd5:  lookup_kln2 = C_KLN2_M5;
                -5'sd4:  lookup_kln2 = C_KLN2_M4;
                -5'sd3:  lookup_kln2 = C_KLN2_M3;
                -5'sd2:  lookup_kln2 = C_KLN2_M2;
                -5'sd1:  lookup_kln2 = C_KLN2_M1;
                 5'sd0:  lookup_kln2 = C_KLN2_P0;
                 5'sd1:  lookup_kln2 = C_KLN2_P1;
                 5'sd2:  lookup_kln2 = C_KLN2_P2;
                 5'sd3:  lookup_kln2 = C_KLN2_P3;
                 5'sd4:  lookup_kln2 = C_KLN2_P4;
                 5'sd5:  lookup_kln2 = C_KLN2_P5;
                 5'sd6:  lookup_kln2 = C_KLN2_P6;
                 5'sd7:  lookup_kln2 = C_KLN2_P7;
                 5'sd8:  lookup_kln2 = C_KLN2_P8;
                 5'sd9:  lookup_kln2 = C_KLN2_P9;
                 5'sd10: lookup_kln2 = C_KLN2_P10;
                 5'sd11: lookup_kln2 = C_KLN2_P11;
                 5'sd12: lookup_kln2 = C_KLN2_P12;
                default: lookup_kln2 = C_KLN2_P0;
            endcase
        end
    endfunction

    // Function: priority encode 12-bit thermometer code into unsigned 4-bit k_mag
    function [3:0] encode_thermo12;
        input [11:0] t;
        begin
            if      (t[11]) encode_thermo12 = 4'd12;
            else if (t[10]) encode_thermo12 = 4'd11;
            else if (t[9])  encode_thermo12 = 4'd10;
            else if (t[8])  encode_thermo12 = 4'd9;
            else if (t[7])  encode_thermo12 = 4'd8;
            else if (t[6])  encode_thermo12 = 4'd7;
            else if (t[5])  encode_thermo12 = 4'd6;
            else if (t[4])  encode_thermo12 = 4'd5;
            else if (t[3])  encode_thermo12 = 4'd4;
            else if (t[2])  encode_thermo12 = 4'd3;
            else if (t[1])  encode_thermo12 = 4'd2;
            else if (t[0])  encode_thermo12 = 4'd1;
            else            encode_thermo12 = 4'd0;
        end
    endfunction

    generate
        if (RR_MODE == 0) begin : gen_rr_csd
            // Legacy 2-stage CSD shift-add (for direct comparison)
            wire signed [W_RR-1:0] prod_s0 =
                  x_int + (x_int >>> 1) - (x_int >>> 4)
                + (x_int >>> 7) - (x_int >>> 9) - (x_int >>> 12);
            wire                   prod_neg = prod_s0[W_RR-1];
            wire signed [W_RR-1:0] prod_abs = prod_neg ? (-prod_s0) : prod_s0;
            wire signed [W_RR-1:0] half_one = {{(W_RR-F_INT){1'b0}}, 1'b1, {(F_INT-1){1'b0}}};
            wire signed [W_RR-1:0] prod_rnd = prod_abs + half_one;
            wire signed [6:0]      k_mag    = $signed({1'b0, prod_rnd[F_INT +: 6]});
            wire signed [6:0]      k_raw    = prod_neg ? (-k_mag) : k_mag;
            wire signed [4:0]      k_clamped =
                (k_raw > 7'sd11) ? 5'sd11 :
                (k_raw < -7'sd12) ? -5'sd12 : k_raw[4:0];

            reg                    valid_s0a, mode_s0a;
            reg signed [W_RR-1:0]  x_s0a, circ_offset_s0a;
            reg [1:0]              quad_s0a;
            reg signed [4:0]       exp_k_s0a;

            always @(posedge clk) begin
                if (rst) begin
                    valid_s0a <= 1'b0; mode_s0a <= 1'b0; x_s0a <= 0;
                    quad_s0a <= 2'd0; circ_offset_s0a <= 0; exp_k_s0a <= 5'sd0;
                end else begin
                    valid_s0a <= valid_in; mode_s0a <= mode_in; x_s0a <= x_int;
                    quad_s0a <= mode_in ? 2'd0 : circ_quad_comb;
                    circ_offset_s0a <= circ_offset_comb;
                    exp_k_s0a <= mode_in ? k_clamped : 5'sd0;
                end
            end

            wire signed [W_RR-1:0] offset_s0b = mode_s0a ? lookup_kln2(exp_k_s0a) : circ_offset_s0a;
            wire signed [W_RR-1:0] r_s0b      = x_s0a - offset_s0b;
            wire                   r_neg_s0b  = r_s0b[W_RR-1];
            wire signed [W_RR-1:0] u_abs_s0b  = r_neg_s0b ? (-r_s0b) : r_s0b;

            always @(posedge clk) begin
                if (rst) begin
                    valid_out <= 1'b0; mode_out <= 1'b0; u_out <= 0;
                    neg_r_out <= 1'b0; quad_out <= 2'd0; exp_k_out <= 5'sd0;
                end else begin
                    valid_out <= valid_s0a; mode_out <= mode_s0a;
                    u_out <= u_abs_s0b[F_INT-1:0]; neg_r_out <= r_neg_s0b;
                    quad_out <= quad_s0a; exp_k_out <= exp_k_s0a;
                end
            end
        end else if (RR_MODE == 1) begin : gen_rr_thresh_2stg
            // Exact 2-stage parallel threshold comparator (zero CSD adder chain, k in [-12, +12])
            wire                  th_neg = theta_in[DATA_WIDTH-1];
            wire [DATA_WIDTH-1:0] th_abs = th_neg ? (~theta_in + {{(DATA_WIDTH-1){1'b0}}, 1'b1}) : theta_in;

            wire [11:0] thermo;
            assign thermo[0]  = (th_abs >= TH_0);
            assign thermo[1]  = (th_abs >= TH_1);
            assign thermo[2]  = (th_abs >= TH_2);
            assign thermo[3]  = (th_abs >= TH_3);
            assign thermo[4]  = (th_abs >= TH_4);
            assign thermo[5]  = (th_abs >= TH_5);
            assign thermo[6]  = (th_abs >= TH_6);
            assign thermo[7]  = (th_abs >= TH_7);
            assign thermo[8]  = (th_abs >= TH_8);
            assign thermo[9]  = (th_abs >= TH_9);
            assign thermo[10] = (th_abs >= TH_10);
            assign thermo[11] = (th_abs >= TH_11);

            wire [3:0]        k_mag    = encode_thermo12(thermo);
            wire signed [4:0] k_signed = th_neg ? (-$signed({1'b0, k_mag})) : $signed({1'b0, k_mag});

            reg                    valid_s0a, mode_s0a;
            reg signed [W_RR-1:0]  x_s0a, circ_offset_s0a;
            reg [1:0]              quad_s0a;
            reg signed [4:0]       exp_k_s0a;

            always @(posedge clk) begin
                if (rst) begin
                    valid_s0a <= 1'b0; mode_s0a <= 1'b0; x_s0a <= 0;
                    quad_s0a <= 2'd0; circ_offset_s0a <= 0; exp_k_s0a <= 5'sd0;
                end else begin
                    valid_s0a <= valid_in; mode_s0a <= mode_in; x_s0a <= x_int;
                    quad_s0a <= mode_in ? 2'd0 : circ_quad_comb;
                    circ_offset_s0a <= circ_offset_comb;
                    exp_k_s0a <= mode_in ? k_signed : 5'sd0;
                end
            end

            wire signed [W_RR-1:0] offset_s0b = mode_s0a ? lookup_kln2(exp_k_s0a) : circ_offset_s0a;
            wire signed [W_RR-1:0] r_s0b      = x_s0a - offset_s0b;
            wire                   r_neg_s0b  = r_s0b[W_RR-1];
            wire signed [W_RR-1:0] u_abs_s0b  = r_neg_s0b ? (-r_s0b) : r_s0b;

            always @(posedge clk) begin
                if (rst) begin
                    valid_out <= 1'b0; mode_out <= 1'b0; u_out <= 0;
                    neg_r_out <= 1'b0; quad_out <= 2'd0; exp_k_out <= 5'sd0;
                end else begin
                    valid_out <= valid_s0a; mode_out <= mode_s0a;
                    u_out <= u_abs_s0b[F_INT-1:0]; neg_r_out <= r_neg_s0b;
                    quad_out <= quad_s0a; exp_k_out <= exp_k_s0a;
                end
            end
        end else begin : gen_rr_thresh_3stg
            // Exact 3-stage pipelined threshold comparator (ultra-shallow stages for peak fmax)
            // Stage 0A: abs + parallel threshold compare + circular quadrant compare
            wire                  th_neg = theta_in[DATA_WIDTH-1];
            wire [DATA_WIDTH-1:0] th_abs = th_neg ? (~theta_in + {{(DATA_WIDTH-1){1'b0}}, 1'b1}) : theta_in;

            wire [11:0] thermo;
            assign thermo[0]  = (th_abs >= TH_0);
            assign thermo[1]  = (th_abs >= TH_1);
            assign thermo[2]  = (th_abs >= TH_2);
            assign thermo[3]  = (th_abs >= TH_3);
            assign thermo[4]  = (th_abs >= TH_4);
            assign thermo[5]  = (th_abs >= TH_5);
            assign thermo[6]  = (th_abs >= TH_6);
            assign thermo[7]  = (th_abs >= TH_7);
            assign thermo[8]  = (th_abs >= TH_8);
            assign thermo[9]  = (th_abs >= TH_9);
            assign thermo[10] = (th_abs >= TH_10);
            assign thermo[11] = (th_abs >= TH_11);

            reg                    valid_s0a, mode_s0a, th_neg_s0a;
            reg [11:0]             thermo_s0a;
            reg signed [W_RR-1:0]  x_s0a, circ_offset_s0a;
            reg [1:0]              quad_s0a;

            always @(posedge clk) begin
                if (rst) begin
                    valid_s0a <= 1'b0; mode_s0a <= 1'b0; th_neg_s0a <= 1'b0;
                    thermo_s0a <= 12'd0; x_s0a <= 0; quad_s0a <= 2'd0; circ_offset_s0a <= 0;
                end else begin
                    valid_s0a <= valid_in; mode_s0a <= mode_in; th_neg_s0a <= th_neg;
                    thermo_s0a <= thermo; x_s0a <= x_int;
                    quad_s0a <= mode_in ? 2'd0 : circ_quad_comb;
                    circ_offset_s0a <= circ_offset_comb;
                end
            end

            // Stage 0B: Encode k + k*ln2 lookup + subtract r = x - offset
            wire [3:0]             k_mag_s0b  = encode_thermo12(thermo_s0a);
            wire signed [4:0]      k_s0b      = mode_s0a ? (th_neg_s0a ? (-$signed({1'b0, k_mag_s0b})) : $signed({1'b0, k_mag_s0b})) : 5'sd0;
            wire signed [W_RR-1:0] offset_s0b = mode_s0a ? lookup_kln2(k_s0b) : circ_offset_s0a;
            wire signed [W_RR-1:0] r_s0b      = x_s0a - offset_s0b;

            reg                    valid_s0b, mode_s0b;
            reg signed [W_RR-1:0]  r_reg_s0b;
            reg [1:0]              quad_s0b;
            reg signed [4:0]       exp_k_s0b;

            always @(posedge clk) begin
                if (rst) begin
                    valid_s0b <= 1'b0; mode_s0b <= 1'b0; r_reg_s0b <= 0;
                    quad_s0b <= 2'd0; exp_k_s0b <= 5'sd0;
                end else begin
                    valid_s0b <= valid_s0a; mode_s0b <= mode_s0a; r_reg_s0b <= r_s0b;
                    quad_s0b <= quad_s0a; exp_k_s0b <= k_s0b;
                end
            end

            // Stage 0C: Absolute value u = |r| and sign flag neg_r
            wire                   r_neg_s0c = r_reg_s0b[W_RR-1];
            wire signed [W_RR-1:0] u_abs_s0c = r_neg_s0c ? (-r_reg_s0b) : r_reg_s0b;

            always @(posedge clk) begin
                if (rst) begin
                    valid_out <= 1'b0; mode_out <= 1'b0; u_out <= 0;
                    neg_r_out <= 1'b0; quad_out <= 2'd0; exp_k_out <= 5'sd0;
                end else begin
                    valid_out <= valid_s0b; mode_out <= mode_s0b;
                    u_out <= u_abs_s0c[F_INT-1:0]; neg_r_out <= r_neg_s0c;
                    quad_out <= quad_s0b; exp_k_out <= exp_k_s0b;
                end
            end
        end
    endgenerate

endmodule
