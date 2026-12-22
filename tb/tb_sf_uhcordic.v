`timescale 1ns/1ps

module tb_sf_uhcordic;

    localparam integer N_VECS = 10022;

    reg clk;
    reg rst;
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Stimulus registers (16-bit & 24-bit)
    reg               v_in;
    reg               m_in;
    reg signed [15:0] th16_in;
    reg signed [23:0] th24_in;

    // DUT 1: SF-UHCORDIC 16-bit (Latency = 8 cycles)
    wire               v16_out;
    wire signed [15:0] x16_out, y16_out;
    wire signed [4:0]  k16_out;

    sf_uhcordic_core #(.DATA_WIDTH(16)) u_dut16 (
        .clk(clk), .rst(rst),
        .valid_in(v_in), .mode_in(m_in), .theta_in(th16_in),
        .valid_out(v16_out), .x_out(x16_out), .y_out(y16_out), .exp_k_out(k16_out)
    );

    // DUT 2: SF-UHCORDIC 24-bit (Latency = 12 cycles)
    wire               v24_out;
    wire signed [23:0] x24_out, y24_out;
    wire signed [4:0]  k24_out;

    sf_uhcordic_core #(.DATA_WIDTH(24)) u_dut24 (
        .clk(clk), .rst(rst),
        .valid_in(v_in), .mode_in(m_in), .theta_in(th24_in),
        .valid_out(v24_out), .x_out(x24_out), .y_out(y24_out), .exp_k_out(k24_out)
    );

    // DUT 3: Baseline 1 - Standard 16-bit Unified CORDIC (Latency = 22 cycles)
    wire               v_std_out;
    wire signed [15:0] x_std_out, y_std_out;
    wire signed [4:0]  k_std_out;

    baseline_std_cordic #(.DATA_WIDTH(16)) u_base_std (
        .clk(clk), .rst(rst),
        .valid_in(v_in), .mode_in(m_in), .theta_in(th16_in),
        .valid_out(v_std_out), .x_out(x_std_out), .y_out(y_std_out), .exp_k_out(k_std_out)
    );

    // DUT 4: Baseline 2 - 64-Segment Dual-Mode PWL (Latency = 5 cycles)
    wire               v_pwl_out;
    wire signed [15:0] x_pwl_out, y_pwl_out;
    wire signed [4:0]  k_pwl_out;

    baseline_pwl_lut #(.DATA_WIDTH(16)) u_base_pwl (
        .clk(clk), .rst(rst),
        .valid_in(v_in), .mode_in(m_in), .theta_in(th16_in),
        .valid_out(v_pwl_out), .x_out(x_pwl_out), .y_out(y_pwl_out), .exp_k_out(k_pwl_out)
    );

    // Vector memories
    reg        vec_m16   [0:N_VECS-1];
    reg [15:0] vec_th16  [0:N_VECS-1];
    reg [15:0] vec_ex16  [0:N_VECS-1];
    reg [15:0] vec_ey16  [0:N_VECS-1];
    reg [4:0]  vec_ek16  [0:N_VECS-1];

    reg        vec_m24   [0:N_VECS-1];
    reg [23:0] vec_th24  [0:N_VECS-1];
    reg [23:0] vec_ex24  [0:N_VECS-1];
    reg [23:0] vec_ey24  [0:N_VECS-1];
    reg [4:0]  vec_ek24  [0:N_VECS-1];

    integer fd16, fd24, fd_log;
    integer i, rc;
    integer tmp_m, tmp_th, tmp_x, tmp_y, tmp_k;

    integer cnt16, err16;
    integer cnt24, err24;
    integer cnt_std, cnt_pwl;

    // Separate baseline output capture files
    integer fd_std, fd_pwl;

    initial begin
        // Load 16-bit vectors
        fd16 = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/vectors_16bit.hex", "r");
        if (fd16 == 0) begin
            $display("FATAL: Cannot open vectors_16bit.hex");
            $finish;
        end
        for (i = 0; i < N_VECS; i = i + 1) begin
            rc = $fscanf(fd16, "%h %h %h %h %h\n", tmp_m, tmp_th, tmp_x, tmp_y, tmp_k);
            vec_m16[i]  = tmp_m[0];
            vec_th16[i] = tmp_th[15:0];
            vec_ex16[i] = tmp_x[15:0];
            vec_ey16[i] = tmp_y[15:0];
            vec_ek16[i] = tmp_k[4:0];
        end
        $fclose(fd16);

        // Load 24-bit vectors
        fd24 = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/vectors_24bit.hex", "r");
        if (fd24 == 0) begin
            $display("FATAL: Cannot open vectors_24bit.hex");
            $finish;
        end
        for (i = 0; i < N_VECS; i = i + 1) begin
            rc = $fscanf(fd24, "%h %h %h %h %h\n", tmp_m, tmp_th, tmp_x, tmp_y, tmp_k);
            vec_m24[i]  = tmp_m[0];
            vec_th24[i] = tmp_th[23:0];
            vec_ex24[i] = tmp_x[23:0];
            vec_ey24[i] = tmp_y[23:0];
            vec_ek24[i] = tmp_k[4:0];
        end
        $fclose(fd24);

        fd_std = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/rtl_baseline_std_out.csv", "w");
        fd_pwl = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/rtl_baseline_pwl_out.csv", "w");
        $fwrite(fd_std, "idx,mode,theta_q,x_out,y_out,exp_k\n");
        $fwrite(fd_pwl, "idx,mode,theta_q,x_out,y_out,exp_k\n");

        // Reset sequence
        rst     = 1'b1;
        v_in    = 1'b0;
        m_in    = 1'b0;
        th16_in = 16'sd0;
        th24_in = 24'sd0;
        cnt16   = 0; err16   = 0;
        cnt24   = 0; err24   = 0;
        cnt_std = 0; cnt_pwl = 0;

        repeat (5) @(posedge clk);
        rst <= 1'b0;
        @(posedge clk);

        // Drive all N_VECS vectors back-to-back with zero bubbles and random mode toggling
        for (i = 0; i < N_VECS; i = i + 1) begin
            v_in    <= 1'b1;
            m_in    <= vec_m16[i];
            th16_in <= $signed(vec_th16[i]);
            th24_in <= $signed(vec_th24[i]);
            @(posedge clk);
        end

        v_in <= 1'b0;
        repeat (40) @(posedge clk);

        $fclose(fd_std);
        $fclose(fd_pwl);

        $display("============================================================");
        $display("SF-UHCORDIC 16-bit Checked: %0d / %0d | Mismatches: %0d", cnt16, N_VECS, err16);
        $display("SF-UHCORDIC 24-bit Checked: %0d / %0d | Mismatches: %0d", cnt24, N_VECS, err24);
        $display("Baseline STD Checked:       %0d / %0d", cnt_std, N_VECS);
        $display("Baseline PWL Checked:       %0d / %0d", cnt_pwl, N_VECS);
        $display("============================================================");

        if (err16 == 0 && err24 == 0 && cnt16 == N_VECS && cnt24 == N_VECS) begin
            $display("PASS: 100%% BIT-EXACT MATCH ON BOTH 16-BIT AND 24-BIT CORES!");
        end else begin
            $display("FAIL: MISMATCH DETECTED!");
        end
        $finish;
    end

    // Monitor 16-bit SF-UHCORDIC
    always @(posedge clk) begin
        if (!rst && v16_out) begin
            if (x16_out !== $signed(vec_ex16[cnt16]) ||
                y16_out !== $signed(vec_ey16[cnt16]) ||
                k16_out !== $signed(vec_ek16[cnt16])) begin
                if (err16 < 10) begin
                    $display("[ERR16 #%0d] mode=%b th=%0d | GOT x=%0d y=%0d k=%0d | EXP x=%0d y=%0d k=%0d",
                        cnt16, vec_m16[cnt16], $signed(vec_th16[cnt16]),
                        x16_out, y16_out, k16_out,
                        $signed(vec_ex16[cnt16]), $signed(vec_ey16[cnt16]), $signed(vec_ek16[cnt16]));
                end
                err16 = err16 + 1;
            end
            cnt16 = cnt16 + 1;
        end
    end

    // Monitor 24-bit SF-UHCORDIC
    always @(posedge clk) begin
        if (!rst && v24_out) begin
            if (x24_out !== $signed(vec_ex24[cnt24]) ||
                y24_out !== $signed(vec_ey24[cnt24]) ||
                k24_out !== $signed(vec_ek24[cnt24])) begin
                if (err24 < 10) begin
                    $display("[ERR24 #%0d] mode=%b th=%0d | GOT x=%0d y=%0d k=%0d | EXP x=%0d y=%0d k=%0d",
                        cnt24, vec_m24[cnt24], $signed(vec_th24[cnt24]),
                        x24_out, y24_out, k24_out,
                        $signed(vec_ex24[cnt24]), $signed(vec_ey24[cnt24]), $signed(vec_ek24[cnt24]));
                end
                err24 = err24 + 1;
            end
            cnt24 = cnt24 + 1;
        end
    end

    // Capture Baseline 1 (STD CORDIC) outputs
    always @(posedge clk) begin
        if (!rst && v_std_out) begin
            $fwrite(fd_std, "%0d,%0d,%0d,%0d,%0d,%0d\n",
                cnt_std, vec_m16[cnt_std], $signed(vec_th16[cnt_std]),
                x_std_out, y_std_out, k_std_out);
            cnt_std = cnt_std + 1;
        end
    end

    // Capture Baseline 2 (PWL LUT) outputs
    always @(posedge clk) begin
        if (!rst && v_pwl_out) begin
            $fwrite(fd_pwl, "%0d,%0d,%0d,%0d,%0d,%0d\n",
                cnt_pwl, vec_m16[cnt_pwl], $signed(vec_th16[cnt_pwl]),
                x_pwl_out, y_pwl_out, k_pwl_out);
            cnt_pwl = cnt_pwl + 1;
        end
    end

endmodule
