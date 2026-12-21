# build_static.tcl - step 1: static design (Vivado 2020.2, project mode for the block design)
#   PS7 + AXI DMA + axi_gpio_dec + axi_gpio_io, RP slot exported as AXIS/AXI-Lite ports.
#   HDMI out: AXI VDMA (24-bit BGR colour frame buffer) + clk_wiz (74.25 / 371.25 MHz) in the BD,
#   video_out.v + rgb2dvi (TMDS) in top.v
#   Output: out/static_synth.dcp (filter_rp_i is a black box), out/system.hwh, out/address_map.txt
set root [file normalize [file dirname [info script]]]
set out  $root/out
set part xc7z020clg400-1
file mkdir $out

# IP versions shipped with Vivado 2020.2 (fallback: newest version found)
array set ipver {processing_system7 5.5 proc_sys_reset 5.0 axi_dma 7.1 axi_gpio 2.0 axi_interconnect 2.1}
proc ipv {name} {
    global ipver
    if {[info exists ipver($name)]} {
        # axi_interconnect 2.1 is hidden from get_ipdefs, so use the known VLNV directly
        return xilinx.com:ip:${name}:$ipver($name)
    }
    set defs [lsort -dictionary [get_ipdefs -filter "VLNV =~ xilinx.com:ip:${name}:*"]]
    if {[llength $defs] == 0} { error "IP $name not found" }
    return [lindex $defs end]
}

create_project -force static_prj $root/static_prj -part $part
set bp [lindex [lsort [get_board_parts -quiet *pynq-z2*]] end]
puts "Board part: '$bp'"
if {$bp ne ""} { set_property board_part $bp [current_project] }

create_bd_design system

# ---- Zynq PS ----
set ps [create_bd_cell -type ip -vlnv [ipv processing_system7] processing_system7_0]
set preset [expr {$bp ne "" ? 1 : 0}]
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config [list make_external "FIXED_IO, DDR" apply_board_preset $preset Master Disable Slave Disable] $ps
set_property -dict [list CONFIG.PCW_USE_M_AXI_GP0 {1} CONFIG.PCW_USE_S_AXI_HP0 {1} \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {100}] $ps

set rst [create_bd_cell -type ip -vlnv [ipv proc_sys_reset] rst_100]

# ---- AXI DMA (simple mode, 8-bit streams) ----
set dma [create_bd_cell -type ip -vlnv [ipv axi_dma] axi_dma_0]
set_property -dict [list CONFIG.c_include_sg {0} CONFIG.c_sg_length_width {23} \
    CONFIG.c_m_axis_mm2s_tdata_width {8} CONFIG.c_m_axi_mm2s_data_width {32} \
    CONFIG.c_m_axi_s2mm_data_width {32} CONFIG.c_mm2s_burst_size {16} CONFIG.c_s2mm_burst_size {16}] $dma
if {[catch {set_property CONFIG.c_s_axis_s2mm_tdata_width {8} $dma} e]} { puts "NOTE: s2mm width: $e" }

# ---- GPIOs ----
set gd [create_bd_cell -type ip -vlnv [ipv axi_gpio] axi_gpio_dec]
set_property -dict [list CONFIG.C_GPIO_WIDTH {1} CONFIG.C_ALL_OUTPUTS {1}] $gd
set gio [create_bd_cell -type ip -vlnv [ipv axi_gpio] axi_gpio_io]
set_property -dict [list CONFIG.C_GPIO_WIDTH {4} CONFIG.C_ALL_INPUTS {1} \
    CONFIG.C_IS_DUAL {1} CONFIG.C_GPIO2_WIDTH {4} CONFIG.C_ALL_OUTPUTS_2 {1}] $gio

# ---- HDMI: AXI VDMA (read only, 24-bit BGR stream) + pixel clocks for 1280x720p60 ----
proc tryprop {cell args} {
    foreach {k v} $args {
        if {[catch {set_property CONFIG.$k $v $cell} e]} { puts "WARNING: [get_property NAME $cell] CONFIG.$k: $e" }
    }
}
set vdma [create_bd_cell -type ip -vlnv [ipv axi_vdma] axi_vdma_0]
tryprop $vdma c_include_s2mm 0 c_include_mm2s 1 c_num_fstores 2 c_m_axis_mm2s_tdata_width 24 \
    c_m_axi_mm2s_data_width 64 c_mm2s_max_burst_length 16 c_mm2s_linebuffer_depth 512 \
    c_mm2s_genlock_mode 0 c_use_mm2s_fsync 0 c_include_mm2s_dre 0
