"""Generate exact Verilog-2001 baseline_pwl_lut.v (64-segment dual-mode PWL with DSP48 multipliers)."""
import math
import os


def emit_baseline_pwl(out_path: str):
    M = 6
    n_seg = 1 << M  # 64 segments over [0, 1), covers [0, pi/4]
    F_INT = 17
    W_INT = 20
    # Intercept a_i in Q3.17, Slope b_i in Q3.17
    # For segment i: u in [u0, u1], u0 = i * 2^-6, u1 = (i+1) * 2^-6, delta = u - u0 in [0, 2^-6)
    # Secant PWL: f(u) ~= a_i + b_i * delta, where a_i = f(u0), b_i = (f(u1) - f(u0)) / (u1 - u0)
    h = 2.0 ** (-M)
    scale = float(1 << F_INT)

    lines = [
        "// Baseline 2: Conventional 64-Segment Dual-Mode PWL Architecture (Verilog-2001)",
        "// Shares identical range_reduction and Q4.12 -> Q2.14 + 5-bit exp_k interface.",
        "// Uses standard Verilog multipliers (infers DSP48E1) for slope interpolation.",
        "// Latency: 2 (RR) + 1 (LUT) + 1 (Mul) + 1 (Add+Round+Quad) = 5 cycles.",
        "",
        "module baseline_pwl_lut #(",
        "    parameter integer DATA_WIDTH = 16",
        ")(",
        "    input  wire                         clk,",
        "    input  wire                         rst,",
        "    input  wire                         valid_in,",
        "    input  wire                         mode_in,",
        "    input  wire signed [DATA_WIDTH-1:0] theta_in,",
        "",
        "    output reg                          valid_out,",
        "    output reg  signed [DATA_WIDTH-1:0] x_out,",
        "    output reg  signed [DATA_WIDTH-1:0] y_out,",
        "    output reg  signed [4:0]            exp_k_out",
        ");",
        "",
        "    localparam integer F_IN   = 12;",
        "    localparam integer F_OUT  = 14;",
        "    localparam integer G_BITS = 3;",
        "    localparam integer F_INT  = 17;",
        "    localparam integer W_INT  = 20;",
        "    localparam integer M_BITS = 6;",
        "    localparam integer REM_B  = F_INT - M_BITS; // 11 bits",
        "",
        "    wire             valid_rr;",
        "    wire             mode_rr;",
        "    wire [F_INT-1:0] u_rr;",
        "    wire             neg_r_rr;",
        "    wire [1:0]       quad_rr;",
        "    wire signed [4:0] exp_k_rr;",
        "",
        "    range_reduction #(",
        "        .DATA_WIDTH (16), .F_IN (12), .F_INT (17), .W_INT (20)",
        "    ) u_range_red (",
        "        .clk(clk), .rst(rst), .valid_in(valid_in), .mode_in(mode_in), .theta_in(theta_in),",
        "        .valid_out(valid_rr), .mode_out(mode_rr), .u_out(u_rr),",
        "        .neg_r_out(neg_r_rr), .quad_out(quad_rr), .exp_k_out(exp_k_rr)",
        "    );",
        "",
        "    wire [M_BITS:0] addr = {mode_rr, u_rr[F_INT-1 -: M_BITS]};",
        "    reg signed [W_INT-1:0] ax_c, bx_c, ay_c, by_c;",
        "    always @(*) begin",
        "        case (addr)",
    ]

    def s20(v: int) -> str:
        return f"-20'sd{abs(v)}" if v < 0 else f"20'sd{v}"

    for idx in range(n_seg):
        u0 = idx * h
        u1 = (idx + 1) * h
        ax = int(round(math.cos(u0) * scale))
        bx = int(round(((math.cos(u1) - math.cos(u0)) / h) * scale))
        ay = int(round(math.sin(u0) * scale))
        by = int(round(((math.sin(u1) - math.sin(u0)) / h) * scale))
        lines.append(f"            7'd{idx}: begin ax_c={s20(ax)}; bx_c={s20(bx)}; ay_c={s20(ay)}; by_c={s20(by)}; end")

    for idx in range(n_seg):
        u0 = min(idx * h, 0.5)
        u1 = min((idx + 1) * h, 0.5 + h)
        ax = int(round(math.cosh(u0) * scale))
        bx = int(round(((math.cosh(u1) - math.cosh(u0)) / h) * scale))
        ay = int(round(math.sinh(u0) * scale))
        by = int(round(((math.sinh(u1) - math.sinh(u0)) / h) * scale))
        lines.append(f"            7'd{n_seg + idx}: begin ax_c={s20(ax)}; bx_c={s20(bx)}; ay_c={s20(ay)}; by_c={s20(by)}; end")

    lines += [
        "            default: begin ax_c=20'sd0; bx_c=20'sd0; ay_c=20'sd0; by_c=20'sd0; end",
        "        endcase",
        "    end",
        "",
        "    // Stage 1: Register LUT values & unsigned delta",
        "    reg signed [W_INT-1:0] ax_s1, bx_s1, ay_s1, by_s1;",
        "    reg signed [REM_B:0]   du_s1;",
        "    reg                    v_s1, m_s1, n_s1;",
        "    reg [1:0]              q_s1;",
        "    reg signed [4:0]       k_s1;",
        "    always @(posedge clk) begin",
        "        if (rst) begin",
        "            v_s1 <= 1'b0; m_s1 <= 1'b0; n_s1 <= 1'b0; q_s1 <= 2'd0; k_s1 <= 5'sd0;",
        "            ax_s1 <= 0; bx_s1 <= 0; ay_s1 <= 0; by_s1 <= 0; du_s1 <= 0;",
        "        end else begin",
        "            v_s1 <= valid_rr; m_s1 <= mode_rr; n_s1 <= neg_r_rr; q_s1 <= quad_rr; k_s1 <= exp_k_rr;",
        "            ax_s1 <= ax_c; bx_s1 <= bx_c; ay_s1 <= ay_c; by_s1 <= by_c;",
        "            du_s1 <= $signed({1'b0, u_rr[REM_B-1:0]});",
        "        end",
        "    end",
        "",
        "    // Stage 2: Hardware Multiplication (infers DSP48E1)",
        "    reg signed [W_INT+REM_B:0] px_s2, py_s2;",
        "    reg signed [W_INT-1:0]     ax_s2, ay_s2;",
        "    reg                        v_s2, m_s2, n_s2;",
        "    reg [1:0]                  q_s2;",
        "    reg signed [4:0]           k_s2;",
        "    always @(posedge clk) begin",
        "        if (rst) begin",
        "            v_s2 <= 1'b0; m_s2 <= 1'b0; n_s2 <= 1'b0; q_s2 <= 2'd0; k_s2 <= 5'sd0;",
        "            px_s2 <= 0; py_s2 <= 0; ax_s2 <= 0; ay_s2 <= 0;",
        "        end else begin",
        "            v_s2 <= v_s1; m_s2 <= m_s1; n_s2 <= n_s1; q_s2 <= q_s1; k_s2 <= k_s1;",
        "            px_s2 <= bx_s1 * du_s1;",
        "            py_s2 <= by_s1 * du_s1;",
        "            ax_s2 <= ax_s1;",
        "            ay_s2 <= ay_s1;",
        "        end",
        "    end",
        "",
        "    // Stage 3: Add, Round, Symmetry & Quadrant Reconstruction",
        "    wire signed [W_INT-1:0] x_int = ax_s2 + (px_s2 >>> F_INT);",
        "    wire signed [W_INT-1:0] y_int = ay_s2 + (py_s2 >>> F_INT);",
        "    wire signed [W_INT-1:0] x_rnd = (x_int + 20'sd4) >>> G_BITS;",
        "    wire signed [W_INT-1:0] y_rnd = (y_int + 20'sd4) >>> G_BITS;",
        "    wire signed [W_INT-1:0] y_sym = n_s2 ? (-y_rnd) : y_rnd;",
        "",
        "    reg signed [W_INT-1:0] x_quad, y_quad;",
        "    always @(*) begin",
        "        if (m_s2) begin",
        "            x_quad = x_rnd; y_quad = y_sym;",
        "        end else begin",
        "            case (q_s2)",
        "                2'd0: begin x_quad =  x_rnd; y_quad =  y_sym; end",
        "                2'd1: begin x_quad = -y_sym; y_quad =  x_rnd; end",
        "                2'd2: begin x_quad = -x_rnd; y_quad = -y_sym; end",
        "                2'd3: begin x_quad =  y_sym; y_quad = -x_rnd; end",
        "                default: begin x_quad = x_rnd; y_quad = y_sym; end",
        "            endcase",
        "        end",
        "    end",
        "",
        "    localparam signed [W_INT-1:0] SAT_MAX =  32767;",
        "    localparam signed [W_INT-1:0] SAT_MIN = -32768;",
        "    always @(posedge clk) begin",
        "        if (rst) begin",
        "            valid_out <= 1'b0; x_out <= 16'sd0; y_out <= 16'sd0; exp_k_out <= 5'sd0;",
        "        end else begin",
        "            valid_out <= v_s2;",
        "            x_out     <= (x_quad > SAT_MAX) ? 16'sd32767 : (x_quad < SAT_MIN) ? -16'sd32768 : x_quad[15:0];",
        "            y_out     <= (y_quad > SAT_MAX) ? 16'sd32767 : (y_quad < SAT_MIN) ? -16'sd32768 : y_quad[15:0];",
        "            exp_k_out <= k_s2;",
        "        end",
        "    end",
        "endmodule",
        "",
    ]
    with open(out_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"Emitted {out_path}")


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    emit_baseline_pwl(os.path.join(root, "rtl", "baseline_pwl_lut.v"))
