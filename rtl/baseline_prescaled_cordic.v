// Strong Baseline A: Pre-Scaled Unified Circular/Hyperbolic Pipelined CORDIC (0 DSP48, 0 BRAM)
// Pre-loads scale factor K_c^-1 = 0.607253 (circular) or K_h^-1 = 1.207497 (hyperbolic)
// directly into x_0, eliminating the 2 post-scaling DSP48 multipliers and 1 pipeline stage.
// Shares identical exact threshold range_reduction (RR_MODE=1, 2 cycles).
// Total Core Latency: 2 (RR) + 18 (CORDIC stages) + 1 (Round+Quad) = 21 cycles.

(* use_dsp = "no" *)
module baseline_prescaled_cordic #(
    parameter integer DATA_WIDTH = 16,
    parameter integer RR_MODE    = 1
)(
    input  wire                         clk,
    input  wire                         rst,
    input  wire                         valid_in,
    input  wire                         mode_in,
    input  wire signed [DATA_WIDTH-1:0] theta_in,

    output reg                          valid_out,
    output reg  signed [DATA_WIDTH-1:0] x_out,
    output reg  signed [DATA_WIDTH-1:0] y_out,
    output reg  signed [4:0]            exp_k_out
);

    localparam integer F_IN   = 12;
    localparam integer F_OUT  = 14;
    localparam integer G_BITS = 3;
    localparam integer F_INT  = 17;
    localparam integer W_INT  = 20;
    localparam integer N_STG  = 18;

    // Pre-scaled initial x_0 in Q3.17 (eliminates post-scaling multipliers completely)
    localparam signed [W_INT-1:0] K_CIRC = 20'sd79594;   // 0.607252935 * 2^17
    localparam signed [W_INT-1:0] K_HYP  = 20'sd158269;  // 1.207497067 * 2^17

    wire             valid_rr;
    wire             mode_rr;
    wire [F_INT-1:0] u_rr;
    wire             neg_r_rr;
    wire [1:0]       quad_rr;
    wire signed [4:0] exp_k_rr;

    range_reduction #(
        .DATA_WIDTH (16), .F_IN (12), .F_INT (17), .W_INT (20), .RR_MODE (RR_MODE)
    ) u_range_red (
        .clk(clk), .rst(rst), .valid_in(valid_in), .mode_in(mode_in), .theta_in(theta_in),
        .valid_out(valid_rr), .mode_out(mode_rr), .u_out(u_rr),
        .neg_r_out(neg_r_rr), .quad_out(quad_rr), .exp_k_out(exp_k_rr)
    );

    function integer get_shift;
        input integer s;
        begin
            case (s)
                0:  get_shift = 0;  1:  get_shift = 1;  2:  get_shift = 2;  3:  get_shift = 3;
                4:  get_shift = 4;  5:  get_shift = 4;  6:  get_shift = 5;  7:  get_shift = 6;
                8:  get_shift = 7;  9:  get_shift = 8;  10: get_shift = 9;  11: get_shift = 10;
                12: get_shift = 11; 13: get_shift = 12; 14: get_shift = 13; 15: get_shift = 13;
                16: get_shift = 14; default: get_shift = 15;
            endcase
        end
    endfunction

    function signed [W_INT-1:0] get_atan;
        input integer s;
        begin
            case (s)
                0:  get_atan = 20'sd102944; 1:  get_atan = 20'sd60771;  2:  get_atan = 20'sd32110;
                3:  get_atan = 20'sd16299;  4:  get_atan = 20'sd8181;   5:  get_atan = 20'sd0;
                6:  get_atan = 20'sd4095;   7:  get_atan = 20'sd2048;   8:  get_atan = 20'sd1024;
                9:  get_atan = 20'sd512;    10: get_atan = 20'sd256;    11: get_atan = 20'sd128;
                12: get_atan = 20'sd64;     13: get_atan = 20'sd32;     14: get_atan = 20'sd16;
                15: get_atan = 20'sd0;      16: get_atan = 20'sd8;      default: get_atan = 20'sd4;
            endcase
        end
    endfunction

    function signed [W_INT-1:0] get_atanh;
        input integer s;
        begin
            case (s)
                0:  get_atanh = 20'sd0;     1:  get_atanh = 20'sd72000; 2:  get_atanh = 20'sd33478;
                3:  get_atanh = 20'sd16470; 4:  get_atanh = 20'sd8203;  5:  get_atanh = 20'sd8203;
                6:  get_atanh = 20'sd4097;  7:  get_atanh = 20'sd2048;  8:  get_atanh = 20'sd1024;
                9:  get_atanh = 20'sd512;   10: get_atanh = 20'sd256;   11: get_atanh = 20'sd128;
                12: get_atanh = 20'sd64;    13: get_atanh = 20'sd32;    14: get_atanh = 20'sd16;
                15: get_atanh = 20'sd16;    16: get_atanh = 20'sd8;     default: get_atanh = 20'sd4;
            endcase
        end
    endfunction

    reg signed [W_INT-1:0] x_p [0:N_STG];
    reg signed [W_INT-1:0] y_p [0:N_STG];
    reg signed [W_INT-1:0] z_p [0:N_STG];
    reg                    v_p [0:N_STG];
    reg                    m_p [0:N_STG];
    reg                    n_p [0:N_STG];
    reg [1:0]              q_p [0:N_STG];
    reg signed [4:0]       k_p [0:N_STG];

    always @(*) begin
        x_p[0] = mode_rr ? K_HYP : K_CIRC;
        y_p[0] = 20'sd0;
        z_p[0] = $signed({3'b000, u_rr});
        v_p[0] = valid_rr;
        m_p[0] = mode_rr;
        n_p[0] = neg_r_rr;
        q_p[0] = quad_rr;
        k_p[0] = exp_k_rr;
    end

    genvar gs;
    generate
        for (gs = 0; gs < N_STG; gs = gs + 1) begin : gen_cordic
            localparam integer SH = get_shift(gs);
            localparam signed [W_INT-1:0] ANG_C = get_atan(gs);
            localparam signed [W_INT-1:0] ANG_H = get_atanh(gs);

            wire mc = m_p[gs];
            wire bypass = ((gs == 0) && mc) || ((gs == 5 || gs == 15) && !mc);
            wire z_neg  = z_p[gs][W_INT-1];

            wire signed [W_INT-1:0] x_sh = x_p[gs] >>> SH;
            wire signed [W_INT-1:0] y_sh = y_p[gs] >>> SH;
            wire signed [W_INT-1:0] ang  = mc ? ANG_H : ANG_C;

            wire signed [W_INT-1:0] x_nxt = bypass ? x_p[gs] :
                (mc ? (z_neg ? (x_p[gs] - y_sh) : (x_p[gs] + y_sh))
                    : (z_neg ? (x_p[gs] + y_sh) : (x_p[gs] - y_sh)));
            wire signed [W_INT-1:0] y_nxt = bypass ? y_p[gs] :
                (z_neg ? (y_p[gs] - x_sh) : (y_p[gs] + x_sh));
            wire signed [W_INT-1:0] z_nxt = bypass ? z_p[gs] :
                (z_neg ? (z_p[gs] + ang) : (z_p[gs] - ang));

            always @(posedge clk) begin
                if (rst) begin
                    x_p[gs+1] <= 0; y_p[gs+1] <= 0; z_p[gs+1] <= 0;
                    v_p[gs+1] <= 1'b0; m_p[gs+1] <= 1'b0; n_p[gs+1] <= 1'b0;
                    q_p[gs+1] <= 2'd0; k_p[gs+1] <= 5'sd0;
                end else begin
                    x_p[gs+1] <= x_nxt; y_p[gs+1] <= y_nxt; z_p[gs+1] <= z_nxt;
                    v_p[gs+1] <= v_p[gs]; m_p[gs+1] <= m_p[gs]; n_p[gs+1] <= n_p[gs];
                    q_p[gs+1] <= q_p[gs]; k_p[gs+1] <= k_p[gs];
                end
            end
        end
    endgenerate

    // Collapsed Output Stage (identical single-carry structure as SF-UHCORDIC for fairness)
    wire signed [W_INT-1:0] x_add = x_p[N_STG] + 20'sd4;
    wire signed [W_INT-1:0] y_add = y_p[N_STG] + 20'sd4;
    wire signed [16:0]      x_rnd = x_add[19:3];
    wire signed [16:0]      y_rnd = y_add[19:3];

    wire mf_in = m_p[N_STG];
    wire nf_in = n_p[N_STG];
    wire [1:0] qf_in = q_p[N_STG];

    wire swap_xy = (!mf_in) && qf_in[0];
    wire neg_x   = (!mf_in) && ((qf_in == 2'd1 && !nf_in) || (qf_in == 2'd2) || (qf_in == 2'd3 && nf_in));
    wire neg_y   = mf_in ? nf_in :
                   ((qf_in == 2'd0 && nf_in) || (qf_in == 2'd2 && !nf_in) || (qf_in == 2'd3));

    wire signed [16:0] x_pre  = swap_xy ? y_rnd : x_rnd;
    wire signed [16:0] y_pre  = swap_xy ? x_rnd : y_rnd;
    wire signed [16:0] x_quad = neg_x ? (-x_pre) : x_pre;
    wire signed [16:0] y_quad = neg_y ? (-y_pre) : y_pre;

    always @(posedge clk) begin
        if (rst) begin
            valid_out <= 1'b0; x_out <= 16'sd0; y_out <= 16'sd0; exp_k_out <= 5'sd0;
        end else begin
            valid_out <= v_p[N_STG];
            x_out     <= (x_quad[16:15] == 2'b01) ? 16'sd32767 : (x_quad[16:15] == 2'b10) ? -16'sd32768 : x_quad[15:0];
            y_out     <= (y_quad[16:15] == 2'b01) ? 16'sd32767 : (y_quad[16:15] == 2'b10) ? -16'sd32768 : y_quad[15:0];
            exp_k_out <= k_p[N_STG];
        end
    end
endmodule
