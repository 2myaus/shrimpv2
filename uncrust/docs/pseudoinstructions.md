# Pseudoinstruction reference

Pseudoinstructions are assembler conveniences, not new CPU opcodes. Mnemonics
and register names are case-insensitive. Destination registers remain last;
loads and stores both use **address register, value register**. There are no
implicit scratch registers. Numeric immediates accept decimal, hex, binary, and
octal spelling with an optional sign.

## Memory aliases: exact FUNC encodings

Each form below takes `address,value` and expands to one `MEM FUNC,address,value`.
For loads, value is the destination; for stores, it is the source.

| Mnemonic | FUNC | Operation |
| --- | --- | --- |
| `LBU` | `0x0` | Load unsigned byte |
| `LHU` | `0x1` | Load unsigned halfword |
| `LW` | `0x2` | Load word |
| `LW.F3` | `0x3` | Load word, alternate width encoding |
| `LB` | `0x4` | Load signed byte |
| `LH` | `0x5` | Load signed halfword |
| `LW.F6` | `0x6` | Load word with sign flag set; full word is unchanged |
| `LW.F7` | `0x7` | Load word with sign flag and alternate width encoding |
| `SB` | `0x8` | Store byte |
| `SH` | `0x9` | Store halfword |
| `SW` | `0xA` | Store word |
| `SW.FB` | `0xB` | Store word, alternate width encoding |
| `SB.FC` | `0xC` | Store byte with the ignored write sign flag set |
| `SH.FD` | `0xD` | Store halfword with the ignored write sign flag set |
| `SW.FE` | `0xE` | Store word with the ignored write sign flag set |
| `SW.FF` | `0xF` | Store word with both alternate/ignored bits set |

`.F` is followed by one hexadecimal FUNC digit. Only the names in the table are
aliases; it is not a general arbitrary-suffix syntax. For example, `SW.FB`
means FUNC `0xB`, whereas `SW.F3` is invalid. Raw `MEM` remains available.

The alternate encodings matter for instruction conformance tests. Replacing
`MEM 0xF,...` with ordinary `SW` would change the instruction bits even though
the memory operation has the same width and data semantics.

```asm
    LBU t1, a0               # MEM 0x0,t1,a0
    LH t1, a1                # MEM 0x5,t1,a1
    LW.F7 t1, a2             # preserve FUNC 0x7
    SW t1, a2                # MEM 0xA,t1,a2
    SW.FF t1, a2             # preserve FUNC 0xF
```

Every memory form requires two register operands; there is no implicit address
calculation or `offset(register)` syntax. The source/destination may equal the
address register: `LW a0,a0` preserves that exact B=C encoding. Reads to `f`
still issue the CPU's memory operation, with the destination discarded.

## Single-instruction aliases

| Form | Exact expansion |
| --- | --- |
| `MOV source,destination` | `OR source,source,destination` |
| `CLR destination` | `XOR destination,destination,destination` |
| `NOT source,destination` | `XOR source,f,destination` |
| `NOP` | `OR f,f,f` |
| `JMP register` | `JALR 0,register,f` |
| `CALL register` | `JALR 0,register,ra` |
| `RET` | `JALR 0,ra,f` |
| `BRA displacement_or_label` | `BNEZI displacement_or_label,f` |
| `INC register` | `ADDI 1,register` |
| `DEC register` | `ADDI -1,register` |

All emit exactly one 16-bit instruction. `MOV` and `NOT` permit source =
destination. Writes to `f` are discarded, so `CLR f` does not change its
hardwired `0xFFFFFFFF` value. `CALL` changes `ra`; callers/callees remain
responsible for any required saving/restoring. `RET` has no operands.

`JMP` and `CALL` take registers, not labels. Use `LA` first when the address is
known symbolically. `BRA` takes a signed -128..127 instruction displacement or a
branch label, and performs no link-register write. `BRA -1` loops on itself;
it does not stop the hardware clock or publish any completion status.

```asm
    LA leaf, t1
    CALL t1
    BRA done
leaf:
    MOV a0, a1
    NOT a1, a2
    INC t0
    DEC t0
    CLR s0
    RET
done:
    BRA -1
```

## LI32: a full-width constant

