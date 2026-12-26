// AX7020 (xc7z020clg400-1) On-Board Real-Silicon Verification Top (v2 - Config E)
// Instantiates Config E (sf_uhcordic_core, DATA_WIDTH=16, RR_MODE=1 exact ceil thresholds).
// Stimulus (512-cycle repeating sequence):
//   - Cycles 0..95  : Discriminating boundary & mode-toggling stress vectors:
//       * All 12 exact hyperbolic ceil thresholds (TH_i - 1, TH_i) for both + and - signs
//       * Extremes (-32768, +32767, +-16384, 0)
//       * Circular quadrant switching boundaries (+-pi/4, +-3pi/4, +-pi)
//       * Cycle-by-cycle alternating mode (0/1/0/1...) across critical codes
//   - Cycles 96..303: Circular [-pi, +pi] sweep
//   - Cycles 304..511: Hyperbolic [-8, +8) wide-range sweep

module fpga_board_top (
    input  wire       sys_clk,   // 50 MHz onboard oscillator (U18)
    input  wire       rst_n,     // Active-low pushbutton reset (N15)
    output wire [3:0] led        // Onboard LEDs (M14, M15, K16, J16)
);

    wire rst = ~rst_n;

    reg [25:0] hb_cnt;
    reg [8:0]  seq_cnt;

    always @(posedge sys_clk) begin
        if (rst) begin
            hb_cnt  <= 26'd0;
            seq_cnt <= 9'd0;
        end else begin
            hb_cnt  <= hb_cnt + 26'd1;
            seq_cnt <= seq_cnt + 9'd1;
        end
    end

    // Combinational discriminating boundary + sweep stimulus generator
    reg               stim_mode;
    reg signed [15:0] stim_theta;

    wire signed [8:0] circ_idx = $signed({1'b0, seq_cnt[7:0]}) - 9'sd104;
    wire signed [8:0] hyp_idx  = $signed({1'b0, seq_cnt[7:0]}) - 9'sd104;

    always @(*) begin
        if (seq_cnt < 9'd96) begin
            case (seq_cnt[6:0])
                // Positive exact ceil threshold pairs (TH_i - 1, TH_i)
                7'd0:  begin stim_mode = 1'b1; stim_theta =  16'sd1419;  end
                7'd1:  begin stim_mode = 1'b1; stim_theta =  16'sd1420;  end
                7'd2:  begin stim_mode = 1'b1; stim_theta =  16'sd4258;  end
                7'd3:  begin stim_mode = 1'b1; stim_theta =  16'sd4259;  end
                7'd4:  begin stim_mode = 1'b1; stim_theta =  16'sd7097;  end
                7'd5:  begin stim_mode = 1'b1; stim_theta =  16'sd7098;  end
                7'd6:  begin stim_mode = 1'b1; stim_theta =  16'sd9936;  end
                7'd7:  begin stim_mode = 1'b1; stim_theta =  16'sd9937;  end
                7'd8:  begin stim_mode = 1'b1; stim_theta =  16'sd12776; end
                7'd9:  begin stim_mode = 1'b1; stim_theta =  16'sd12777; end
                7'd10: begin stim_mode = 1'b1; stim_theta =  16'sd15615; end
                7'd11: begin stim_mode = 1'b1; stim_theta =  16'sd15616; end
                7'd12: begin stim_mode = 1'b1; stim_theta =  16'sd18454; end
                7'd13: begin stim_mode = 1'b1; stim_theta =  16'sd18455; end
                7'd14: begin stim_mode = 1'b1; stim_theta =  16'sd21293; end
                7'd15: begin stim_mode = 1'b1; stim_theta =  16'sd21294; end
                7'd16: begin stim_mode = 1'b1; stim_theta =  16'sd24132; end
                7'd17: begin stim_mode = 1'b1; stim_theta =  16'sd24133; end
                7'd18: begin stim_mode = 1'b1; stim_theta =  16'sd26971; end
                7'd19: begin stim_mode = 1'b1; stim_theta =  16'sd26972; end
                7'd20: begin stim_mode = 1'b1; stim_theta =  16'sd29810; end
                7'd21: begin stim_mode = 1'b1; stim_theta =  16'sd29811; end
                7'd22: begin stim_mode = 1'b1; stim_theta =  16'sd32650; end
                7'd23: begin stim_mode = 1'b1; stim_theta =  16'sd32651; end
                // Negative exact ceil threshold pairs (-(TH_i - 1), -TH_i)
                7'd24: begin stim_mode = 1'b1; stim_theta = -16'sd1419;  end
                7'd25: begin stim_mode = 1'b1; stim_theta = -16'sd1420;  end
                7'd26: begin stim_mode = 1'b1; stim_theta = -16'sd4258;  end
                7'd27: begin stim_mode = 1'b1; stim_theta = -16'sd4259;  end
                7'd28: begin stim_mode = 1'b1; stim_theta = -16'sd7097;  end
                7'd29: begin stim_mode = 1'b1; stim_theta = -16'sd7098;  end
                7'd30: begin stim_mode = 1'b1; stim_theta = -16'sd9936;  end
                7'd31: begin stim_mode = 1'b1; stim_theta = -16'sd9937;  end
                7'd32: begin stim_mode = 1'b1; stim_theta = -16'sd12776; end
                7'd33: begin stim_mode = 1'b1; stim_theta = -16'sd12777; end
                7'd34: begin stim_mode = 1'b1; stim_theta = -16'sd15615; end
                7'd35: begin stim_mode = 1'b1; stim_theta = -16'sd15616; end
                7'd36: begin stim_mode = 1'b1; stim_theta = -16'sd18454; end
                7'd37: begin stim_mode = 1'b1; stim_theta = -16'sd18455; end
                7'd38: begin stim_mode = 1'b1; stim_theta = -16'sd21293; end
                7'd39: begin stim_mode = 1'b1; stim_theta = -16'sd21294; end
                7'd40: begin stim_mode = 1'b1; stim_theta = -16'sd24132; end
                7'd41: begin stim_mode = 1'b1; stim_theta = -16'sd24133; end
                7'd42: begin stim_mode = 1'b1; stim_theta = -16'sd26971; end
                7'd43: begin stim_mode = 1'b1; stim_theta = -16'sd26972; end
                7'd44: begin stim_mode = 1'b1; stim_theta = -16'sd29810; end
                7'd45: begin stim_mode = 1'b1; stim_theta = -16'sd29811; end
                7'd46: begin stim_mode = 1'b1; stim_theta = -16'sd32650; end
                7'd47: begin stim_mode = 1'b1; stim_theta = -16'sd32651; end
                // Extremes + Circular quadrant boundaries + back-to-back mode toggling
                7'd48: begin stim_mode = 1'b1; stim_theta = -16'sd32768; end
                7'd49: begin stim_mode = 1'b0; stim_theta = -16'sd12867; end
                7'd50: begin stim_mode = 1'b1; stim_theta =  16'sd32767; end
                7'd51: begin stim_mode = 1'b0; stim_theta =  16'sd12867; end
                7'd52: begin stim_mode = 1'b1; stim_theta =  16'sd32649; end
                7'd53: begin stim_mode = 1'b0; stim_theta =  16'sd3217;  end
                7'd54: begin stim_mode = 1'b1; stim_theta = -16'sd32649; end
                7'd55: begin stim_mode = 1'b0; stim_theta = -16'sd3217;  end
                7'd56: begin stim_mode = 1'b1; stim_theta =  16'sd16384; end
                7'd57: begin stim_mode = 1'b0; stim_theta =  16'sd9651;  end
                7'd58: begin stim_mode = 1'b1; stim_theta = -16'sd16384; end
                7'd59: begin stim_mode = 1'b0; stim_theta = -16'sd9651;  end
                7'd60: begin stim_mode = 1'b1; stim_theta =  16'sd0;     end
                7'd61: begin stim_mode = 1'b0; stim_theta =  16'sd0;     end
                7'd62: begin stim_mode = 1'b1; stim_theta =  16'sd24132; end
                7'd63: begin stim_mode = 1'b0; stim_theta =  16'sd6434;  end
                default: begin
                    // Cycles 64..95: rapid back-to-back mode toggling
                    stim_mode  = seq_cnt[0];
                    stim_theta = seq_cnt[0] ? ($signed({seq_cnt[5:1], 10'd0})) : ($signed({1'b0, seq_cnt[5:1], 8'd0}) - 16'sd8192);
                end
            endcase
        end else if (seq_cnt < 9'd304) begin
            stim_mode  = 1'b0;
            stim_theta = (circ_idx <<< 6) + (circ_idx <<< 5) + (circ_idx <<< 4); // * 112 across [-pi, pi]
        end else begin
            stim_mode  = 1'b1;
            stim_theta = (hyp_idx <<< 8); // * 256 across [-8, +8)
        end
    end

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
            dbg_mode_in  <= stim_mode;
            dbg_theta_in <= stim_theta;
        end
    end

    (* mark_debug = "true" *) wire               dbg_valid_out;
    (* mark_debug = "true" *) wire signed [15:0] dbg_x_out;
    (* mark_debug = "true" *) wire signed [15:0] dbg_y_out;
    (* mark_debug = "true" *) wire signed [4:0]  dbg_exp_k_out;

    // Config E: Exact 12-comparator ceil-threshold SF-UHCORDIC (8 core cycles)
    sf_uhcordic_core #(
        .DATA_WIDTH (16),
        .RR_MODE    (1)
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

    assign led[0] = hb_cnt[25];
    assign led[1] = dbg_valid_out;
    assign led[2] = dbg_mode_in;
    assign led[3] = dbg_x_out[15] ^ dbg_y_out[15];

endmodule
