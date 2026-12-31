action = "synthesis"
target = "xilinx"

syn_device = "xc7z020"
syn_grade = "-1"
syn_package = "clg400"
syn_top = "top_cpu"
syn_project = "zedboard_top"
syn_tool = "vivado"
vhdl_standard = "2008"

fetchto = "../../.hdlmake_deps"

files = [
    "top_cpu.vhdl",
    "mem.vhdl",
    "arty_z7.xdc",
    "clk_wiz_0.xci",
]

modules = {
    "local": [
        "../../src",
        "../../external_deps"
    ]
}
