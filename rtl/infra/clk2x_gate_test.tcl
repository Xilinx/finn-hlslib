#############################################################################
# Copyright Advanced Micro Devices, Inc.
# SPDX-License-Identifier: MIT
#
# @brief Standalone block-design regression of gates through hierarchy pins.
# @author Thomas Keller <github@tafk.dev>
#
# Run from a writable build directory:
# vivado -mode batch -source <rtl>/infra/clk2x_gate_test.tcl
# An optional first Tcl argument selects the part.
#############################################################################

set source_dir [file dirname [file normalize [info script]]]

proc gate_test_hierarchy {path} {
    create_bd_cell -type hier $path
    create_bd_intf_pin -mode Slave -vlnv xilinx.com:interface:axis_rtl:1.0 $path/s_axis_input
    create_bd_intf_pin -mode Master -vlnv xilinx.com:interface:axis_rtl:1.0 $path/m_axis_output
}

proc gate_test_run {source_dir part} {
    # An on-disk project lets Vivado resolve module references automatically.
    set out [file normalize clk2x_gate_test]
    file mkdir $out
    set fp [open $out/leaf.v w]
    puts $fp {
module leaf (
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 clk CLK" *)
    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF s_axis_input:m_axis_output" *)
    input clk,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 s_axis_input TDATA" *)
    input [31:0] s_axis_input_tdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 s_axis_input TVALID" *)
    input s_axis_input_tvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 s_axis_input TREADY" *)
    output s_axis_input_tready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 m_axis_output TDATA" *)
    output [31:0] m_axis_output_tdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 m_axis_output TVALID" *)
    output m_axis_output_tvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 m_axis_output TREADY" *)
    input m_axis_output_tready
);
    assign m_axis_output_tdata = s_axis_input_tdata;
    assign m_axis_output_tvalid = s_axis_input_tvalid;
    assign s_axis_input_tready = m_axis_output_tready;
endmodule
}
    close $fp
    create_project -force gated $out/project -part $part
    add_files -norecurse $out/leaf.v
    source $source_dir/clk2x_gen.tcl
    create_bd_design gated

    # Supply exactly the clock and reset pins that clk2x_gate connects to.
    create_bd_cell -type hier clk2x_domain
    create_bd_pin -dir O -type clk clk2x_domain/clk
    create_bd_pin -dir O -type rst clk2x_domain/rst_n

    gate_test_hierarchy one
    create_bd_cell -type module -reference leaf one/leaf
    gate_test_hierarchy two
    gate_test_hierarchy two/inner
    create_bd_cell -type module -reference leaf two/inner/leaf
    foreach path {one two/inner} {
        foreach name {s_axis_input m_axis_output} {
            connect_bd_intf_net [get_bd_intf_pins $path/$name] \
                [get_bd_intf_pins $path/leaf/$name]
        }
    }
    foreach name {s_axis_input m_axis_output} {
        connect_bd_intf_net [get_bd_intf_pins two/$name] \
            [get_bd_intf_pins two/inner/$name]
    }

    foreach {pin port} {one/s_axis_input s_axis_0 one/m_axis_output m_axis_0 \
                        two/s_axis_input s_axis_1 two/m_axis_output m_axis_1} {
        set gate [clk2x_gate [get_bd_intf_pins $pin] $port $out]
        set widths [dict create]
        foreach p [get_bd_pins -of_objects [get_bd_intf_pins $gate/outer]] {
            set left [get_property LEFT $p]
            set width [expr {$left eq "" ? 1 : abs($left - [get_property RIGHT $p]) + 1}]
            dict set widths [get_property NAME $p] $width
        }
        foreach {signal expected} {outer_tdata 32 outer_tvalid 1 outer_tready 1} {
            if {![dict exists $widths $signal] || [dict get $widths $signal] != $expected} {
                error "gate width: $pin/$signal must be $expected bits; got $widths"
            }
        }
        puts "GATE PASS $pin $widths"
    }

    gate_test_hierarchy empty
    if {![catch {clk2x_gate [get_bd_intf_pins empty/s_axis_input] unused $out} msg] \
        || ![string match {*empty/s_axis_input connects to no cell pin inside its hierarchy*} $msg]} {
        error "empty hierarchy must be refused by name; got $msg"
    }
    puts "REFUSAL PASS $msg"
    close_project
}

set part xczu3eg-sbva484-1-e
if {[llength $argv] > 0} { set part [lindex $argv 0] }
if {[catch {gate_test_run $source_dir $part} msg options]} {
    puts "RESULT FAIL $msg"
    puts [dict get $options -errorinfo]
    exit 1
}
puts "RESULT PASS top=clk2x_gate_test stage=block_design part=$part gates=4 signals=12 data_width_checks=4 refusals=1"
exit 0
