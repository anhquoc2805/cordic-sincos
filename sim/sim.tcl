# Vivado 2022.2: trong phiên mới, source <duong_dan>/sim/sim.tcl
# Tùy chọn trước source: set tb tb_axi  (mặc định tb_cordic_core).
set root [file normalize [file join [file dirname [info script]] ..]]
if {![info exists tb]} {set tb tb_cordic_core}
if {$tb ni {tb_cordic_core tb_axi tb_sweep}} {error "Unknown testbench"}
if {[llength [get_projects -quiet]]} {error "Open a fresh Vivado session for simulation"}
create_project sim_$tb [file join $root build sim_$tb] -part xc7a35ticsg324-1L -force
add_files -norecurse [glob [file join $root rtl *.v]]
set_property top cordic_ip_v1_0 [get_filesets sources_1]
add_files -fileset sim_1 -norecurse [file join $root tb $tb.v]
set_property top $tb [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
set_property xsim.simulate.runtime 0ns [get_filesets sim_1]
launch_simulation
if {$tb eq "tb_cordic_core"} {
    catch {add_wave /tb_cordic_core/dut/*}
} elseif {$tb eq "tb_axi"} {
    catch {add_wave /tb_axi/dut/u_axi/*}
}
run all
