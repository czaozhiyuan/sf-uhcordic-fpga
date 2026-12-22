// Baseline 2: Conventional 64-Segment Dual-Mode PWL Architecture (Verilog-2001)
// Shares identical range_reduction and Q4.12 -> Q2.14 + 5-bit exp_k interface.
// Uses standard Verilog multipliers (infers DSP48E1) for slope interpolation.
// Latency: 2 (RR) + 1 (LUT) + 1 (Mul) + 1 (Add+Round+Quad) = 5 cycles.

module baseline_pwl_lut #(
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
    localparam integer M_BITS = 6;
    localparam integer REM_B  = F_INT - M_BITS; // 11 bits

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

    wire [M_BITS:0] addr = {mode_rr, u_rr[F_INT-1 -: M_BITS]};
    reg signed [W_INT-1:0] ax_c, bx_c, ay_c, by_c;
    always @(*) begin
        case (addr)
            7'd0: begin ax_c=20'sd131072; bx_c=-20'sd1024; ay_c=20'sd0; by_c=20'sd131067; end
            7'd1: begin ax_c=20'sd131056; bx_c=-20'sd3072; ay_c=20'sd2048; by_c=20'sd131035; end
            7'd2: begin ax_c=20'sd131008; bx_c=-20'sd5119; ay_c=20'sd4095; by_c=20'sd130971; end
            7'd3: begin ax_c=20'sd130928; bx_c=-20'sd7164; ay_c=20'sd6142; by_c=20'sd130875; end
            7'd4: begin ax_c=20'sd130816; bx_c=-20'sd9208; ay_c=20'sd8187; by_c=20'sd130747; end
            7'd5: begin ax_c=20'sd130672; bx_c=-20'sd11250; ay_c=20'sd10230; by_c=20'sd130587; end
            7'd6: begin ax_c=20'sd130496; bx_c=-20'sd13289; ay_c=20'sd12270; by_c=20'sd130395; end
            7'd7: begin ax_c=20'sd130289; bx_c=-20'sd15325; ay_c=20'sd14307; by_c=20'sd130172; end
            7'd8: begin ax_c=20'sd130049; bx_c=-20'sd17357; ay_c=20'sd16341; by_c=20'sd129916; end
            7'd9: begin ax_c=20'sd129778; bx_c=-20'sd19384; ay_c=20'sd18371; by_c=20'sd129629; end
            7'd10: begin ax_c=20'sd129475; bx_c=-20'sd21407; ay_c=20'sd20397; by_c=20'sd129311; end
            7'd11: begin ax_c=20'sd129141; bx_c=-20'sd23425; ay_c=20'sd22417; by_c=20'sd128960; end
            7'd12: begin ax_c=20'sd128775; bx_c=-20'sd25437; ay_c=20'sd24432; by_c=20'sd128579; end
            7'd13: begin ax_c=20'sd128377; bx_c=-20'sd27443; ay_c=20'sd26441; by_c=20'sd128165; end
            7'd14: begin ax_c=20'sd127948; bx_c=-20'sd29442; ay_c=20'sd28444; by_c=20'sd127721; end
            7'd15: begin ax_c=20'sd127488; bx_c=-20'sd31434; ay_c=20'sd30440; by_c=20'sd127245; end
            7'd16: begin ax_c=20'sd126997; bx_c=-20'sd33419; ay_c=20'sd32428; by_c=20'sd126739; end
            7'd17: begin ax_c=20'sd126475; bx_c=-20'sd35395; ay_c=20'sd34408; by_c=20'sd126201; end
            7'd18: begin ax_c=20'sd125922; bx_c=-20'sd37362; ay_c=20'sd36380; by_c=20'sd125633; end
            7'd19: begin ax_c=20'sd125338; bx_c=-20'sd39321; ay_c=20'sd38343; by_c=20'sd125034; end
            7'd20: begin ax_c=20'sd124724; bx_c=-20'sd41269; ay_c=20'sd40297; by_c=20'sd124404; end
            7'd21: begin ax_c=20'sd124079; bx_c=-20'sd43208; ay_c=20'sd42240; by_c=20'sd123744; end
            7'd22: begin ax_c=20'sd123404; bx_c=-20'sd45136; ay_c=20'sd44174; by_c=20'sd123054; end
            7'd23: begin ax_c=20'sd122699; bx_c=-20'sd47053; ay_c=20'sd46097; by_c=20'sd122334; end
            7'd24: begin ax_c=20'sd121963; bx_c=-20'sd48959; ay_c=20'sd48008; by_c=20'sd121583; end
            7'd25: begin ax_c=20'sd121199; bx_c=-20'sd50853; ay_c=20'sd49908; by_c=20'sd120804; end
            7'd26: begin ax_c=20'sd120404; bx_c=-20'sd52734; ay_c=20'sd51795; by_c=20'sd119994; end
            7'd27: begin ax_c=20'sd119580; bx_c=-20'sd54602; ay_c=20'sd53670; by_c=20'sd119156; end
            7'd28: begin ax_c=20'sd118727; bx_c=-20'sd56457; ay_c=20'sd55532; by_c=20'sd118288; end
            7'd29: begin ax_c=20'sd117845; bx_c=-20'sd58299; ay_c=20'sd57380; by_c=20'sd117392; end
            7'd30: begin ax_c=20'sd116934; bx_c=-20'sd60126; ay_c=20'sd59215; by_c=20'sd116466; end
            7'd31: begin ax_c=20'sd115994; bx_c=-20'sd61938; ay_c=20'sd61034; by_c=20'sd115513; end
            7'd32: begin ax_c=20'sd115027; bx_c=-20'sd63735; ay_c=20'sd62839; by_c=20'sd114531; end
            7'd33: begin ax_c=20'sd114031; bx_c=-20'sd65517; ay_c=20'sd64629; by_c=20'sd113521; end
            7'd34: begin ax_c=20'sd113007; bx_c=-20'sd67283; ay_c=20'sd66403; by_c=20'sd112484; end
            7'd35: begin ax_c=20'sd111956; bx_c=-20'sd69032; ay_c=20'sd68160; by_c=20'sd111419; end
            7'd36: begin ax_c=20'sd110877; bx_c=-20'sd70764; ay_c=20'sd69901; by_c=20'sd110326; end
            7'd37: begin ax_c=20'sd109771; bx_c=-20'sd72480; ay_c=20'sd71625; by_c=20'sd109207; end
            7'd38: begin ax_c=20'sd108639; bx_c=-20'sd74177; ay_c=20'sd73331; by_c=20'sd108062; end
            7'd39: begin ax_c=20'sd107480; bx_c=-20'sd75856; ay_c=20'sd75020; by_c=20'sd106889; end
            7'd40: begin ax_c=20'sd106295; bx_c=-20'sd77517; ay_c=20'sd76690; by_c=20'sd105691; end
            7'd41: begin ax_c=20'sd105083; bx_c=-20'sd79159; ay_c=20'sd78341; by_c=20'sd104467; end
            7'd42: begin ax_c=20'sd103846; bx_c=-20'sd80782; ay_c=20'sd79974; by_c=20'sd103217; end
            7'd43: begin ax_c=20'sd102584; bx_c=-20'sd82384; ay_c=20'sd81586; by_c=20'sd101943; end
            7'd44: begin ax_c=20'sd101297; bx_c=-20'sd83967; ay_c=20'sd83179; by_c=20'sd100643; end
            7'd45: begin ax_c=20'sd99985; bx_c=-20'sd85529; ay_c=20'sd84752; by_c=20'sd99319; end
            7'd46: begin ax_c=20'sd98649; bx_c=-20'sd87071; ay_c=20'sd86304; by_c=20'sd97970; end
            7'd47: begin ax_c=20'sd97288; bx_c=-20'sd88591; ay_c=20'sd87834; by_c=20'sd96598; end
            7'd48: begin ax_c=20'sd95904; bx_c=-20'sd90089; ay_c=20'sd89344; by_c=20'sd95202; end
            7'd49: begin ax_c=20'sd94496; bx_c=-20'sd91566; ay_c=20'sd90831; by_c=20'sd93783; end
            7'd50: begin ax_c=20'sd93066; bx_c=-20'sd93020; ay_c=20'sd92297; by_c=20'sd92341; end
            7'd51: begin ax_c=20'sd91612; bx_c=-20'sd94451; ay_c=20'sd93739; by_c=20'sd90876; end
            7'd52: begin ax_c=20'sd90136; bx_c=-20'sd95860; ay_c=20'sd95159; by_c=20'sd89389; end
            7'd53: begin ax_c=20'sd88639; bx_c=-20'sd97245; ay_c=20'sd96556; by_c=20'sd87881; end
            7'd54: begin ax_c=20'sd87119; bx_c=-20'sd98606; ay_c=20'sd97929; by_c=20'sd86350; end
            7'd55: begin ax_c=20'sd85578; bx_c=-20'sd99943; ay_c=20'sd99278; by_c=20'sd84799; end
            7'd56: begin ax_c=20'sd84017; bx_c=-20'sd101256; ay_c=20'sd100603; by_c=20'sd83227; end
            7'd57: begin ax_c=20'sd82435; bx_c=-20'sd102544; ay_c=20'sd101904; by_c=20'sd81635; end
            7'd58: begin ax_c=20'sd80832; bx_c=-20'sd103807; ay_c=20'sd103179; by_c=20'sd80023; end
            7'd59: begin ax_c=20'sd79210; bx_c=-20'sd105044; ay_c=20'sd104430; by_c=20'sd78391; end
            7'd60: begin ax_c=20'sd77569; bx_c=-20'sd106256; ay_c=20'sd105655; by_c=20'sd76741; end
            7'd61: begin ax_c=20'sd75909; bx_c=-20'sd107442; ay_c=20'sd106854; by_c=20'sd75071; end
            7'd62: begin ax_c=20'sd74230; bx_c=-20'sd108602; ay_c=20'sd108027; by_c=20'sd73383; end
            7'd63: begin ax_c=20'sd72533; bx_c=-20'sd109736; ay_c=20'sd109173; by_c=20'sd71677; end
            7'd64: begin ax_c=20'sd131072; bx_c=20'sd1024; ay_c=20'sd0; by_c=20'sd131077; end
            7'd65: begin ax_c=20'sd131088; bx_c=20'sd3072; ay_c=20'sd2048; by_c=20'sd131109; end
            7'd66: begin ax_c=20'sd131136; bx_c=20'sd5121; ay_c=20'sd4097; by_c=20'sd131173; end
            7'd67: begin ax_c=20'sd131216; bx_c=20'sd7172; ay_c=20'sd6146; by_c=20'sd131269; end
            7'd68: begin ax_c=20'sd131328; bx_c=20'sd9224; ay_c=20'sd8197; by_c=20'sd131397; end
            7'd69: begin ax_c=20'sd131472; bx_c=20'sd11278; ay_c=20'sd10250; by_c=20'sd131558; end
            7'd70: begin ax_c=20'sd131648; bx_c=20'sd13335; ay_c=20'sd12306; by_c=20'sd131750; end
            7'd71: begin ax_c=20'sd131857; bx_c=20'sd15395; ay_c=20'sd14365; by_c=20'sd131974; end
            7'd72: begin ax_c=20'sd132097; bx_c=20'sd17459; ay_c=20'sd16427; by_c=20'sd132231; end
            7'd73: begin ax_c=20'sd132370; bx_c=20'sd19528; ay_c=20'sd18493; by_c=20'sd132520; end
            7'd74: begin ax_c=20'sd132675; bx_c=20'sd21601; ay_c=20'sd20563; by_c=20'sd132841; end
            7'd75: begin ax_c=20'sd133013; bx_c=20'sd23679; ay_c=20'sd22639; by_c=20'sd133195; end
            7'd76: begin ax_c=20'sd133383; bx_c=20'sd25763; ay_c=20'sd24720; by_c=20'sd133581; end
            7'd77: begin ax_c=20'sd133785; bx_c=20'sd27854; ay_c=20'sd26807; by_c=20'sd134000; end
            7'd78: begin ax_c=20'sd134221; bx_c=20'sd29951; ay_c=20'sd28901; by_c=20'sd134452; end
            7'd79: begin ax_c=20'sd134689; bx_c=20'sd32056; ay_c=20'sd31002; by_c=20'sd134936; end
            7'd80: begin ax_c=20'sd135189; bx_c=20'sd34168; ay_c=20'sd33110; by_c=20'sd135454; end
            7'd81: begin ax_c=20'sd135723; bx_c=20'sd36289; ay_c=20'sd35227; by_c=20'sd136004; end
            7'd82: begin ax_c=20'sd136290; bx_c=20'sd38418; ay_c=20'sd37352; by_c=20'sd136588; end
            7'd83: begin ax_c=20'sd136891; bx_c=20'sd40557; ay_c=20'sd39486; by_c=20'sd137205; end
            7'd84: begin ax_c=20'sd137524; bx_c=20'sd42706; ay_c=20'sd41630; by_c=20'sd137855; end
            7'd85: begin ax_c=20'sd138192; bx_c=20'sd44865; ay_c=20'sd43784; by_c=20'sd138539; end
            7'd86: begin ax_c=20'sd138893; bx_c=20'sd47036; ay_c=20'sd45949; by_c=20'sd139257; end
            7'd87: begin ax_c=20'sd139627; bx_c=20'sd49217; ay_c=20'sd48124; by_c=20'sd140009; end
            7'd88: begin ax_c=20'sd140397; bx_c=20'sd51411; ay_c=20'sd50312; by_c=20'sd140795; end
            7'd89: begin ax_c=20'sd141200; bx_c=20'sd53617; ay_c=20'sd52512; by_c=20'sd141616; end
            7'd90: begin ax_c=20'sd142038; bx_c=20'sd55837; ay_c=20'sd54725; by_c=20'sd142471; end
            7'd91: begin ax_c=20'sd142910; bx_c=20'sd58070; ay_c=20'sd56951; by_c=20'sd143361; end
            7'd92: begin ax_c=20'sd143817; bx_c=20'sd60317; ay_c=20'sd59191; by_c=20'sd144286; end
            7'd93: begin ax_c=20'sd144760; bx_c=20'sd62579; ay_c=20'sd61445; by_c=20'sd145246; end
            7'd94: begin ax_c=20'sd145738; bx_c=20'sd64856; ay_c=20'sd63715; by_c=20'sd146241; end
            7'd95: begin ax_c=20'sd146751; bx_c=20'sd67149; ay_c=20'sd66000; by_c=20'sd147273; end
            7'd96: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd97: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd98: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd99: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd100: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd101: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd102: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd103: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd104: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd105: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd106: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd107: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd108: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd109: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd110: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd111: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd112: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd113: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd114: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd115: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd116: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd117: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd118: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd119: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd120: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd121: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd122: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd123: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd124: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd125: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd126: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            7'd127: begin ax_c=20'sd147800; bx_c=20'sd69458; ay_c=20'sd68301; by_c=20'sd148340; end
            default: begin ax_c=20'sd0; bx_c=20'sd0; ay_c=20'sd0; by_c=20'sd0; end
        endcase
    end

    // Stage 1: Register LUT values & unsigned delta
    reg signed [W_INT-1:0] ax_s1, bx_s1, ay_s1, by_s1;
    reg signed [REM_B:0]   du_s1;
    reg                    v_s1, m_s1, n_s1;
    reg [1:0]              q_s1;
    reg signed [4:0]       k_s1;
    always @(posedge clk) begin
        if (rst) begin
            v_s1 <= 1'b0; m_s1 <= 1'b0; n_s1 <= 1'b0; q_s1 <= 2'd0; k_s1 <= 5'sd0;
            ax_s1 <= 0; bx_s1 <= 0; ay_s1 <= 0; by_s1 <= 0; du_s1 <= 0;
        end else begin
            v_s1 <= valid_rr; m_s1 <= mode_rr; n_s1 <= neg_r_rr; q_s1 <= quad_rr; k_s1 <= exp_k_rr;
            ax_s1 <= ax_c; bx_s1 <= bx_c; ay_s1 <= ay_c; by_s1 <= by_c;
            du_s1 <= $signed({1'b0, u_rr[REM_B-1:0]});
        end
    end

    // Stage 2: Hardware Multiplication (infers DSP48E1)
    reg signed [W_INT+REM_B:0] px_s2, py_s2;
    reg signed [W_INT-1:0]     ax_s2, ay_s2;
    reg                        v_s2, m_s2, n_s2;
    reg [1:0]                  q_s2;
    reg signed [4:0]           k_s2;
    always @(posedge clk) begin
        if (rst) begin
            v_s2 <= 1'b0; m_s2 <= 1'b0; n_s2 <= 1'b0; q_s2 <= 2'd0; k_s2 <= 5'sd0;
            px_s2 <= 0; py_s2 <= 0; ax_s2 <= 0; ay_s2 <= 0;
        end else begin
            v_s2 <= v_s1; m_s2 <= m_s1; n_s2 <= n_s1; q_s2 <= q_s1; k_s2 <= k_s1;
            px_s2 <= bx_s1 * du_s1;
            py_s2 <= by_s1 * du_s1;
            ax_s2 <= ax_s1;
            ay_s2 <= ay_s1;
        end
    end

    // Stage 3: Add, Round, Symmetry & Quadrant Reconstruction
    wire signed [W_INT-1:0] x_int = ax_s2 + (px_s2 >>> F_INT);
    wire signed [W_INT-1:0] y_int = ay_s2 + (py_s2 >>> F_INT);
    wire signed [W_INT-1:0] x_rnd = (x_int + 20'sd4) >>> G_BITS;
    wire signed [W_INT-1:0] y_rnd = (y_int + 20'sd4) >>> G_BITS;
    wire signed [W_INT-1:0] y_sym = n_s2 ? (-y_rnd) : y_rnd;

    reg signed [W_INT-1:0] x_quad, y_quad;
    always @(*) begin
        if (m_s2) begin
            x_quad = x_rnd; y_quad = y_sym;
        end else begin
            case (q_s2)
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
            valid_out <= v_s2;
            x_out     <= (x_quad > SAT_MAX) ? 16'sd32767 : (x_quad < SAT_MIN) ? -16'sd32768 : x_quad[15:0];
            y_out     <= (y_quad > SAT_MAX) ? 16'sd32767 : (y_quad < SAT_MIN) ? -16'sd32768 : y_quad[15:0];
            exp_k_out <= k_s2;
        end
    end
endmodule
