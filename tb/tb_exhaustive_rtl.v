`timescale 1ns/1ps

// Exhaustive 91,271-Code Real-RTL Verification Testbench
// Verifies ALL 25,735 Q4.12 circular codes [-pi, pi] + ALL 65,536 Q4.12 hyperbolic codes [-8, +8)
// on Config E (8c), Config F (9c), Config A (Pre-scaled CORDIC), and Config B/C (PWL-64).

module tb_exhaustive_rtl;
    localparam integer N_VECS = 91271;

    reg clk;
    reg rst;
    initial clk = 1'b0;
    always #5 clk = ~clk;

    reg               v_in;
    reg               m_in;
    reg signed [15:0] th_in;

    wire               va_out, vbc_out, ve_out, vf_out;
    wire signed [15:0] xa_out, ya_out, xbc_out, ybc_out, xe_out, ye_out, xf_out, yf_out;
    wire signed [4:0]  ka_out, kbc_out, ke_out, kf_out;

    ooc_unified_wrapper #(.ARCH_SEL(0), .DATA_WIDTH(16)) u_mat_a (
        .clk(clk), .rst(rst), .valid_in(v_in), .mode_in(m_in), .theta_in(th_in),
        .valid_out(va_out), .x_out(xa_out), .y_out(ya_out), .exp_k_out(ka_out)
    );
    ooc_unified_wrapper #(.ARCH_SEL(1), .DATA_WIDTH(16)) u_mat_bc (
        .clk(clk), .rst(rst), .valid_in(v_in), .mode_in(m_in), .theta_in(th_in),
        .valid_out(vbc_out), .x_out(xbc_out), .y_out(ybc_out), .exp_k_out(kbc_out)
    );
    ooc_unified_wrapper #(.ARCH_SEL(3), .DATA_WIDTH(16)) u_mat_e (
        .clk(clk), .rst(rst), .valid_in(v_in), .mode_in(m_in), .theta_in(th_in),
        .valid_out(ve_out), .x_out(xe_out), .y_out(ye_out), .exp_k_out(ke_out)
    );
    ooc_unified_wrapper #(.ARCH_SEL(4), .DATA_WIDTH(16)) u_mat_f (
        .clk(clk), .rst(rst), .valid_in(v_in), .mode_in(m_in), .theta_in(th_in),
        .valid_out(vf_out), .x_out(xf_out), .y_out(yf_out), .exp_k_out(kf_out)
    );

    reg        vm  [0:N_VECS-1];
    reg [15:0] vth [0:N_VECS-1];
    reg [15:0] ex  [0:N_VECS-1];
    reg [15:0] ey  [0:N_VECS-1];
    reg [4:0]  ek  [0:N_VECS-1];

    integer fd, fda, fdbc, i, rc;
    integer tm, tth, tx, ty, tk;
    integer ca, cbc, ce, cf, ee, ef;

    initial begin
        fd = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/vectors_exhaustive_91271.hex", "r");
        for (i = 0; i < N_VECS; i = i + 1) begin
            rc = $fscanf(fd, "%h %h %h %h %h\n", tm, tth, tx, ty, tk);
            vm[i] = tm[0]; vth[i] = tth[15:0];
            ex[i] = tx[15:0]; ey[i] = ty[15:0]; ek[i] = tk[4:0];
        end
        $fclose(fd);

        fda  = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/exh_rtl_a.csv", "w");
        fdbc = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/exh_rtl_bc.csv", "w");
        $fwrite(fda,  "mode,theta_q,x_out,y_out,exp_k\n");
        $fwrite(fdbc, "mode,theta_q,x_out,y_out,exp_k\n");

        rst = 1'b1; v_in = 1'b0; m_in = 1'b0; th_in = 16'sd0;
        ca = 0; cbc = 0; ce = 0; cf = 0; ee = 0; ef = 0;

        repeat (5) @(posedge clk);
        rst <= 1'b0;
        @(posedge clk);

        for (i = 0; i < N_VECS; i = i + 1) begin
            v_in  <= 1'b1;
            m_in  <= vm[i];
            th_in <= $signed(vth[i]);
            @(posedge clk);
        end
        v_in <= 1'b0;
        repeat (40) @(posedge clk);

        $fclose(fda); $fclose(fdbc);

        $display("================================================================");
        $display("EXHAUSTIVE 91,271-CODE REAL-RTL VERIFICATION SUMMARY");
        $display("  Config A (Pre-scaled CORDIC): %0d / %0d captured", ca, N_VECS);
        $display("  Config B/C (PWL-64):          %0d / %0d captured", cbc, N_VECS);
        $display("  Config E (SF Thresh 8c):      %0d / %0d | Mismatches: %0d", ce, N_VECS, ee);
        $display("  Config F (SF PipeThresh 9c):  %0d / %0d | Mismatches: %0d", cf, N_VECS, ef);
        $display("================================================================");
        if (ee == 0 && ef == 0 && ce == N_VECS && cf == N_VECS)
            $display("PASS: 100%% BIT-EXACT ON ALL 91,271 REAL-RTL CODES (E & F)!");
        else
            $display("FAIL: MISMATCH DETECTED!");
        $finish;
    end

    always @(posedge clk) begin
        if (!rst && va_out) begin
            $fwrite(fda, "%0d,%0d,%0d,%0d,%0d\n", vm[ca], $signed(vth[ca]), xa_out, ya_out, ka_out);
            ca = ca + 1;
        end
        if (!rst && vbc_out) begin
            $fwrite(fdbc, "%0d,%0d,%0d,%0d,%0d\n", vm[cbc], $signed(vth[cbc]), xbc_out, ybc_out, kbc_out);
            cbc = cbc + 1;
        end
        if (!rst && ve_out) begin
            if (xe_out !== $signed(ex[ce]) || ye_out !== $signed(ey[ce]) || ke_out !== $signed(ek[ce])) begin
                if (ee < 10) $display("[ERR E #%0d] m=%b th=%0d GOT=(%0d,%0d,%0d) EXP=(%0d,%0d,%0d)",
                    ce, vm[ce], $signed(vth[ce]), xe_out, ye_out, ke_out,
                    $signed(ex[ce]), $signed(ey[ce]), $signed(ek[ce]));
                ee = ee + 1;
            end
            ce = ce + 1;
        end
        if (!rst && vf_out) begin
            if (xf_out !== $signed(ex[cf]) || yf_out !== $signed(ey[cf]) || kf_out !== $signed(ek[cf])) ef = ef + 1;
            cf = cf + 1;
        end
    end
endmodule