puts "VDMA: s2mm=[get_property CONFIG.c_include_s2mm $vdma] tdata=[get_property CONFIG.c_m_axis_mm2s_tdata_width $vdma] fstores=[get_property CONFIG.c_num_fstores $vdma]"
if {[get_property CONFIG.c_m_axis_mm2s_tdata_width $vdma] != 24} { error "VDMA MM2S stream width is not 24 bit" }
set ckw [create_bd_cell -type ip -vlnv [ipv clk_wiz] clk_wiz_pix]
tryprop $ckw PRIM_SOURCE Global_buffer PRIM_IN_FREQ 100.000 USE_RESET false USE_LOCKED true \
    CLKOUT1_REQUESTED_OUT_FREQ 74.250 CLKOUT2_USED true CLKOUT2_REQUESTED_OUT_FREQ 371.250
puts "clk_wiz_pix: out1=[get_property CONFIG.CLKOUT1_REQUESTED_OUT_FREQ $ckw] out2=[get_property CONFIG.CLKOUT2_REQUESTED_OUT_FREQ $ckw]"
catch {puts "clk_wiz_pix actual: [get_property CONFIG.CLKOUT1_ACTUAL_FREQ $ckw] / [get_property CONFIG.CLKOUT2_ACTUAL_FREQ $ckw]"}

# ---- interconnects ----
set ic [create_bd_cell -type ip -vlnv [ipv axi_interconnect] ps7_axi_periph]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {5}] $ic
set mic [create_bd_cell -type ip -vlnv [ipv axi_interconnect] axi_mem_ic]
set_property -dict [list CONFIG.NUM_SI {3} CONFIG.NUM_MI {1}] $mic

connect_bd_intf_net [get_bd_intf_pins processing_system7_0/M_AXI_GP0] [get_bd_intf_pins ps7_axi_periph/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins ps7_axi_periph/M00_AXI] [get_bd_intf_pins axi_dma_0/S_AXI_LITE]
connect_bd_intf_net [get_bd_intf_pins ps7_axi_periph/M01_AXI] [get_bd_intf_pins axi_gpio_dec/S_AXI]
connect_bd_intf_net [get_bd_intf_pins ps7_axi_periph/M02_AXI] [get_bd_intf_pins axi_gpio_io/S_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_dma_0/M_AXI_MM2S] [get_bd_intf_pins axi_mem_ic/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_dma_0/M_AXI_S2MM] [get_bd_intf_pins axi_mem_ic/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_mem_ic/M00_AXI] [get_bd_intf_pins processing_system7_0/S_AXI_HP0]
connect_bd_intf_net [get_bd_intf_pins ps7_axi_periph/M04_AXI] [get_bd_intf_pins axi_vdma_0/S_AXI_LITE]
connect_bd_intf_net [get_bd_intf_pins axi_vdma_0/M_AXI_MM2S] [get_bd_intf_pins axi_mem_ic/S02_AXI]

# ---- clocks / resets ----
set fclk [get_bd_pins processing_system7_0/FCLK_CLK0]
foreach p [get_bd_pins -of_objects [get_bd_cells] -filter {TYPE == clk && DIR == I}] {
    connect_bd_net $fclk $p
}
connect_bd_net [get_bd_pins processing_system7_0/FCLK_RESET0_N] [get_bd_pins rst_100/ext_reset_in]
set prst [get_bd_pins rst_100/peripheral_aresetn]
foreach p [get_bd_pins -of_objects [get_bd_cells -filter {NAME != rst_100}] -filter {TYPE == rst && DIR == I}] {
    connect_bd_net $prst $p
}

# ---- ports to the top level (RP slot, decouple, buttons, LEDs) ----
set freq [get_property CONFIG.FREQ_HZ $fclk]
create_bd_port -dir O -type clk clk_100
connect_bd_net $fclk [get_bd_ports clk_100]
create_bd_port -dir O -from 0 -to 0 -type rst rstn_100
connect_bd_net $prst [get_bd_ports rstn_100]

create_bd_intf_port -mode Master -vlnv xilinx.com:interface:axis_rtl:1.0 M_AXIS_TO_RP
connect_bd_intf_net [get_bd_intf_pins axi_dma_0/M_AXIS_MM2S] [get_bd_intf_ports M_AXIS_TO_RP]

