# Copyright (c) 2026 ETH Zurich and University of Bologna.
# Solderpad Hardware License, Version 0.51, see LICENSE for details.
# SPDX-License-Identifier: SHL-0.51

# Signoff timing: extract RC from the detailed routes and time the finished
# database at the slow, typical and fast corners. Read-only: the database is not
# written back (extract_parasitics drops metal patches).
#
# The reports of the implementation stages use global-route estimates and only
# the tt and ff corners, so they cannot show a slow-corner violation.
#
# Run through run_sta.sh, which sets the STA_* variables.

set odb    $::env(STA_ODB)
set sdc    $::env(STA_SDC)
set outdir $::env(STA_OUT)
set corners {ss tt ff}

define_corners {*}$corners
foreach c $corners {
    foreach lib $::env(STA_LIBS_$c) { read_liberty -corner $c $lib }
}
read_db $odb
read_sdc $sdc

define_process_corner -ext_model_index 0 X
extract_parasitics -ext_model_file $::env(STA_RCX_RULES)
write_spef $outdir/croc.spef
foreach c $corners { read_spef -corner $c $outdir/croc.spef }
report_parasitic_annotation

foreach c $corners {
    foreach {kind delay} {setup max hold min} {
        set f $outdir/${kind}_$c.rpt
        report_checks -corner $c -path_delay $delay -group_count 20 -unique_paths_to_endpoint \
            -fields {slew cap input nets fanout} -format full_clock_expanded > $f
        set wns 0.0
        set tns 0.0
        set nviol 0
        set worst ""
        foreach pe [find_timing_paths -corner $c -path_delay $delay -group_count 100000 -sort_by_slack] {
            set s [get_property $pe slack]
            if {$worst eq "" || $s < $worst} { set worst $s }
            if {$s < 0} { incr nviol; set tns [expr {$tns + $s}] }
        }
        puts "STA $c $kind worst_slack=$worst tns=$tns violations=$nviol"
    }
    report_check_types -corner $c -max_slew -max_capacitance -max_fanout -violators > $outdir/electrical_$c.rpt
}
report_check_types -max_slew -max_capacitance -violators > $outdir/electrical_all.rpt
puts "STA all max_slew_violations=[sta::max_slew_violation_count] max_cap_violations=[sta::max_capacitance_violation_count] max_fanout_violations=[sta::max_fanout_violation_count]"
puts "STA done"
