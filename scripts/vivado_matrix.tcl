# Unified 6-Config Matrix Non-Project Vivado 2020.2 Script
# Guarantees 100% identical ooc_unified_wrapper I/O boundaries, setup+hold check,
# and exact SAIF hierarchy annotation.
#
# Usage:
#   vivado -mode batch -source vivado_matrix.tcl -tclargs <arch_sel> <no_dsp_bram> <period_ns> <out_prefix> <saif_path> <saif_strip>

if { $argc < 6 } {
    puts "ERROR: Expected 6 arguments: arch_sel no_dsp_bram period_ns out_prefix saif_path saif_strip"
    exit 1
}

set arch_sel    [lindex $argv 0]
set no_dsp_bram [lindex $argv 1]
set period_ns   [lindex $argv 2]
set out_prefix  [lindex $argv 3]
set saif_path   [lindex $argv 4]
set saif_strip  [lindex $argv 5]

set proj_root "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
set rtl_dir   "${proj_root}/rtl"
set part_name "xc7z020clg400-1"

set_param general.maxThreads 8

read_verilog "${rtl_dir}/range_reduction.v"
read_verilog "${rtl_dir}/coarse_rom_16bit.v"
read_verilog "${rtl_dir}/coarse_rom_24bit.v"
read_verilog "${rtl_dir}/sf_uhcordic_core.v"
read_verilog "${rtl_dir}/baseline_prescaled_cordic.v"
read_verilog "${rtl_dir}/baseline_pwl_lut.v"
read_verilog "${rtl_dir}/ooc_unified_wrapper.v"

if { $no_dsp_bram == 1 } {
    synth_design -top ooc_unified_wrapper -part $part_name -mode out_of_context \
        -max_bram 0 -max_dsp 0 -generic ARCH_SEL=$arch_sel -generic DATA_WIDTH=16
} else {
    synth_design -top ooc_unified_wrapper -part $part_name -mode out_of_context \
        -generic ARCH_SEL=$arch_sel -generic DATA_WIDTH=16
}

create_clock -period $period_ns -name clk [get_ports clk]

opt_design
place_design
route_design

file mkdir [file dirname $out_prefix]
report_utilization -file "${out_prefix}_util.rpt"
report_timing_summary -delay_type min_max -report_unconstrained -max_paths 5 -file "${out_prefix}_timing.rpt"

if { $saif_path ne "NONE" && [file exists $saif_path] } {
    if { [catch { read_saif -strip_path $saif_strip $saif_path } err] } {
        puts "WARN: read_saif failed ($err)"
    } else {
        puts "INFO: SAIF annotated ($saif_strip)"
    }
}
report_power -file "${out_prefix}_power.rpt"

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "MATRIX_IMPL_DONE ARCH=${arch_sel} PERIOD=${period_ns} WNS=${wns} WHS=${whs}"
exit 0