create_bd_intf_port -mode Slave -vlnv xilinx.com:interface:axis_rtl:1.0 S_AXIS_FROM_RP
set_property -dict [list CONFIG.TDATA_NUM_BYTES {1} CONFIG.HAS_TLAST {1} CONFIG.HAS_TKEEP {1} \
    CONFIG.HAS_TREADY {1} CONFIG.FREQ_HZ $freq] [get_bd_intf_ports S_AXIS_FROM_RP]
connect_bd_intf_net [get_bd_intf_ports S_AXIS_FROM_RP] [get_bd_intf_pins axi_dma_0/S_AXIS_S2MM]

create_bd_intf_port -mode Master -vlnv xilinx.com:interface:aximm_rtl:1.0 M_AXI_FILTER
set_property -dict [list CONFIG.PROTOCOL {AXI4LITE} CONFIG.ADDR_WIDTH {32} CONFIG.DATA_WIDTH {32} \
    CONFIG.FREQ_HZ $freq] [get_bd_intf_ports M_AXI_FILTER]
connect_bd_intf_net [get_bd_intf_pins ps7_axi_periph/M03_AXI] [get_bd_intf_ports M_AXI_FILTER]
catch {set_property CONFIG.FREQ_HZ $freq [get_bd_intf_ports M_AXIS_TO_RP]}
create_bd_intf_port -mode Master -vlnv xilinx.com:interface:axis_rtl:1.0 M_AXIS_VIDEO
connect_bd_intf_net [get_bd_intf_pins axi_vdma_0/M_AXIS_MM2S] [get_bd_intf_ports M_AXIS_VIDEO]
catch {set_property CONFIG.FREQ_HZ $freq [get_bd_intf_ports M_AXIS_VIDEO]}
create_bd_port -dir O -type clk pix_clk
connect_bd_net [get_bd_pins clk_wiz_pix/clk_out1] [get_bd_ports pix_clk]
create_bd_port -dir O -type clk ser_clk
connect_bd_net [get_bd_pins clk_wiz_pix/clk_out2] [get_bd_ports ser_clk]
create_bd_port -dir O pix_locked
connect_bd_net [get_bd_pins clk_wiz_pix/locked] [get_bd_ports pix_locked]
if {[catch {set_property CONFIG.ASSOCIATED_BUSIF {M_AXIS_TO_RP:S_AXIS_FROM_RP:M_AXI_FILTER:M_AXIS_VIDEO} [get_bd_ports clk_100]} e]} {
    puts "WARNING: could not set ASSOCIATED_BUSIF on clk_100: $e"
}

create_bd_port -dir O -from 0 -to 0 decouple
connect_bd_net [get_bd_pins axi_gpio_dec/gpio_io_o] [get_bd_ports decouple]
create_bd_port -dir I -from 3 -to 0 btns
connect_bd_net [get_bd_ports btns] [get_bd_pins axi_gpio_io/gpio_io_i]
create_bd_port -dir O -from 3 -to 0 leds
connect_bd_net [get_bd_pins axi_gpio_io/gpio2_io_o] [get_bd_ports leds]

# ---- addresses: RP control registers fixed at 0x43C0_0000 ----
if {[catch {assign_bd_address -offset 0x43C00000 -range 64K \
        -target_address_space [get_bd_addr_spaces processing_system7_0/Data] \
        [get_bd_addr_segs M_AXI_FILTER/Reg]} e]} {
    puts "WARNING: fixed address for M_AXI_FILTER failed: $e"
}
assign_bd_address
set fh [open $out/address_map.txt w]
foreach s [get_bd_addr_segs -of_objects [get_bd_addr_spaces processing_system7_0/Data]] {
    puts $fh [format "%-50s %s %s" $s [get_property OFFSET $s] [get_property RANGE $s]]
}
close $fh

regenerate_bd_layout
validate_bd_design
save_bd_design

# ---- generate BD, global synthesis (so the synthesized checkpoint is self-contained) ----
set bdfile [get_files system.bd]
set_property synth_checkpoint_mode None $bdfile
generate_target all $bdfile
make_wrapper -files $bdfile -top -force

