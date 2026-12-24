action = "simulation"
sim_tool = "ghdl"
top_module = "tb_memory_controller"

files = ["tb_memory_controller.vhd"]

modules = {
    "local": [
        "../../src",
        "../../ip/general-cores",
    ],
}
