# uncrust

A shrimpv2 assembler using only the Python standard library (Python 3.9+).
Version **0.1.1** supports the base ISA, readable memory/control-flow aliases,
32-bit constants, and label-address loads.

```sh
python3 -m pip install -e .
uncrust example.crust program.bin
python3 -m unittest discover -s test -v
```

The Python modules are in `src/`, tests in `test/`, and runnable assembly examples
in `example.crust` and `examples/`. Tests require no third-party test runner.
Without installing the package, run them from the project root with:

```sh
PYTHONPATH=src python3 -m unittest discover -s test -v
```

Both commands can also run directly:

```sh
python3 src/uncrust.py examples/pseudoinstructions.crust program.bin
python3 src/padx1000.py program.bin image.bin
```

The output is a flat sequence of little-endian 16-bit instructions. Load its first
byte at `0x00001000`, the standard's reset address. No header, padding, or entry
point is emitted. `padx1000 program.bin image.bin` prepends exactly 4096 zero
bytes, preserving every program byte.

## Source syntax and registers

Write one instruction per line. Mnemonics and register names are case-insensitive;
labels are case-sensitive. Separate operands with whitespace or commas. Blank
lines and comments beginning with `#` or `;` are accepted. Integers use Python-style
decimal, hexadecimal (`0x`), binary (`0b`), or octal (`0o`) notation, with an
optional sign.

Operands retain the base ISA's order, with the destination last. **Every memory
alias takes the address register first, including stores.**

```asm
    LI32 0x12345678, a0
    SW sp, a0                 # memory[sp] <- a0
    LW sp, a1                 # a1 <- memory[sp]
    MOV a1, a2
```

| Register aliases | Indices |
| --- | --- |
| `sp`, `ra` | 0, 1 |
| `a0` through `a4` | 2 through 6 |
| `s0` through `s5` | 7 through 12 |
| `t0`, `t1` | 13, 14 |
| `f` | 15; hardwired to `0xFFFFFFFF`, discard destination |

Every register also accepts `r0` through `r15`. For `ESCP`, the B/C operands can
be either registers or raw nibbles `0..15`.

## Base instructions

| Instructions | Operands | Immediate range |
| --- | --- | --- |
| `AND OR XOR ADD SUB BGE SRA` | `A, B, C` | - |
| `ADDI BEZI SRAI LI BNEZI` | `IMM, C` | -128..127 |
| `ADDSI` | `IMM, C` | 0..255 |
| `MEM JALR` | `FUNC, B, C` | FUNC: 0..15 |
| `ESCP` | `FUNC, B, C` | FUNC: 0..15; B/C: register or 0..15 |

Signed-byte immediates remain signed: use `LI -0x1,a0` for -1. `LI 0xFF,a0` is
out of range; `LI32 0xFF,a0` loads positive 255. `LI` always emits exactly one
instruction, while `LI32` may emit more.

`MEM` still accepts every raw FUNC value. No pseudoinstruction removes access to
the base ISA, and aliases do not change the processor's memory-access behavior.

## Pseudoinstructions

| Operation | Mnemonics | Instructions emitted |
| --- | --- | ---: |
| Byte/halfword loads, zero-extended | `LBU address,destination`, `LHU address,destination` | 1 |
| Byte/halfword loads, sign-extended | `LB address,destination`, `LH address,destination` | 1 |
| Word load | `LW address,destination` | 1 |
| Byte/halfword/word stores | `SB address,value`, `SH address,value`, `SW address,value` | 1 |
| Move, clear, complement | `MOV source,destination`, `CLR destination`, `NOT source,destination` | 1 |
| No-op | `NOP` | 1 |
| Register jump, call, return | `JMP register`, `CALL register`, `RET` | 1 |
| Unconditional relative branch | `BRA displacement_or_label` | 1 |
| Increment/decrement | `INC register`, `DEC register` | 1 |
| Full-width constant | `LI32 integer,register` | 1..4 |
| Absolute label address | `LA label[+/-offset],register` | 4 |

