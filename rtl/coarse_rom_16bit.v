// Auto-generated distributed coarse ROM for coarse_rom_16bit (W=16, M=5, G=3)
// Address = {mode, idx[4:0]} -> 64 entries (fits in LUT6 for M=5)
(* rom_style = "distributed" *)
module coarse_rom_16bit (
    input  wire [5:0] addr,
    output reg  signed [19:0] x0_out,
    output reg  signed [19:0] y0_out
);
    always @(*) begin
        case (addr)
            6'd0: begin x0_out = 20'sd131056; y0_out = 20'sd2048; end
            6'd1: begin x0_out = 20'sd130928; y0_out = 20'sd6142; end
            6'd2: begin x0_out = 20'sd130672; y0_out = 20'sd10230; end
            6'd3: begin x0_out = 20'sd130289; y0_out = 20'sd14307; end
            6'd4: begin x0_out = 20'sd129778; y0_out = 20'sd18371; end
            6'd5: begin x0_out = 20'sd129141; y0_out = 20'sd22417; end
            6'd6: begin x0_out = 20'sd128377; y0_out = 20'sd26441; end
            6'd7: begin x0_out = 20'sd127488; y0_out = 20'sd30440; end
            6'd8: begin x0_out = 20'sd126475; y0_out = 20'sd34408; end
            6'd9: begin x0_out = 20'sd125338; y0_out = 20'sd38343; end
            6'd10: begin x0_out = 20'sd124079; y0_out = 20'sd42240; end
            6'd11: begin x0_out = 20'sd122699; y0_out = 20'sd46097; end
            6'd12: begin x0_out = 20'sd121199; y0_out = 20'sd49908; end
            6'd13: begin x0_out = 20'sd119580; y0_out = 20'sd53670; end
            6'd14: begin x0_out = 20'sd117845; y0_out = 20'sd57380; end
            6'd15: begin x0_out = 20'sd115994; y0_out = 20'sd61034; end
            6'd16: begin x0_out = 20'sd114031; y0_out = 20'sd64629; end
            6'd17: begin x0_out = 20'sd111956; y0_out = 20'sd68160; end
            6'd18: begin x0_out = 20'sd109771; y0_out = 20'sd71625; end
            6'd19: begin x0_out = 20'sd107480; y0_out = 20'sd75020; end
            6'd20: begin x0_out = 20'sd105083; y0_out = 20'sd78341; end
            6'd21: begin x0_out = 20'sd102584; y0_out = 20'sd81586; end
            6'd22: begin x0_out = 20'sd99985; y0_out = 20'sd84752; end
            6'd23: begin x0_out = 20'sd97288; y0_out = 20'sd87834; end
            6'd24: begin x0_out = 20'sd94496; y0_out = 20'sd90831; end
            6'd25: begin x0_out = 20'sd91612; y0_out = 20'sd93739; end
            6'd26: begin x0_out = 20'sd88639; y0_out = 20'sd96556; end
            6'd27: begin x0_out = 20'sd85578; y0_out = 20'sd99278; end
            6'd28: begin x0_out = 20'sd82435; y0_out = 20'sd101904; end
            6'd29: begin x0_out = 20'sd79210; y0_out = 20'sd104430; end
            6'd30: begin x0_out = 20'sd75909; y0_out = 20'sd106854; end
            6'd31: begin x0_out = 20'sd72533; y0_out = 20'sd109173; end
            6'd32: begin x0_out = 20'sd131088; y0_out = 20'sd2048; end
            6'd33: begin x0_out = 20'sd131216; y0_out = 20'sd6146; end
            6'd34: begin x0_out = 20'sd131472; y0_out = 20'sd10250; end
            6'd35: begin x0_out = 20'sd131857; y0_out = 20'sd14365; end
            6'd36: begin x0_out = 20'sd132370; y0_out = 20'sd18493; end
            6'd37: begin x0_out = 20'sd133013; y0_out = 20'sd22639; end
            6'd38: begin x0_out = 20'sd133785; y0_out = 20'sd26807; end
            6'd39: begin x0_out = 20'sd134689; y0_out = 20'sd31002; end
            6'd40: begin x0_out = 20'sd135723; y0_out = 20'sd35227; end
            6'd41: begin x0_out = 20'sd136891; y0_out = 20'sd39486; end
            6'd42: begin x0_out = 20'sd138192; y0_out = 20'sd43784; end
            6'd43: begin x0_out = 20'sd139627; y0_out = 20'sd48124; end
            6'd44: begin x0_out = 20'sd141200; y0_out = 20'sd52512; end
            6'd45: begin x0_out = 20'sd142910; y0_out = 20'sd56951; end
            6'd46: begin x0_out = 20'sd144760; y0_out = 20'sd61445; end
            6'd47: begin x0_out = 20'sd146751; y0_out = 20'sd66000; end
            6'd48: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd49: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd50: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd51: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd52: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd53: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd54: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd55: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd56: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd57: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd58: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd59: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd60: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd61: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd62: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            6'd63: begin x0_out = 20'sd147800; y0_out = 20'sd68301; end
            default: begin x0_out = 20'sd0; y0_out = 20'sd0; end
        endcase
    end
endmodule
