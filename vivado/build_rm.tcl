# build_rm.tcl - step 2: out-of-context synthesis of the four reconfigurable modules
#   Output: out/rm_<name>_synth.dcp
set root [file normalize [file dirname [info script]]]
set hls  [file normalize $root/../hls]
set out  $root/out
set part xc7z020clg400-1
file mkdir $out

foreach f {sobel gauss sharpen invert} {
    puts "==================== RM $f ===================="
    set vdir $hls/prj_$f/sol1/impl/ip/hdl/verilog
    if {![file isdirectory $vdir]} { error "HLS output for $f not found: $vdir (run hls/run_hls.bat first)" }
    create_project -in_memory -part $part
    read_verilog [glob $vdir/*.v]
    read_verilog $root/src/rm_$f.v
    foreach d [glob -nocomplain $vdir/*.dat] { catch {add_files -norecurse $d} }
    read_xdc -mode out_of_context $root/src/rm_ooc.xdc
    set here [pwd]
    cd $vdir
    synth_design -mode out_of_context -top filter_rp -part $part
    cd $here
    write_checkpoint -force $out/rm_${f}_synth.dcp
    report_utilization -file $out/rm_${f}_synth_util.rpt
    close_project
}
puts "RM DONE"
