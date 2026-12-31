# Non-project synthesis and implementation of the isolated Y/X block.
# Run in Vivado batch mode with -source <absolute path to this file>.
set here [file dirname [info script]]
if {[file pathtype $here] ne "absolute"} {set here [file join [pwd] $here]}
if {![info exists FPGA_PART]} {set FPGA_PART xc7a35tcpg236-1}
set out "$here/build_sweep"
file mkdir $out
set constraints "$out/yx_timing.xdc"
set f [open $constraints w]
puts $f {create_clock -name clk -period 10.000 [get_ports clk]}
puts $f {set_input_delay -clock clk -max 1.000 [get_ports -filter {DIRECTION == IN && NAME != clk}]}
puts $f {set_input_delay -clock clk -min 0.000 [get_ports -filter {DIRECTION == IN && NAME != clk}]}
puts $f {set_output_delay -clock clk -max 1.000 [get_ports -filter {DIRECTION == OUT}]}
puts $f {set_output_delay -clock clk -min 0.000 [get_ports -filter {DIRECTION == OUT}]}
close $f
foreach width {16 18 20} {
    set dir "$out/w$width"
    file mkdir $dir
    create_project -in_memory -part $FPGA_PART -force
    read_verilog -sv "$here/yx_compensator.sv"
    read_xdc $constraints
    synth_design -top yx_compensator -part $FPGA_PART -mode out_of_context -generic H_W=$width
    report_utilization -file "$dir/utilization_synth.rpt"
    report_timing_summary -delay_type min_max -report_unconstrained -file "$dir/timing_synth.rpt"
    opt_design
    place_design
    route_design
    report_utilization -file "$dir/utilization_route.rpt"
    report_timing_summary -delay_type min_max -report_unconstrained -file "$dir/timing_route.rpt"
    report_timing -delay_type max -max_paths 5 -file "$dir/critical_paths.rpt"
    report_route_status -file "$dir/route_status.rpt"
    write_checkpoint -force "$dir/routed.dcp"
    puts "YX_SWEEP_COMPLETE width=$width"
    close_project
}