`LI32 integer,register` accepts **-2147483648..4294967295**. Negative values and
unsigned spellings of the same 32-bit pattern produce identical instructions.
It emits the shortest matching sequence consisting of `LI` and zero to three
`ADDSI` instructions, without another register.

The first byte uses signed `LI`, so the length depends on sign extension as well
as magnitude. For example, positive `0x80` needs two instructions; the full
32-bit all-ones pattern needs only `LI -1`.

| Value | Expansion | Words |
| --- | --- | ---: |
| `0x7F` | `LI 127,destination` | 1 |
| `0x80` | `LI 0,destination`; `ADDSI 0x80,destination` | 2 |
| `0xFFFFFFFF` or `-1` | `LI -1,destination` | 1 |
| `0xFFFF8000` or `-32768` | `LI -128,destination`; `ADDSI 0,destination` | 2 |
| `0x007FFFFF` | `LI 127,destination`; `ADDSI 0xFF,destination`; `ADDSI 0xFF,destination` | 3 |
| `0x00800000` | `LI 0,destination`; `ADDSI 0x80,destination`; `ADDSI 0,destination`; `ADDSI 0,destination` | 4 |
| `0x12345678` | `LI 0x12,destination`; `ADDSI 0x34,destination`; `ADDSI 0x56,destination`; `ADDSI 0x78,destination` | 4 |

```asm
    LI32 0xFFFFFFFF, a0
    LI32 -0x80000000, a1
    LI32 0x12345678, a2
```

`LI32` requires a numeric literal, not a label or expression. Use `LA` for
labels. Existing `LI` still accepts only -128..127 and emits one instruction:
`LI 0xFF,a0` is invalid, while `LI32 0xFF,a0` loads positive 255.

## LA: an absolute byte address

`LA label,register` loads `origin + 2 * expanded_label_word_index` using exactly
four instructions (`LI` followed by three `ADDSI`). It uses four even if the
address would fit a shorter `LI32`. Fixed width permits forward references
without an address-size relaxation pass.

An optional `+integer` or `-integer` adds a **byte offset**. Write the whole label
expression as one token, without spaces. The offset accepts the same numeric
bases as other integers. The resolved address must fit `0..0xFFFFFFFF`; odd
addresses are allowed so callers can exercise the CPU's address-alignment rules.
Labels themselves still identify aligned instruction positions.

```asm
entry:
    LA target, t1
    LA target+0x2, a0
    LA target-0x2, a1
    BRA target
target:
    NOP
```

Only one optional offset is supported. Expressions such as `target+1+2`,
`target+-1`, arbitrary arithmetic, or literal-only `LA 0x1000,a0` are invalid.
Use `LI32` for a numeric address.

## Branch labels and expansion lengths

`BEZI`, `BNEZI`, and `BRA` calculate displacement from the **following machine
instruction**. Branch labels account for every word expanded by `LI32` and `LA`;
a source line is not necessarily one instruction. Numeric displacements retain
their -128..127 instruction-count range. `LA` offsets are bytes, not instruction
counts. `BGE` remains a base instruction with a byte offset in register C.

```asm
entry: LI32 0x12345678, a0
       BRA done
       LA entry, t0
done:  RET
```

At origin `0x1000`, `LI32` occupies `0x1000..0x1006`, `BRA` is at `0x1008`,
`LA` occupies `0x100A..0x1010`, and `done` is at `0x1012`. The branch immediate
is therefore **4**, skipping the four LA instructions. The program is 20 bytes.
A different origin changes absolute LA addresses but preserves this branch.

## Listing and single-instruction API

`assemble()` handles every form. `encode_instruction()` handles only base
instructions and one-word aliases; it rejects `LI32` and `LA` even if a specific
constant could fit one word. This keeps its return value a single 16-bit integer.

`assemble_with_listing()` additionally returns a PC-to-source map and absolute
label addresses. Base mnemonics in the listing are uppercase; operands are
strings and may retain literal/register spelling from the source. All expanded
words of a macro retain that macro's source line number. Assembly diagnostics
also identify the original line, rather than an internal expansion position.

See the [README](../README.md#python-interface) for executable API examples and
origin/loader behavior.
