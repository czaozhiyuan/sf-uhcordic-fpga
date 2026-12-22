# Build Full AX7020 On-Board Implementation + ILA Probes + Bitstream
# Usage: vivado -mode batch -source scripts/build_ax7020_board.tcl

set proj_root "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
set rtl_dir   "${proj_root}/rtl"
set rpt_dir   "${proj_root}/results/vivado_rpt/ax7020_board"
file mkdir $rpt_dir

set_param general.maxThreads 8

read_verilog "${rtl_dir}/range_reduction.v"
read_verilog "${rtl_dir}/coarse_rom_16bit.v"
read_verilog "${rtl_dir}/coarse_rom_24bit.v"
read_verilog "${rtl_dir}/sf_uhcordic_core.v"
read_verilog "${rtl_dir}/fpga_board_top.v"
read_xdc     "${proj_root}/constraints/ax7020_top.xdc"

synth_design -top fpga_board_top -part xc7z020clg400-1

# Insert ILA debug core for all (* mark_debug = "true" *) nets
create_debug_core u_ila_0 ila
set_property C_DATA_DEPTH 1024 [get_debug_cores u_ila_0]
set_property C_TRIGIN_EN false [get_debug_cores u_ila_0]
set_property C_TRIGOUT_EN false [get_debug_cores u_ila_0]
set_property ALL_PROBE_SAME_MU true [get_debug_cores u_ila_0]
set_property ALL_PROBE_SAME_MU_CNT 1 [get_debug_cores u_ila_0]
set_property port_width 1 [get_debug_ports u_ila_0/clk]
connect_debug_port u_ila_0/clk [get_nets [list sys_clk_IBUF_BUFG]]

set dbg_nets [get_nets -hierarchical -filter {MARK_DEBUG == 1}]
if { [llength $dbg_nets] > 0 } {
    set_property port_width [llength $dbg_nets] [get_debug_ports u_ila_0/probe0]
    connect_debug_port u_ila_0/probe0 $dbg_nets
}

opt_design
place_design
route_design

report_utilization    -file "${rpt_dir}/board_util.rpt"
report_timing_summary -file "${rpt_dir}/board_timing.rpt"
report_power          -file "${rpt_dir}/board_power.rpt"

write_bitstream -force "${rpt_dir}/sf_uhcordic_ax7020.bit"
write_debug_probes -force "${rpt_dir}/sf_uhcordic_ax7020.ltx"

puts "BOARD_BUILD_DONE"
exit 0
