// Baseline 1: Traditional 16-bit Unified Circular/Hyperbolic Pipelined CORDIC
// Includes:
//   - Identical range_reduction frontend (2 cycles)
//   - 18 unified CORDIC pipeline stages (circular i=0..15; hyperbolic i=1..15 with i=4,13 repeats)
//   - Post-iteration scaling factor compensation (K_c = 0.607253, K_h = 1.207497 via multiplier)
//   - Rounding & quadrant reconstruction (1 cycle)
// Total Latency: 2 + 18 + 1 + 1 = 22 cycles.

module baseline_std_cordic #(
    parameter integer DATA_WIDTH = 16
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

    // Scaling constants in Q3.17:
    // K_c = prod_{i=0}^{15} 1/sqrt(1 + 2^-2i) = 0.607252935 -> 79594
    // K_h = prod_{i=1..15, rep 4,13} 1/sqrt(1 - 2^-2i) = 1.207497067 -> 158269
    localparam signed [W_INT-1:0] K_CIRC = 20'sd79594;
    localparam signed [W_INT-1:0] K_HYP  = 20'sd158269;
    localparam signed [W_INT-1:0] ONE_Q  = 20'sd131072; // 1.0 in Q3.17

    wire             valid_rr;
    wire             mode_rr;
    wire [F_INT-1:0] u_rr;
    wire             neg_r_rr;
    wire [1:0]       quad_rr;
    wire signed [4:0] exp_k_rr;

    range_reduction #(
        .DATA_WIDTH (16), .F_IN (12), .F_INT (17), .W_INT (20)
    ) u_range_red (
        .clk(clk), .rst(rst), .valid_in(valid_in), .mode_in(mode_in), .theta_in(theta_in),
        .valid_out(valid_rr), .mode_out(mode_rr), .u_out(u_rr),
        .neg_r_out(neg_r_rr), .quad_out(quad_rr), .exp_k_out(exp_k_rr)
    );

    // Unified 18-stage schedule:
    // Stage s -> shift index:
    //   s=0:  circ i=0  (atan(1)=102944),     hyp bypass
    //   s=1:  circ i=1  (atan(2^-1)=60771),   hyp i=1  (atanh(2^-1)=72000)
    //   s=2:  circ i=2  (atan(2^-2)=32110),   hyp i=2  (atanh(2^-2)=33478)
    //   s=3:  circ i=3  (atan(2^-3)=16299),   hyp i=3  (atanh(2^-3)=16470)
    //   s=4:  circ i=4  (atan(2^-4)=8181),    hyp i=4  (atanh(2^-4)=8203)
    //   s=5:  circ bypass,                    hyp i=4  (repeat, atanh(2^-4)=8203)
    //   s=6:  circ i=5  (atan(2^-5)=4095),    hyp i=5  (atanh(2^-5)=4097)
    //   s=7:  circ i=6  (atan(2^-6)=2048),    hyp i=6  (atanh(2^-6)=2048)
    //   s=8:  circ i=7  (atan(2^-7)=1024),    hyp i=7  (atanh(2^-7)=1024)
    //   s=9:  circ i=8  (atan(2^-8)=512),     hyp i=8  (atanh(2^-8)=512)
    //   s=10: circ i=9  (atan(2^-9)=256),     hyp i=9  (atanh(2^-9)=256)
    //   s=11: circ i=10 (atan(2^-10)=128),    hyp i=10 (atanh(2^-10)=128)
    //   s=12: circ i=11 (atan(2^-11)=64),     hyp i=11 (atanh(2^-11)=64)
    //   s=13: circ i=12 (atan(2^-12)=32),     hyp i=12 (atanh(2^-12)=32)
    //   s=14: circ i=13 (atan(2^-13)=16),     hyp i=13 (atanh(2^-13)=16)
    //   s=15: circ bypass,                    hyp i=13 (repeat, atanh(2^-13)=16)
    //   s=16: circ i=14 (atan(2^-14)=8),      hyp i=14 (atanh(2^-14)=8)
    //   s=17: circ i=15 (atan(2^-15)=4),      hyp i=15 (atanh(2^-15)=4)

    function integer get_shift;
        input integer s;
        begin
            case (s)
                0:  get_shift = 0;
                1:  get_shift = 1;
                2:  get_shift = 2;
                3:  get_shift = 3;
                4:  get_shift = 4;
                5:  get_shift = 4;
                6:  get_shift = 5;
                7:  get_shift = 6;
                8:  get_shift = 7;
                9:  get_shift = 8;
                10: get_shift = 9;
                11: get_shift = 10;
                12: get_shift = 11;
                13: get_shift = 12;
                14: get_shift = 13;
                15: get_shift = 13;
                16: get_shift = 14;
                default: get_shift = 15;
            endcase
        end
    endfunction

    function signed [W_INT-1:0] get_atan;
        input integer s;
        begin
            case (s)
                0:  get_atan = 20'sd102944;
                1:  get_atan = 20'sd60771;
                2:  get_atan = 20'sd32110;
                3:  get_atan = 20'sd16299;
                4:  get_atan = 20'sd8181;
                5:  get_atan = 20'sd0;
                6:  get_atan = 20'sd4095;
                7:  get_atan = 20'sd2048;
                8:  get_atan = 20'sd1024;
                9:  get_atan = 20'sd512;
                10: get_atan = 20'sd256;
                11: get_atan = 20'sd128;
                12: get_atan = 20'sd64;
                13: get_atan = 20'sd32;
                14: get_atan = 20'sd16;
                15: get_atan = 20'sd0;
                16: get_atan = 20'sd8;
                default: get_atan = 20'sd4;
            endcase
        end
    endfunction

    function signed [W_INT-1:0] get_atanh;
        input integer s;
        begin
            case (s)
                0:  get_atanh = 20'sd0;
                1:  get_atanh = 20'sd72000;
                2:  get_atanh = 20'sd33478;
                3:  get_atanh = 20'sd16470;
                4:  get_atanh = 20'sd8203;
                5:  get_atanh = 20'sd8203;
                6:  get_atanh = 20'sd4097;
                7:  get_atanh = 20'sd2048;
                8:  get_atanh = 20'sd1024;
                9:  get_atanh = 20'sd512;
                10: get_atanh = 20'sd256;
                11: get_atanh = 20'sd128;
                12: get_atanh = 20'sd64;
                13: get_atanh = 20'sd32;
                14: get_atanh = 20'sd16;
                15: get_atanh = 20'sd16;
                16: get_atanh = 20'sd8;
                default: get_atanh = 20'sd4;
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

    // Feed range_reduction directly into stage 0 input
    always @(*) begin
        x_p[0] = ONE_Q;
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

            // Circular: x' = x - d*y_sh, y' = y + d*x_sh, z' = z - d*ang
            // Hyperbolic: x' = x + d*y_sh, y' = y + d*x_sh, z' = z - d*ang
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
                    x_p[gs+1] <= x_nxt;
                    y_p[gs+1] <= y_nxt;
                    z_p[gs+1] <= z_nxt;
                    v_p[gs+1] <= v_p[gs];
                    m_p[gs+1] <= m_p[gs];
                    n_p[gs+1] <= n_p[gs];
                    q_p[gs+1] <= q_p[gs];
                    k_p[gs+1] <= k_p[gs];
                end
            end
        end
    endgenerate

    // Post-iteration scaling factor compensation (standard multiplier -> DSP48E1)
    wire signed [W_INT-1:0] k_factor = m_p[N_STG] ? K_HYP : K_CIRC;
    reg signed [2*W_INT-1:0] x_scaled, y_scaled;
    reg                      v_sc, m_sc, n_sc;
    reg [1:0]                q_sc;
    reg signed [4:0]         k_sc;

    always @(posedge clk) begin
        if (rst) begin
            x_scaled <= 0; y_scaled <= 0;
            v_sc <= 1'b0; m_sc <= 1'b0; n_sc <= 1'b0; q_sc <= 2'd0; k_sc <= 5'sd0;
        end else begin
            x_scaled <= x_p[N_STG] * k_factor;
            y_scaled <= y_p[N_STG] * k_factor;
            v_sc     <= v_p[N_STG];
            m_sc     <= m_p[N_STG];
            n_sc     <= n_p[N_STG];
            q_sc     <= q_p[N_STG];
            k_sc     <= k_p[N_STG];
        end
    end

    // Round, Symmetry & Quadrant Reconstruction
    wire signed [W_INT-1:0] x_rnd = ((x_scaled >>> F_INT) + 20'sd4) >>> G_BITS;
    wire signed [W_INT-1:0] y_rnd = ((y_scaled >>> F_INT) + 20'sd4) >>> G_BITS;
    wire signed [W_INT-1:0] y_sym = n_sc ? (-y_rnd) : y_rnd;

    reg signed [W_INT-1:0] x_quad, y_quad;
    always @(*) begin
        if (m_sc) begin
            x_quad = x_rnd; y_quad = y_sym;
        end else begin
            case (q_sc)
                2'd0: begin x_quad =  x_rnd; y_quad =  y_sym; end
                2'd1: begin x_quad = -y_sym; y_quad =  x_rnd; end
                2'd2: begin x_quad = -x_rnd; y_quad = -y_sym; end
                2'd3: begin x_quad =  y_sym; y_quad = -x_rnd; end
                default: begin x_quad = x_rnd; y_quad = y_sym; end
            endcase
        end
    end

    localparam signed [W_INT-1:0] SAT_MAX =  32767;
    localparam signed [W_INT-1:0] SAT_MIN = -32768;
    always @(posedge clk) begin
        if (rst) begin
            valid_out <= 1'b0; x_out <= 16'sd0; y_out <= 16'sd0; exp_k_out <= 5'sd0;
        end else begin
            valid_out <= v_sc;
            x_out     <= (x_quad > SAT_MAX) ? 16'sd32767 : (x_quad < SAT_MIN) ? -16'sd32768 : x_quad[15:0];
            y_out     <= (y_quad > SAT_MAX) ? 16'sd32767 : (y_quad < SAT_MIN) ? -16'sd32768 : y_quad[15:0];
            exp_k_out <= k_sc;
        end
    end
endmodule
