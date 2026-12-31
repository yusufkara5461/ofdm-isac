# Set H_W to 16, 18 or 20 before sourcing in an empty Vivado session.
set here [file dirname [info script]]
if {[file pathtype $here] ne "absolute"} {set here [file join [pwd] $here]}
if {![info exists H_W]} {set H_W 18}
if {$H_W ni {16 18 20}} {error "H_W must be 16, 18 or 20"}
if {![info exists FPGA_PART]} {set FPGA_PART xc7a35tcpg236-1}
set rtl "$here/yx_compensator.sv"
if {![file exists $rtl]} {error "Write yx_compensator.sv first, following README.md"}
set vectors [file normalize "$here/../../matlab/test_vectors"]
set project_file "$here/build_w$H_W/yx_w$H_W.xpr"
if {[file exists $project_file]} {
  open_project $project_file
} else {
  create_project yx_w$H_W "$here/build_w$H_W" -part $FPGA_PART
}
add_files -norecurse $rtl
add_files -fileset sim_1 -norecurse "$here/tb_yx.sv"
set_property top yx_compensator [get_filesets sources_1]
set_property generic "H_W=$H_W" [get_filesets sources_1]
set_property top tb_yx [get_filesets sim_1]
set_property generic "H_W=$H_W" [get_filesets sim_1]
set_property -name xsim.simulate.xsim.more_options -value "-testplusarg \"VECTORS=$vectors\"" -objects [get_filesets sim_1]
set_property xsim.simulate.runtime {all} [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
