// AX7020 (xc7z020clg400-1) On-Board Hardware Verification Top Module
// Generates continuous circular [-pi, pi] and hyperbolic [-4, 4] angle sweeps,
// drives sf_uhcordic_core (16-bit), and exposes (* mark_debug = "true" *) probes
// for Vivado Hardware Manager ILA waveform capture.

module fpga_board_top (
    input  wire       sys_clk,   // 50 MHz onboard oscillator (U18)
    input  wire       rst_n,     // Active-low pushbutton reset (N15)
    output wire [3:0] led        // Onboard LEDs (M14, M15, K16, J16)
);

    wire rst = ~rst_n;

    // Free-running sweep counter:
    //   cnt[8]   selects mode (0: circular sweep, 1: hyperbolic sweep)
    //   cnt[7:0] sweeps 256 evenly spaced points across the input domain
    reg [25:0] hb_cnt;
    reg [8:0]  sweep_cnt;

    always @(posedge sys_clk) begin
        if (rst) begin
            hb_cnt    <= 26'd0;
            sweep_cnt <= 9'd0;
        end else begin
            hb_cnt    <= hb_cnt + 26'd1;
            sweep_cnt <= sweep_cnt + 9'd1;
        end
    end

    // Circular step:  [-pi, +pi) -> [-12868, +12867] in Q4.12; step = 100
    // Hyperbolic step: [-4, +4)  -> [-16384, +16383] in Q4.12; step = 128
    wire signed [8:0]  s_idx     = $signed({1'b0, sweep_cnt[7:0]}) - 9'sd128;
    wire signed [15:0] th_circ   = (s_idx <<< 6) + (s_idx <<< 5) + (s_idx <<< 2); // * 100
    wire signed [15:0] th_hyp    = (s_idx <<< 7);                                  // * 128

    (* mark_debug = "true" *) reg               dbg_valid_in;
    (* mark_debug = "true" *) reg               dbg_mode_in;
    (* mark_debug = "true" *) reg signed [15:0] dbg_theta_in;

    always @(posedge sys_clk) begin
        if (rst) begin
            dbg_valid_in <= 1'b0;
            dbg_mode_in  <= 1'b0;
            dbg_theta_in <= 16'sd0;
        end else begin
            dbg_valid_in <= 1'b1;
            dbg_mode_in  <= sweep_cnt[8];
            dbg_theta_in <= sweep_cnt[8] ? th_hyp : th_circ;
        end
    end

    (* mark_debug = "true" *) wire               dbg_valid_out;
    (* mark_debug = "true" *) wire signed [15:0] dbg_x_out;
    (* mark_debug = "true" *) wire signed [15:0] dbg_y_out;
    (* mark_debug = "true" *) wire signed [4:0]  dbg_exp_k_out;

    sf_uhcordic_core #(
        .DATA_WIDTH (16)
    ) u_sf_core (
        .clk       (sys_clk),
        .rst       (rst),
        .valid_in  (dbg_valid_in),
        .mode_in   (dbg_mode_in),
        .theta_in  (dbg_theta_in),
        .valid_out (dbg_valid_out),
        .x_out     (dbg_x_out),
        .y_out     (dbg_y_out),
        .exp_k_out (dbg_exp_k_out)
    );

    // Visual board status on LEDs
    assign led[0] = hb_cnt[25];
    assign led[1] = dbg_valid_out;
    assign led[2] = dbg_mode_in;
    assign led[3] = dbg_x_out[15] ^ dbg_y_out[15];

endmodule
