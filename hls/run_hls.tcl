# run_hls.tcl - Vitis HLS 2020.2 batch flow for the four filters
#   csim -> csynth -> cosim -> export IP (ip_catalog)
# Run from the hls folder:  vitis_hls -f run_hls.tcl
set filters {sobel gauss sharpen invert}
set do_cosim 1
set summary [open "results.txt" w]

proc fix_ippack {ipdir} {
    set fn [file join $ipdir run_ippack.tcl]
    set fh [open $fn r]; set txt [read $fh]; close $fh
    regsub {set Revision\s+"[0-9]+"} $txt {set Revision    "2112180000"} txt
    set fh [open $fn w]; puts -nonewline $fh $txt; close $fh
    set here [pwd]
    cd $ipdir
    catch {exec cmd /c pack.bat > pack_fix.log 2>@1}
    cd $here
    if {![file exists [file join $ipdir component.xml]]} { error "IP packaging failed, see $ipdir/pack_fix.log" }
    puts "IP packaged with patched revision: $ipdir"
}

foreach f $filters {
    set top ${f}_filter
    set def "-DFILTER_[string toupper $f]"
    puts "==================== $top ===================="
    set status "OK"
    if {[catch {
        open_project -reset prj_$f
        set_top $top
        add_files src/$f.cpp -cflags "-Isrc"
        add_files -tb src/tb.cpp -cflags "-Isrc $def"
        open_solution -reset sol1 -flow_target vivado
        set_part xc7z020clg400-1
        create_clock -period 10 -name default
        csim_design
        csynth_design
        if {$do_cosim} { cosim_design -rtl verilog }
        if {[catch {export_design -format ip_catalog -rtl verilog -vendor ncue -library rsdv -version 1.0 \
                -display_name $top -description "3x3 $f filter (AXIS 8-bit)"}]} {
            # Vivado 2020.2 Y2K22 bug: core_revision (YYMMDDHHMM) overflows -> patch and repack
            fix_ippack prj_$f/sol1/impl/ip
        }
        close_project
    } err]} {
        set status "FAILED: $err"
        catch {close_project}
    }
    puts $summary "$top : $status"
    flush $summary
}
close $summary
exit
