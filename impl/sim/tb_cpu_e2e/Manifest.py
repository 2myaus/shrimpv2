target = "generic"
action = "simulation"
fetchto = "../../.hdlmake_deps"
sim_tool = "ghdl"
top_module = "tb_cpu"

vhdl_standard = "2008"
ghdl_opt = "--std=08 -frelaxed-rules"

files = [
    "tb_cpu.vhdl",
    "mem_tester.vhdl",
]

modules = {
    "local": [
        "../../src",
        "../../external_deps"
    ]
}

sim_post_cmd = (
    f"ghdl -r {ghdl_opt} work.{top_module}"
)

