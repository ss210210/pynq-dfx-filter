# build_dfx.tcl - step 3: DFX implementation (non-project flow, Vivado 2020.2)
#   config_sobel = static + sobel (full) ; others reuse the locked static routing
#   Output in out/ : config_<name>.bit (full) and config_<name>_pblock_filter_partial.bit
#   then deploy/ : files ready to copy to the PYNQ board
set root [file normalize [file dirname [info script]]]
set out  $root/out
set rms  {sobel gauss sharpen invert}
set rp   filter_rp_i
set region X1Y2

proc region_ranges {cr} {
    set res {}
    foreach pat {SLICE_X* RAMB18_X* RAMB36_X* DSP48_X*} {
        set sites [get_sites -quiet -of_objects [get_clock_regions $cr] -filter "NAME =~ $pat"]
        if {[llength $sites] == 0} continue
        set xs {}; set ys {}
        foreach s $sites {
            if {[regexp {^([A-Z0-9]+)_X([0-9]+)Y([0-9]+)$} $s -> pre x y]} { lappend xs $x; lappend ys $y }
        }
        set xs [lsort -integer $xs]; set ys [lsort -integer $ys]
        lappend res "${pre}_X[lindex $xs 0]Y[lindex $ys 0]:${pre}_X[lindex $xs end]Y[lindex $ys end]"
    }
    return $res
}

proc impl_and_bits {name} {
    global out rp
    opt_design
    place_design
    route_design
    write_checkpoint -force $out/config_${name}_routed.dcp
    report_utilization -file $out/config_${name}_util.rpt
    report_utilization -pblocks [get_pblocks pblock_filter] -file $out/config_${name}_rp_util.rpt
    report_timing_summary -file $out/config_${name}_timing.rpt
    set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
    puts "CONFIG $name WNS = $wns"
    if {$wns ne "" && $wns < 0} { puts "CRITICAL WARNING: config $name misses timing (WNS $wns)" }
    write_bitstream -force $out/config_${name}
}

# ---------- first configuration: static + sobel ----------
open_checkpoint $out/static_synth.dcp
# safety net: make sure pins and the 100 MHz PS clock are constrained
if {[llength [get_property PACKAGE_PIN [get_ports {leds[0]}]]] == 0 || [get_property PACKAGE_PIN [get_ports {leds[0]}]] eq ""} {
    puts "NOTE: reading pynq_z2.xdc"
    read_xdc $root/src/pynq_z2.xdc
}
if {[llength [get_clocks -quiet]] == 0} {
    puts "NOTE: no clocks in checkpoint, adding clk_fpga_0"
    create_clock -period 10.000 -name clk_fpga_0 [get_pins -hier -filter {NAME =~ */PS7_i/FCLKCLK[0]}]
}
set_property HD.RECONFIGURABLE 1 [get_cells $rp]
read_checkpoint -cell [get_cells $rp] $out/rm_sobel_synth.dcp

create_pblock pblock_filter
add_cells_to_pblock [get_pblocks pblock_filter] [get_cells $rp]
set ranges [region_ranges $region]
puts "pblock_filter ranges: $ranges"
resize_pblock [get_pblocks pblock_filter] -add $ranges
set_property RESET_AFTER_RECONFIG 1 [get_pblocks pblock_filter]
catch {set_property SNAPPING_MODE ON [get_pblocks pblock_filter]}

impl_and_bits sobel

update_design -cell [get_cells $rp] -black_box
lock_design -level routing
write_checkpoint -force $out/static_routed.dcp
close_design

# ---------- other configurations ----------
foreach f [lrange $rms 1 end] {
    open_checkpoint $out/static_routed.dcp
    read_checkpoint -cell [get_cells $rp] $out/rm_${f}_synth.dcp
    impl_and_bits $f
    close_design
}

# ---------- verify all configurations share the same static ----------
set extra {}
foreach f [lrange $rms 1 end] { lappend extra $out/config_${f}_routed.dcp }
if {[catch {pr_verify -initial $out/config_sobel_routed.dcp -additional $extra -file $out/pr_verify.rpt} e]} {
    puts "WARNING: pr_verify: $e"
}

# ---------- deploy folder for the board ----------
set dep $root/deploy
file mkdir $dep/dfx $dep/full
file copy -force $out/config_sobel.bit $dep/dfx/system.bit
file copy -force $out/system.hwh       $dep/dfx/system.hwh
foreach f $rms {
    file copy -force $out/config_${f}_pblock_filter_partial.bit $dep/dfx/${f}_partial.bit
    file copy -force $out/config_${f}.bit $dep/full/full_${f}.bit
    file copy -force $out/system.hwh      $dep/full/full_${f}.hwh
}
set fh [open $dep/sizes.txt w]
foreach fn [lsort [glob $dep/dfx/*.bit $dep/full/*.bit]] { puts $fh [format "%-40s %10d bytes" [file tail $fn] [file size $fn]] }
close $fh
puts "DFX DONE"
