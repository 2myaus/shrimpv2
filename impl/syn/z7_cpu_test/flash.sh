USB_DEVICE_DIR=/dev/bus/usb vivado \
  -mode batch -source program.tcl \
  -tclargs zedboard_top.runs/impl_1/top_cpu.bit
