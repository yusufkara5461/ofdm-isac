# Measure routed register-to-register timing with explicit boundary registers.
set here [file dirname [info script]]
if {[file pathtype $here] ne "absolute"} {set here [file join [pwd] $here]}
if {![info exists FPGA_PART]} {set FPGA_PART xc7a35tcpg236-1}
set out "$here/build_sweep/harness"
file mkdir $out
set constraints "$out/clock.xdc"
set f [open $constraints w]
puts $f {create_clock -name clk -period 10.000 [get_ports clk]}
puts $f {set_false_path -from [get_ports -filter {DIRECTION == IN && NAME != clk}]}
puts $f {set_false_path -to [get_ports -filter {DIRECTION == OUT}]}
close $f
foreach width {16 18 20} {
    set dir "$out/w$width"
    file mkdir $dir
    create_project -in_memory -part $FPGA_PART -force
    read_verilog -sv "$here/yx_compensator.sv"
    read_verilog -sv "$here/yx_timing_harness.sv"
    read_xdc $constraints
    synth_design -top yx_timing_harness -part $FPGA_PART -mode out_of_context -generic H_W=$width
    # Model a legal source for the externally supplied global clock.
    set clock_site [lindex [get_sites -filter {SITE_TYPE == BUFGCTRL}] 0]
    if {$clock_site ne ""} {set_property HD.CLK_SRC $clock_site [get_ports clk]}
    opt_design
    place_design
    route_design
    report_timing_summary -delay_type min_max -report_unconstrained -file "$dir/timing_route.rpt"
    report_timing -delay_type max -max_paths 5 -file "$dir/critical_paths.rpt"
    report_route_status -file "$dir/route_status.rpt"
    puts "YX_HARNESS_COMPLETE width=$width"
    close_project
}
