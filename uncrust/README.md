# uncrust

A single-file shrimpv2 assembler using only the Python standard library (Python 3.9+).

```sh
python3 -m pip install -e .
uncrust example.crust program.bin
python3 -m unittest discover -s test -v
```

The Python modules are in `src/`, and tests are in `test/`. An editable install
makes changes in `src/` available to the installed commands and imports.

The output is a flat sequence of little-endian 16-bit instructions. Load its first
byte at `0x00001000`, the standard's reset program address. No header, padding,
or entry-point metadata is emitted.

To create an image loaded at address zero, with the program starting at `0x1000`:

```sh
padx1000 program.bin image.bin
```

This prepends exactly 4096 zero bytes and preserves all of the program bytes.

Both tools can also run directly without installation:

```sh
python3 src/uncrust.py example.crust program.bin
python3 src/padx1000.py program.bin image.bin
```

## Source syntax

Write one instruction per line. Mnemonics and register names are case-insensitive.
Separate operands with whitespace or commas. Blank lines and comments beginning
with `#` or `;` are accepted. Integers use Python-style decimal, hexadecimal
(`0x`), binary (`0b`), or octal (`0o`) notation, optionally with a sign.

Operands follow their order in the instruction bit layout, with the destination
register last:

| Instructions | Operands | Immediate range |
| --- | --- | --- |
| `AND OR XOR ADD SUB BGE SRA` | `A, B, C` | — |
| `ADDI BEZI SRAI LI BNEZI` | `IMM, C` | -128..127 |
| `ADDSI` | `IMM, C` | 0..255 |
| `MEM JALR` | `FUNC, B, C` | FUNC: 0..15 |
| `ESCP` | `FUNC, B, C` | FUNC: 0..15; B/C: registers or 0..15 |

For signed immediates, write the signed value (`-1`, not `0xff`). Numeric branch
immediates are instruction displacements relative to the following instruction,
so the byte displacement is twice the immediate. `BGE` takes three registers;
its runtime offset is a byte count stored in C, as specified by the standard.

Register aliases reflect the v2 conventions:

| Aliases | Indices |
| --- | --- |
| `sp`, `ra` | 0, 1 |
| `a0` through `a4` | 2 through 6 |
| `s0` through `s5` | 7 through 12 |
| `t0`, `t1` | 13, 14 |
| `f` | 15 (hardwired to `0xffffffff`) |

Every register can also be written as `r0` through `r15`. `MEM` requires a register
for each of B and C. For `ESCP`, numeric B/C values encode raw nibbles, allowing
subarchitectures to interpret either field as an immediate or register index.

Labels use `name:` and may appear alone or before an instruction. Names are
case-sensitive and consist of ASCII letters, digits, and underscores, with a
letter or underscore first. `BEZI` and `BNEZI` accept forward or backward labels
in place of their immediate. Their displacements must still fit -128..127.
Labels count instructions, so the reset address does not affect their offsets.

```asm
    li 3, t0
loop:
    addi -1, t0
    bnezi loop, t0
    bezi done, a0
    xor a0, a0, a0
done:
    jalr 0, ra, f
```

`MEM` uses the standard's raw FUNC field:

| Operation | FUNC values |
| --- | --- |
| Read unsigned byte / halfword / word | 0 / 1 / 2 (or 3 for word) |
| Read signed byte / halfword / word | 4 / 5 / 6 (or 7 for word) |
| Write byte / halfword / word | 8 / 9 / 10 (or 11 for word) |

FUNC values 12..15 also write memory; bit 2 is ignored on writes. All 16 FUNC
values are accepted. For example, `MEM 2, t0, a0` reads a word at the address in
t0 into a0, and `MEM 10, t0, a0` writes a word from a0 to that address.

The assembler implements the base instructions and branch labels, without macro
expansion, data directives, or v1 pseudoinstructions. `LI` always emits one
instruction and only accepts a signed byte. Larger constants can be built with
`LI` followed by `ADDSI` instructions.

## Python interface

```python
from uncrust import AssemblyError, assemble, encode_instruction

binary = assemble("LI -1, a0\nADD a0, a1, t0\n")  # bytes
word = encode_instruction("ADD", ["a0", "a1", "t0"])  # 0x323d
```

Invalid source raises `AssemblyError`, a `ValueError` subclass. `assemble` adds
the source line number. The CLI also includes the input filename, exits with
status 1 on assembly or I/O errors, and assembles the whole input before opening
the output file. Argument errors exit with status 2.

The file-based command interface can also be called directly from Python:

```python
from uncrust import main

main(["example.crust", "program.bin"])
```

`main` returns 0 on success and raises `SystemExit` with the exit status on errors.
Calling `main()` without an argument list reads the command-line arguments.
