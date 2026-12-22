# Flash AX7020 (xc7z020clg400-1) Bitstream + ILA Probes and Capture 1024 Real Silicon Samples
# Usage: vivado -mode batch -source scripts/program_and_capture_ila.tcl

set proj_root "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
set bit_file  "${proj_root}/results/vivado_rpt/ax7020_board/sf_uhcordic_ax7020.bit"
set ltx_file  "${proj_root}/results/vivado_rpt/ax7020_board/sf_uhcordic_ax7020.ltx"
set csv_out   "${proj_root}/results/sim_logs/ax7020_ila_capture.csv"

open_hw_manager
connect_hw_server -allow_non_jtag

set targets [get_hw_targets]
puts "HW_TARGETS: $targets"
if { [llength $targets] == 0 } {
    puts "ERROR: No hardware targets found!"
    exit 1
}

open_hw_target [lindex $targets 0]
set devs [get_hw_devices]
puts "HW_DEVICES: $devs"

set dev [lindex [get_hw_devices xc7z020*] 0]
if { $dev eq "" } {
    set dev [lindex $devs 0]
}
puts "SELECTED_DEVICE: $dev"
current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev

set_property PROGRAM.FILE $bit_file $dev
set_property PROBES.FILE  $ltx_file $dev
set_property FULL_PROBES.FILE $ltx_file $dev

puts "PROGRAMMING_DEVICE..."
program_hw_devices $dev
refresh_hw_device $dev

set ilas [get_hw_ilas]
puts "HW_ILAS: $ilas"
if { [llength $ilas] == 0 } {
    puts "ERROR: No ILA cores detected after programming!"
    exit 2
}

set ila [lindex $ilas 0]
run_hw_ila -trigger_now $ila
wait_on_hw_ila $ila
upload_hw_ila_data $ila
write_hw_ila_data -csv_file -force $csv_out [current_hw_ila_data]
puts "ILA_CAPTURE_DONE: $csv_out"

close_hw_target
disconnect_hw_server
close_hw_manager
exit 0
