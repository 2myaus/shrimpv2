target = "ghdl"
fetchto = "../../.hdlmake_deps"

files = [
    "tb_cpu.vhdl",
]

modules = {
    "local": [
        "../../src",
        "../../external_deps"
    ]
}