Alternate memory encodings have explicit names such as `LW.F3` and `SW.FB`.
These preserve the exact FUNC bits; `SW.FB` encodes FUNC `0xB`, not canonical
`SW`'s `0xA`. See the [complete pseudoinstruction reference](docs/pseudoinstructions.md)
for all 16 memory encodings, exact expansions, widths, and examples.

```asm
    LI 3, t0
loop:
    DEC t0
    BNEZI loop, t0
    LA done, t1
    JMP t1
done:
    BRA -1                    # parking loop; not a hardware halt
```

`CALL register` writes `ra`; `RET` jumps through `ra`. Neither operation saves
registers or manages a stack automatically.

## Labels, expansion sizes, and origin

A label can appear alone or before an instruction. Names use ASCII letters,
digits, and underscores, starting with a letter or underscore; multiple labels
can name the same position.

`BEZI`, `BNEZI`, and `BRA` accept forward/backward labels. Numeric displacements
are signed **instruction counts relative to the following instruction**, with
range -128..127. Labels count expanded machine instructions, not source lines.
`BGE` instead uses a signed **byte offset in register C**.

`LA` loads an absolute **byte address**. It accepts one optional byte offset,
written without internal whitespace, such as `LA handler+0x2,t1`. It always
emits four instructions. `LI32` chooses the shortest matching constant sequence,
so a label following it depends on the constant's expansion length.

The origin defaults to `0x1000` and can be set with:

```sh
uncrust --origin 0x2000 examples/pseudoinstructions.crust program.bin
```

`--origin` changes `LA` and listing addresses; it does not insert padding or
change relative branch displacements. The origin must be an even 32-bit byte
address, and the program and each resolved `LA` address must fit the address
space. `padx1000` always pads to `0x1000`, regardless of assembler origin; use a
matching loader/padding arrangement for other origins.

## Python interface

```python
from uncrust import assemble, encode_instruction

binary = assemble("LI32 0x12345678,a0\nSW sp,a0\n")
assert len(binary) == 10
word = encode_instruction("LBU", ["t1", "a0"])
assert word == 0xA0E2
```

- `assemble(source, origin=0x1000)` returns program bytes.
- `encode_instruction(mnemonic, operands)` returns one 16-bit integer. It accepts
  base instructions and one-instruction aliases. `LI32` and `LA` must use
  `assemble()`, even when a particular `LI32` could fit one instruction.
- `assemble_with_listing(source, origin=0x1000)` returns
  `(binary, listing, labels)`. Listing keys are absolute byte PCs. Each value is
  `(source_line_number, expanded_base_mnemonic, operands)`. Labels map names to
  absolute byte addresses. All words expanded from one source instruction keep
  that instruction's original line number.

```python
from uncrust import assemble_with_listing

source = "entry: LI32 0x12345678,a0\nBRA done\nLA entry,t0\ndone: RET"
binary, listing, labels = assemble_with_listing(source)
assert len(binary) == 20
assert labels == {"entry": 0x1000, "done": 0x1012}
assert listing[0x1008] == (2, "BNEZI", ["4", "f"])
```

Invalid source raises `AssemblyError`, a `ValueError` subclass. Assembly errors
include the original source line; CLI errors also include the filename. The CLI
assembles all source before opening its output, so an assembly error preserves
an existing output file. Assembly/I/O errors exit with status 1; argument-parsing
errors exit with status 2.

`main(["source.crust", "program.bin"])` returns 0 on success and raises
`SystemExit` on CLI errors. `main()` uses the process arguments.

## Development checks

The tests retain the original base-ISA coverage and add pseudoinstruction
encodings, constant-width/sign boundaries, label expressions and branch ranges,
listing metadata, origin handling, CLI behavior, and documentation examples.
The assembly examples in this README and the reference are assembled by tests;
the Python API examples are executed as well.
