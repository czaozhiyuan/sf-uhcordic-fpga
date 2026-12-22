`timescale 1ns/1ps

module tb_matrix;
    localparam integer N_VECS = 10022;

    reg clk;
    reg rst;
    initial clk = 1'b0;
    always #5 clk = ~clk;

    reg               v_in;
    reg               m_in;
    reg signed [15:0] th_in;

    // Unified OOC Wrapper Instances (exact same boundary for all 6 configs)
    wire               va_out, vbc_out, vd_out, ve_out, vf_out;
    wire signed [15:0] xa_out, ya_out, xbc_out, ybc_out, xd_out, yd_out, xe_out, ye_out, xf_out, yf_out;
    wire signed [4:0]  ka_out, kbc_out, kd_out, ke_out, kf_out;

    ooc_unified_wrapper #(.ARCH_SEL(0), .DATA_WIDTH(16)) u_mat_a (
        .clk(clk), .rst(rst), .valid_in(v_in), .mode_in(m_in), .theta_in(th_in),
        .valid_out(va_out), .x_out(xa_out), .y_out(ya_out), .exp_k_out(ka_out)
    );
    ooc_unified_wrapper #(.ARCH_SEL(1), .DATA_WIDTH(16)) u_mat_bc (
        .clk(clk), .rst(rst), .valid_in(v_in), .mode_in(m_in), .theta_in(th_in),
        .valid_out(vbc_out), .x_out(xbc_out), .y_out(ybc_out), .exp_k_out(kbc_out)
    );
    ooc_unified_wrapper #(.ARCH_SEL(2), .DATA_WIDTH(16)) u_mat_d (
        .clk(clk), .rst(rst), .valid_in(v_in), .mode_in(m_in), .theta_in(th_in),
        .valid_out(vd_out), .x_out(xd_out), .y_out(yd_out), .exp_k_out(kd_out)
    );
    ooc_unified_wrapper #(.ARCH_SEL(3), .DATA_WIDTH(16)) u_mat_e (
        .clk(clk), .rst(rst), .valid_in(v_in), .mode_in(m_in), .theta_in(th_in),
        .valid_out(ve_out), .x_out(xe_out), .y_out(ye_out), .exp_k_out(ke_out)
    );
    ooc_unified_wrapper #(.ARCH_SEL(4), .DATA_WIDTH(16)) u_mat_f (
        .clk(clk), .rst(rst), .valid_in(v_in), .mode_in(m_in), .theta_in(th_in),
        .valid_out(vf_out), .x_out(xf_out), .y_out(yf_out), .exp_k_out(kf_out)
    );

    reg        vm    [0:N_VECS-1];
    reg [15:0] vth   [0:N_VECS-1];
    reg [15:0] ex_th [0:N_VECS-1];
    reg [15:0] ey_th [0:N_VECS-1];
    reg [4:0]  ek_th [0:N_VECS-1];
    reg [15:0] ex_cs [0:N_VECS-1];
    reg [15:0] ey_cs [0:N_VECS-1];
    reg [4:0]  ek_cs [0:N_VECS-1];

    integer fd1, fd2, fda, fdbc, i, rc;
    integer tm, tth, tx, ty, tk;
    integer ca, cbc, cd, ce, cf;
    integer ed, ee, ef;

    initial begin
        fd1 = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/vectors_16b_thresh.hex", "r");
        fd2 = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/vectors_16b_csd.hex", "r");
        for (i = 0; i < N_VECS; i = i + 1) begin
            rc = $fscanf(fd1, "%h %h %h %h %h\n", tm, tth, tx, ty, tk);
            vm[i] = tm[0]; vth[i] = tth[15:0];
            ex_th[i] = tx[15:0]; ey_th[i] = ty[15:0]; ek_th[i] = tk[4:0];
            rc = $fscanf(fd2, "%h %h %h %h %h\n", tm, tth, tx, ty, tk);
            ex_cs[i] = tx[15:0]; ey_cs[i] = ty[15:0]; ek_cs[i] = tk[4:0];
        end
        $fclose(fd1); $fclose(fd2);

        fda  = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/mat_a_prescaled_out.csv", "w");
        fdbc = $fopen("e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/mat_bc_pwl_out.csv", "w");
        $fwrite(fda,  "idx,mode,theta_q,x_out,y_out,exp_k\n");
        $fwrite(fdbc, "idx,mode,theta_q,x_out,y_out,exp_k\n");

        rst = 1'b1; v_in = 1'b0; m_in = 1'b0; th_in = 16'sd0;
        ca = 0; cbc = 0; cd = 0; ce = 0; cf = 0;
        ed = 0; ee = 0; ef = 0;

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

        $display("============================================================");
        $display("Config A (Pre-scaled CORDIC): %0d / %0d captured", ca, N_VECS);
        $display("Config B/C (PWL-64):          %0d / %0d captured", cbc, N_VECS);
        $display("Config D (SF CSD 8c):         %0d / %0d | Mismatches: %0d", cd, N_VECS, ed);
        $display("Config E (SF Thresh 8c):      %0d / %0d | Mismatches: %0d", ce, N_VECS, ee);
        $display("Config F (SF PipeThresh 9c):  %0d / %0d | Mismatches: %0d", cf, N_VECS, ef);
        $display("============================================================");
        if (ed == 0 && ee == 0 && ef == 0 && cd == N_VECS && ce == N_VECS && cf == N_VECS)
            $display("PASS: 100%% BIT-EXACT ON ALL SF-UHCORDIC CONFIGS (D, E, F)!");
        else
            $display("FAIL: MISMATCH DETECTED!");
        $finish;
    end

    always @(posedge clk) begin
        if (!rst && va_out) begin
            $fwrite(fda, "%0d,%0d,%0d,%0d,%0d,%0d\n", ca, vm[ca], $signed(vth[ca]), xa_out, ya_out, ka_out);
            ca = ca + 1;
        end
        if (!rst && vbc_out) begin
            $fwrite(fdbc, "%0d,%0d,%0d,%0d,%0d,%0d\n", cbc, vm[cbc], $signed(vth[cbc]), xbc_out, ybc_out, kbc_out);
            cbc = cbc + 1;
        end
        if (!rst && vd_out) begin
            if (xd_out !== $signed(ex_cs[cd]) || yd_out !== $signed(ey_cs[cd]) || kd_out !== $signed(ek_cs[cd])) ed = ed + 1;
            cd = cd + 1;
        end
        if (!rst && ve_out) begin
            if (xe_out !== $signed(ex_th[ce]) || ye_out !== $signed(ey_th[ce]) || ke_out !== $signed(ek_th[ce])) begin
                if (ee < 5) $display("[ERR E #%0d] m=%b th=%0d GOT=(%0d,%0d,%0d) EXP=(%0d,%0d,%0d)",
                    ce, vm[ce], $signed(vth[ce]), xe_out, ye_out, ke_out,
                    $signed(ex_th[ce]), $signed(ey_th[ce]), $signed(ek_th[ce]));
                ee = ee + 1;
            end
            ce = ce + 1;
        end
        if (!rst && vf_out) begin
            if (xf_out !== $signed(ex_th[cf]) || yf_out !== $signed(ey_th[cf]) || kf_out !== $signed(ek_th[cf])) ef = ef + 1;
            cf = cf + 1;
        end
    end
endmodule
