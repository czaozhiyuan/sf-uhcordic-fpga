# Non-Project Batch Vivado 2020.2 OOC Synthesis, Place & Route, Timing, and SAIF Power Script
# Usage:
#   vivado -mode batch -source vivado_impl.tcl -tclargs <top> <part> <period_ns> <W> <LANES> <out_prefix> <saif_path> <saif_strip>

if { $argc < 8 } {
    puts "ERROR: Expected 8 arguments: top part period_ns W LANES out_prefix saif_path saif_strip"
    exit 1
}

set top_module [lindex $argv 0]
set part_name  [lindex $argv 1]
set period_ns  [lindex $argv 2]
set data_width [lindex $argv 3]
set lanes      [lindex $argv 4]
set out_prefix [lindex $argv 5]
set saif_path  [lindex $argv 6]
set saif_strip [lindex $argv 7]

set proj_root "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
set rtl_dir   "${proj_root}/rtl"

set_param general.maxThreads 8

# Read all RTL sources
read_verilog "${rtl_dir}/range_reduction.v"
read_verilog "${rtl_dir}/coarse_rom_16bit.v"
read_verilog "${rtl_dir}/coarse_rom_24bit.v"
read_verilog "${rtl_dir}/sf_uhcordic_core.v"
read_verilog "${rtl_dir}/sf_uhcordic_array.v"
read_verilog "${rtl_dir}/baseline_std_cordic.v"
read_verilog "${rtl_dir}/baseline_pwl_lut.v"

# OOC synthesis with exact generics
if { $top_module eq "sf_uhcordic_array" } {
    synth_design -top $top_module -part $part_name -mode out_of_context \
        -max_bram 0 -max_dsp 0 \
        -generic DATA_WIDTH=$data_width -generic LANES=$lanes
} else {
    synth_design -top $top_module -part $part_name -mode out_of_context \
        -generic DATA_WIDTH=$data_width
}

# Clock constraint
create_clock -period $period_ns -name clk [get_ports clk]

# Full Implementation: Opt -> Place -> Route
opt_design
place_design
route_design

# Reports
file mkdir [file dirname $out_prefix]
report_utilization -file "${out_prefix}_util.rpt"
report_timing_summary -delay_type max -report_unconstrained -max_paths 5 -file "${out_prefix}_timing.rpt"

# SAIF power annotation if provided
if { $saif_path ne "NONE" && [file exists $saif_path] } {
    if { [catch { read_saif -strip_path $saif_strip $saif_path } err] } {
        puts "WARN: read_saif failed ($err), falling back to vectorless power."
    } else {
        puts "INFO: SAIF annotated from $saif_path (strip=$saif_strip)"
    }
}
report_power -file "${out_prefix}_power.rpt"

# Print WNS for automated fmax bisection
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
puts "VIVADO_IMPL_DONE TOP=${top_module} PART=${part_name} PERIOD=${period_ns} WNS=${wns}"
exit 0
