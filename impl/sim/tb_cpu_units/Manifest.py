target = "generic"
action = "simulation"
fetchto = "../../.hdlmake_deps"
sim_tool = "ghdl"
top_module = "regfile_tb"

vhdl_standard = "2008"
ghdl_opt = "--std=08"

files = [
    "tb_regfile.vhdl",
];

modules = {
    "local": [
        "../../src",
        # "../../external_deps"
    ]
};
