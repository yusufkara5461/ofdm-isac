# Vivado Tcl Console: set FFT_W 16; source /path/to/create_project.tcl
set here [file dirname [info script]]
if {[file pathtype $here] ne "absolute"} {set here [file join [pwd] $here]}
if {![info exists FFT_W]} {set FFT_W 16}
if {$FFT_W ni {8 10 12 14 16}} {error "FFT_W must be 8,10,12,14,16"}
# Form 3 specifies XC7A35T; package/speed are an initial synthesis target.
if {![info exists FPGA_PART]} {set FPGA_PART xc7a35tcpg236-1}
set project_file "$here/build_w$FFT_W/fft_w$FFT_W.xpr"
if {[file exists $project_file]} {
  open_project $project_file
} else {
  create_project fft_w$FFT_W "$here/build_w$FFT_W" -part $FPGA_PART
}
if {[llength [get_ips fft256]] == 0} {
  create_ip -name xfft -vendor xilinx.com -library ip -version 9.1 -module_name fft256
}
set_property -dict [list CONFIG.transform_length {256} \
  CONFIG.implementation_options {radix_2_burst_io} \
  CONFIG.data_format {fixed_point} CONFIG.input_width $FFT_W \
  CONFIG.phase_factor_width {16} CONFIG.scaling_options {unscaled} \
  CONFIG.rounding_modes {convergent_rounding} CONFIG.output_ordering {natural_order} \
  CONFIG.throttle_scheme {nonrealtime} CONFIG.aresetn {true}] [get_ips fft256]
generate_target all [get_ips fft256]
add_files -fileset sim_1 "$here/tb_fft.sv"
set_property top tb_fft [get_filesets sim_1]
set_property generic "W=$FFT_W" [get_filesets sim_1]
set input_file "$here/vectors/input_w$FFT_W.txt"
if {![file exists $input_file]} {error "Run prepare_fft_test($FFT_W) in MATLAB first"}
set_property -name xsim.simulate.xsim.more_options -value \
  "-testplusarg INPUT=$input_file -testplusarg OUTPUT=$here/vectors/output_w$FFT_W.txt" -objects [get_filesets sim_1]
set_property xsim.simulate.runtime {all} [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation
