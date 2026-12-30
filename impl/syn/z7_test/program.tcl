if {$argc != 1} {
    error "Supply the bitstream path using -tclargs design.bit"
}
set bitstream [file normalize [lindex $argv 0]]
if {![file isfile $bitstream]} {
    error "Bitstream not found: $bitstream"
}

open_hw_manager
connect_hw_server
open_hw_target

set devices [get_hw_devices -quiet xc7z020*]
if {[llength $devices] != 1} {
    error "Expected one XC7Z020 device; found: $devices"
}
set device [lindex $devices 0]
current_hw_device $device
set_property PROGRAM.FILE $bitstream $device
program_hw_devices $device

close_hw_manager
