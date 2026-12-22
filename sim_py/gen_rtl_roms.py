"""Generate pure Verilog-2001 case-statement distributed ROM files for 16-bit and 24-bit."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from golden_model import SFUHCordicConfig, SFUHCordicModel, calibrate_bias


def emit_rom_module(cfg: SFUHCordicConfig, mod_name: str, out_path: str):
    cfg = calibrate_bias(cfg, n_samples=4096)
    m = SFUHCordicModel(cfg)
    W_int = cfg.int_width
    M = cfg.M
    n_entries = 1 << M
    addr_w = M + 1

    lines = [
        f"// Auto-generated distributed coarse ROM for {mod_name} (W={cfg.data_width}, M={M}, G={cfg.guard_bits})",
        f"// Address = {{mode, idx[{M-1}:0]}} -> {2*n_entries} entries (fits in LUT6 for M=5)",
        f"(* rom_style = \"distributed\" *)",
        f"module {mod_name} (",
        f"    input  wire [{addr_w-1}:0] addr,",
        f"    output reg  signed [{W_int-1}:0] x0_out,",
        f"    output reg  signed [{W_int-1}:0] y0_out",
        f");",
        f"    always @(*) begin",
        f"        case (addr)",
    ]
    for idx in range(n_entries):
        lines.append(f"            {addr_w}'d{idx}: begin x0_out = {W_int}'sd{m.lut_cos[idx]}; y0_out = {W_int}'sd{m.lut_sin[idx]}; end")
    for idx in range(n_entries):
        a = n_entries + idx
        lines.append(f"            {addr_w}'d{a}: begin x0_out = {W_int}'sd{m.lut_cosh[idx]}; y0_out = {W_int}'sd{m.lut_sinh[idx]}; end")
    lines += [
        f"            default: begin x0_out = {W_int}'sd0; y0_out = {W_int}'sd0; end",
        f"        endcase",
        f"    end",
        f"endmodule",
        "",
    ]
    with open(out_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"Emitted {out_path}")


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    rtl = os.path.join(root, "rtl")
    emit_rom_module(
        SFUHCordicConfig(16, 12, 14, 5, 4, 3, "radix4_sd", True),
        "coarse_rom_16bit",
        os.path.join(rtl, "coarse_rom_16bit.v"),
    )
    emit_rom_module(
        SFUHCordicConfig(24, 20, 22, 6, 8, 4, "radix4_sd", True),
        "coarse_rom_24bit",
        os.path.join(rtl, "coarse_rom_24bit.v"),
    )