set wrapper ""
foreach cand [list \
        $root/static_prj/static_prj.gen/sources_1/bd/system/hdl/system_wrapper.v \
        $root/static_prj/static_prj.srcs/sources_1/bd/system/hdl/system_wrapper.v] {
    if {[file exists $cand]} { set wrapper $cand; break }
}
if {$wrapper eq ""} {
    set wrapper [lindex [glob -nocomplain $root/static_prj/*/sources_1/bd/system/hdl/system_wrapper.v] 0]
}
if {$wrapper eq ""} { error "system_wrapper.v not found" }
puts "Wrapper: $wrapper"

# ---- write top.v = wrapper ports (DDR, FIXED_IO, btns, leds) + RP instance + decoupling ----
set fh [open $wrapper r]; set wtxt [read $fh]; close $fh
set top_ports {}; set top_decls {}; set wires {}; set names {}
foreach line [split $wtxt "\n"] {
    if {[regexp {^\s*(input|output|inout)\s*(\[[0-9]+:[0-9]+\])?\s*([A-Za-z0-9_]+)\s*;} $line -> dir rng name]} {
        lappend names $name
        if {[regexp {^(DDR_|FIXED_IO_|btns$|leds$)} $name]} {
            lappend top_ports $name
            lappend top_decls "  $dir $rng $name;"
        } else {
            lappend wires "  wire $rng $name;"
        }
    }
}
if {![regexp {system\s+system_i\s*\((.*?)\);} $wtxt -> conns]} { error "system_i instance not found in wrapper" }
foreach need {clk_100 rstn_100 decouple M_AXIS_TO_RP_tdata M_AXIS_TO_RP_tvalid M_AXIS_TO_RP_tready M_AXIS_TO_RP_tlast \
              S_AXIS_FROM_RP_tdata S_AXIS_FROM_RP_tvalid S_AXIS_FROM_RP_tready S_AXIS_FROM_RP_tlast \
              M_AXI_FILTER_awaddr M_AXI_FILTER_wdata M_AXI_FILTER_rdata M_AXI_FILTER_bresp \
              M_AXIS_VIDEO_tdata M_AXIS_VIDEO_tvalid M_AXIS_VIDEO_tready M_AXIS_VIDEO_tuser M_AXIS_VIDEO_tlast \
              pix_clk ser_clk pix_locked} {
    if {[lsearch -exact $names $need] < 0} { error "wrapper has no port $need (ports: $names)" }
}
set fh [open $root/src/rp_glue.vh r]; set glue [read $fh]; close $fh
set fh [open $root/src/video_glue.vh r]; set vglue [read $fh]; close $fh
# HDMI connector pins
lappend top_ports hdmi_tx_clk_p hdmi_tx_clk_n hdmi_tx_d_p hdmi_tx_d_n
lappend top_decls "  output hdmi_tx_clk_p;" "  output hdmi_tx_clk_n;" "  output \[2:0\] hdmi_tx_d_p;" "  output \[2:0\] hdmi_tx_d_n;"
set fh [open $root/src/top.v w]
puts $fh "// top.v - generated by build_static.tcl, do not edit"
puts $fh "`timescale 1 ps / 1 ps"
puts $fh "module top ("
puts $fh "  [join $top_ports ",\n  "]"
puts $fh ");"
puts $fh [join $top_decls "\n"]
puts $fh [join $wires "\n"]
puts $fh ""
puts $fh "  system system_i ($conns);"
puts $fh ""
puts $fh $glue
puts $fh $vglue
if {[lsearch -exact $names S_AXIS_FROM_RP_tkeep] >= 0} {
    puts $fh "  assign S_AXIS_FROM_RP_tkeep = {8{1'b1}};"
}
puts $fh "endmodule"
close $fh

remove_files -quiet [get_files -quiet *system_wrapper.v]
add_files -norecurse [list $root/src/top.v $root/src/filter_rp_bb.v $root/src/video_out.v $root/src/hdmi_tx.vhd]
add_files -norecurse [glob $root/src/rgb2dvi/*.vhd]
add_files -fileset constrs_1 -norecurse [list $root/src/pynq_z2.xdc $root/src/rgb2dvi/rgb2dvi.xdc]
set_property top top [current_fileset]
update_compile_order -fileset sources_1

# ---- synthesize static ----
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} { error "synth_1 failed, see static_prj/static_prj.runs/synth_1/runme.log" }
# open the run so that all constraints (PS7 clock, IP XDCs, pynq_z2.xdc) are embedded in the checkpoint
open_run synth_1 -name synth_1
write_checkpoint -force $out/static_synth.dcp
close_design

set hwh [lindex [get_files -all -of_objects $bdfile *system.hwh] 0]
if {$hwh eq ""} { set hwh [lindex [glob -nocomplain $root/static_prj/*/sources_1/bd/system/hw_handoff/system.hwh] 0] }
if {$hwh ne ""} { file copy -force $hwh $out/system.hwh } else { puts "WARNING: system.hwh not found" }
puts "STATIC DONE"
close_project
