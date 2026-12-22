// Scaling-Free Unified Hybrid CORDIC Core (SF-UHCORDIC) - Pure Verilog-2001
//
// Features:
//  - Unified circular (mode=0) & hyperbolic (mode=1) multiplierless datapath
//  - Zero DSP48E1 and Zero BRAM (enforced via use_dsp="no", rom_style="distributed")
//  - Centered coarse distributed LUT6 + Radix-4 Booth/SD Z-path-free 2nd-order Taylor micro-rotations
//  - Automatic 2nd-order term pruning when 2*j - 1 > F_INT
//  - Reduced-domain error-bias-aware rounding before sign/quadrant recovery
//  - Supports DATA_WIDTH=16 (M=5, K=4, G=3, Latency=8 cycles)
//    and      DATA_WIDTH=24 (M=6, K=8, G=4, Latency=12 cycles)

(* use_dsp = "no" *)
(* rom_style = "distributed" *)
module sf_uhcordic_core #(
    parameter integer DATA_WIDTH = 16, // 16 or 24
    parameter integer RR_MODE    = 1   // 0: CSD 2-stg (8 cyc), 1: Thresh 2-stg (8 cyc), 2: Thresh 3-stg (9 cyc)
)(
    input  wire                         clk,
    input  wire                         rst,
    input  wire                         valid_in,
    input  wire                         mode_in,     // 0: circular, 1: hyperbolic
    input  wire signed [DATA_WIDTH-1:0] theta_in,    // Q4.(DATA_WIDTH-4)

    output reg                          valid_out,
    output reg  signed [DATA_WIDTH-1:0] x_out,       // Q2.(DATA_WIDTH-2): cos or cosh(r)
    output reg  signed [DATA_WIDTH-1:0] y_out,       // Q2.(DATA_WIDTH-2): sin or sinh(r)
    output reg  signed [4:0]            exp_k_out    // 0 (circ) or k in [-12,11] (hyp)
);

    // Derived architecture parameters
    localparam integer F_IN     = (DATA_WIDTH == 16) ? 12 : 20;
    localparam integer F_OUT    = (DATA_WIDTH == 16) ? 14 : 22;
    localparam integer G_BITS   = (DATA_WIDTH == 16) ? 3  : 4;
    localparam integer F_INT    = F_OUT + G_BITS;         // 17 (16b) or 26 (24b)
    localparam integer W_INT    = 3 + F_INT;              // 20 (16b) or 29 (24b)
    localparam integer M_BITS   = (DATA_WIDTH == 16) ? 5  : 6;
    localparam integer K_STAGES = (DATA_WIDTH == 16) ? 4  : 8;
    localparam integer REM_BITS = F_INT - M_BITS;         // 12 (16b) or 20 (24b)

    // Calibrated reduced-domain rounding biases (half_lsb + static bias)
    localparam signed [W_INT-1:0] BIAS_CIRC_X = (DATA_WIDTH == 16) ? 20'sd3 : 29'sd7;
    localparam signed [W_INT-1:0] BIAS_CIRC_Y = (DATA_WIDTH == 16) ? 20'sd3 : 29'sd6;
    localparam signed [W_INT-1:0] BIAS_HYP_X  = (DATA_WIDTH == 16) ? 20'sd4 : 29'sd9;
    localparam signed [W_INT-1:0] BIAS_HYP_Y  = (DATA_WIDTH == 16) ? 20'sd4 : 29'sd8;

    // -------------------------------------------------------------------------
    // Stage 0 (2 cycles): Multiplierless CSD Range Reduction
    // -------------------------------------------------------------------------
    wire             valid_rr;
    wire             mode_rr;
    wire [F_INT-1:0] u_rr;
    wire             neg_r_rr;
    wire [1:0]       quad_rr;
    wire signed [4:0] exp_k_rr;

    range_reduction #(
        .DATA_WIDTH (DATA_WIDTH),
        .F_IN       (F_IN),
        .F_INT      (F_INT),
        .W_INT      (W_INT),
        .RR_MODE    (RR_MODE)
    ) u_range_red (
        .clk       (clk),
        .rst       (rst),
        .valid_in  (valid_in),
        .mode_in   (mode_in),
        .theta_in  (theta_in),
        .valid_out (valid_rr),
        .mode_out  (mode_rr),
        .u_out     (u_rr),
        .neg_r_out (neg_r_rr),
        .quad_out  (quad_rr),
        .exp_k_out (exp_k_rr)
    );

    // -------------------------------------------------------------------------
    // Stage 1 (1 cycle): Distributed Coarse LUT + Centered Residual Booth Recoding
    // -------------------------------------------------------------------------
    wire [M_BITS-1:0]   coarse_idx = u_rr[F_INT-1 -: M_BITS];
    wire [M_BITS:0]     rom_addr   = {mode_rr, coarse_idx};
    wire signed [W_INT-1:0] rom_x0;
    wire signed [W_INT-1:0] rom_y0;

    generate
        if (DATA_WIDTH == 16) begin : gen_rom16
            coarse_rom_16bit u_rom (
                .addr   (rom_addr),
                .x0_out (rom_x0),
                .y0_out (rom_y0)
            );
        end else begin : gen_rom24
            coarse_rom_24bit u_rom (
                .addr   (rom_addr),
                .x0_out (rom_x0),
                .y0_out (rom_y0)
            );
        end
    endgenerate

    // Centered residual delta = rem_raw - 2^(REM_BITS-1) -> simply flip MSB!
    wire [REM_BITS-1:0] rem_raw      = u_rr[REM_BITS-1:0];
    wire [REM_BITS-1:0] delta_twos   = {~rem_raw[REM_BITS-1], rem_raw[REM_BITS-2:0]};

    // Pad 2 zero bits at LSB so Booth triplets for all K stages are cleanly indexed
    wire [REM_BITS+1:0] delta_padded = {delta_twos, 2'b00};

    // Radix-4 Booth recoding: d_k in {-2, -1, 0, +1, +2} encoded as 3-bit signed
    wire signed [2:0] booth_d_comb [0:K_STAGES-1];
    genvar gk;
    generate
        for (gk = 0; gk < K_STAGES; gk = gk + 1) begin : gen_booth
            // k = gk + 1; triplet indices from MSB of delta_twos: (2*gk, 2*gk+1, 2*gk+2)
            wire b_hi   = delta_padded[REM_BITS + 1 - (2 * gk)];
            wire b_lo   = delta_padded[REM_BITS + 1 - (2 * gk + 1)];
            wire b_prev = delta_padded[REM_BITS + 1 - (2 * gk + 2)];
            // d = -2*b_hi + b_lo + b_prev
            wire signed [2:0] t_hi   = b_hi   ? -3'sd2 : 3'sd0;
            wire signed [2:0] t_lo   = b_lo   ?  3'sd1 : 3'sd0;
            wire signed [2:0] t_prev = b_prev ?  3'sd1 : 3'sd0;
            assign booth_d_comb[gk] = t_hi + t_lo + t_prev;
        end
    endgenerate

    // Pipeline arrays across micro-rotation stages [0 .. K_STAGES]
    reg signed [W_INT-1:0] x_pipe     [0:K_STAGES];
    reg signed [W_INT-1:0] y_pipe     [0:K_STAGES];
    reg                    valid_pipe [0:K_STAGES];
    reg                    mode_pipe  [0:K_STAGES];
    reg                    neg_r_pipe [0:K_STAGES];
    reg        [1:0]       quad_pipe  [0:K_STAGES];
    reg signed [4:0]       exp_k_pipe [0:K_STAGES];
    // Remaining Booth digits carried through pipeline: packed 3*K_STAGES bits
    reg [3*K_STAGES-1:0]   d_bus_pipe [0:K_STAGES];

    wire [3*K_STAGES-1:0]  d_bus_init;
    generate
        for (gk = 0; gk < K_STAGES; gk = gk + 1) begin : gen_pack_d
            assign d_bus_init[3*gk +: 3] = booth_d_comb[gk];
        end
    endgenerate

    // Register Stage 1 outputs into pipe index 0
    always @(posedge clk) begin
        if (rst) begin
            x_pipe[0]     <= {W_INT{1'b0}};
            y_pipe[0]     <= {W_INT{1'b0}};
            valid_pipe[0] <= 1'b0;
            mode_pipe[0]  <= 1'b0;
            neg_r_pipe[0] <= 1'b0;
            quad_pipe[0]  <= 2'd0;
            exp_k_pipe[0] <= 5'sd0;
            d_bus_pipe[0] <= {(3*K_STAGES){1'b0}};
        end else begin
            x_pipe[0]     <= rom_x0;
            y_pipe[0]     <= rom_y0;
            valid_pipe[0] <= valid_rr;
            mode_pipe[0]  <= mode_rr;
            neg_r_pipe[0] <= neg_r_rr;
            quad_pipe[0]  <= quad_rr;
            exp_k_pipe[0] <= exp_k_rr;
            d_bus_pipe[0] <= d_bus_init;
        end
    end

    // -------------------------------------------------------------------------
    // Stages 2 .. K+1 (K cycles): Uniform Radix-4 Scaling-Free Micro-Rotations
    // -------------------------------------------------------------------------
    genvar gs;
    generate
        for (gs = 0; gs < K_STAGES; gs = gs + 1) begin : gen_micro
            localparam integer J_IDX   = M_BITS + 2 * (gs + 1);
            localparam integer SH1_D1  = J_IDX;
            localparam integer SH1_D2  = J_IDX - 1;
            localparam integer SH2_D1  = 2 * J_IDX + 1;
            localparam integer SH2_D2  = 2 * J_IDX - 1;

            wire signed [W_INT-1:0] xc = x_pipe[gs];
            wire signed [W_INT-1:0] yc = y_pipe[gs];
            wire                    mc = mode_pipe[gs];
            wire signed [2:0]       dk = d_bus_pipe[gs][3*gs +: 3];

            wire is_zero = (dk == 3'sd0);
            wire is_neg  = dk[2];
            wire is_two  = (dk == 3'sd2) || (dk == -3'sd2);

            // First-order shifted terms
            wire signed [W_INT-1:0] x1_mag = is_two ? (xc >>> SH1_D2) : (xc >>> SH1_D1);
            wire signed [W_INT-1:0] y1_mag = is_two ? (yc >>> SH1_D2) : (yc >>> SH1_D1);
            wire signed [W_INT-1:0] x1_s   = is_zero ? {W_INT{1'b0}} : (is_neg ? (-x1_mag) : x1_mag);
            wire signed [W_INT-1:0] y1_s   = is_zero ? {W_INT{1'b0}} : (is_neg ? (-y1_mag) : y1_mag);

            // Second-order shifted terms with automatic compile-time pruning
            wire signed [W_INT-1:0] x2_d1  = (SH2_D1 <= F_INT) ? (xc >>> SH2_D1) : {W_INT{1'b0}};
            wire signed [W_INT-1:0] x2_d2  = (SH2_D2 <= F_INT) ? (xc >>> SH2_D2) : {W_INT{1'b0}};
            wire signed [W_INT-1:0] y2_d1  = (SH2_D1 <= F_INT) ? (yc >>> SH2_D1) : {W_INT{1'b0}};
            wire signed [W_INT-1:0] y2_d2  = (SH2_D2 <= F_INT) ? (yc >>> SH2_D2) : {W_INT{1'b0}};

            wire signed [W_INT-1:0] x2_s   = is_zero ? {W_INT{1'b0}} : (is_two ? x2_d2 : x2_d1);
            wire signed [W_INT-1:0] y2_s   = is_zero ? {W_INT{1'b0}} : (is_two ? y2_d2 : y2_d1);

            // Unified circular (mc=0, mu=+1) / hyperbolic (mc=1, mu=-1) update
            // In the final micro-rotation stage (where 2nd-order term is pruned),
            // fold reduced-domain bias-aware rounding offset directly into the adder
            // to balance the output stage critical path with zero extra latency.
            wire signed [W_INT-1:0] bx_last = (gs == K_STAGES - 1) ? (mc ? BIAS_HYP_X : BIAS_CIRC_X) : {W_INT{1'b0}};
            wire signed [W_INT-1:0] by_last = (gs == K_STAGES - 1) ? (mc ? BIAS_HYP_Y : BIAS_CIRC_Y) : {W_INT{1'b0}};
            wire signed [W_INT-1:0] x_nxt   = mc ? (xc + x2_s + y1_s + bx_last) : (xc - x2_s - y1_s + bx_last);
            wire signed [W_INT-1:0] y_nxt   = mc ? (yc + y2_s + x1_s + by_last) : (yc - y2_s + x1_s + by_last);

            always @(posedge clk) begin
                if (rst) begin
                    x_pipe[gs+1]     <= {W_INT{1'b0}};
                    y_pipe[gs+1]     <= {W_INT{1'b0}};
                    valid_pipe[gs+1] <= 1'b0;
                    mode_pipe[gs+1]  <= 1'b0;
                    neg_r_pipe[gs+1] <= 1'b0;
                    quad_pipe[gs+1]  <= 2'd0;
                    exp_k_pipe[gs+1] <= 5'sd0;
                    d_bus_pipe[gs+1] <= {(3*K_STAGES){1'b0}};
                end else begin
                    x_pipe[gs+1]     <= x_nxt;
                    y_pipe[gs+1]     <= y_nxt;
                    valid_pipe[gs+1] <= valid_pipe[gs];
                    mode_pipe[gs+1]  <= mode_pipe[gs];
                    neg_r_pipe[gs+1] <= neg_r_pipe[gs];
                    quad_pipe[gs+1]  <= quad_pipe[gs];
                    exp_k_pipe[gs+1] <= exp_k_pipe[gs];
                    d_bus_pipe[gs+1] <= d_bus_pipe[gs];
                end
            end
        end
    endgenerate

    // -------------------------------------------------------------------------
    // Stage K+2 (1 cycle): Collapsed Swap + Single-Carry Negation & Saturation
    // -------------------------------------------------------------------------
    wire signed [W_INT-1:0] xf_in = x_pipe[K_STAGES];
    wire signed [W_INT-1:0] yf_in = y_pipe[K_STAGES];
    wire                    mf_in = mode_pipe[K_STAGES];
    wire                    nf_in = neg_r_pipe[K_STAGES];
    wire        [1:0]       qf_in = quad_pipe[K_STAGES];

    // Bias was already added in stage K_STAGES-1; shift is pure wire
    wire signed [W_INT-G_BITS-1:0] x_rnd = xf_in[W_INT-1:G_BITS];
    wire signed [W_INT-G_BITS-1:0] y_rnd = yf_in[W_INT-1:G_BITS];

    // Collapse symmetry (nf_in) and circular quadrant (qf_in) into 1 swap + 1 negate
    wire swap_xy = (!mf_in) && qf_in[0];
    wire neg_x   = (!mf_in) && ((qf_in == 2'd1 && !nf_in) || (qf_in == 2'd2) || (qf_in == 2'd3 && nf_in));
    wire neg_y   = mf_in ? nf_in :
                   ((qf_in == 2'd0 && nf_in) || (qf_in == 2'd2 && !nf_in) || (qf_in == 2'd3));

    wire signed [W_INT-G_BITS-1:0] x_pre  = swap_xy ? y_rnd : x_rnd;
    wire signed [W_INT-G_BITS-1:0] y_pre  = swap_xy ? x_rnd : y_rnd;
    wire signed [W_INT-G_BITS-1:0] x_quad = neg_x ? (-x_pre) : x_pre;
    wire signed [W_INT-G_BITS-1:0] y_quad = neg_y ? (-y_pre) : y_pre;

    // Fast MSB overflow saturation check to signed DATA_WIDTH bits
    localparam integer W_Q = W_INT - G_BITS; // DATA_WIDTH + 1
    wire signed [DATA_WIDTH-1:0] x_sat =
        (x_quad[W_Q-1:DATA_WIDTH-1] == 2'b01) ? {1'b0, {(DATA_WIDTH-1){1'b1}}} :
        (x_quad[W_Q-1:DATA_WIDTH-1] == 2'b10) ? {1'b1, {(DATA_WIDTH-1){1'b0}}} :
        x_quad[DATA_WIDTH-1:0];

    wire signed [DATA_WIDTH-1:0] y_sat =
        (y_quad[W_Q-1:DATA_WIDTH-1] == 2'b01) ? {1'b0, {(DATA_WIDTH-1){1'b1}}} :
        (y_quad[W_Q-1:DATA_WIDTH-1] == 2'b10) ? {1'b1, {(DATA_WIDTH-1){1'b0}}} :
        y_quad[DATA_WIDTH-1:0];

    always @(posedge clk) begin
        if (rst) begin
            valid_out <= 1'b0;
            x_out     <= {DATA_WIDTH{1'b0}};
            y_out     <= {DATA_WIDTH{1'b0}};
            exp_k_out <= 5'sd0;
        end else begin
            valid_out <= valid_pipe[K_STAGES];
            x_out     <= x_sat;
            y_out     <= y_sat;
            exp_k_out <= exp_k_pipe[K_STAGES];
        end
    end

endmodule
