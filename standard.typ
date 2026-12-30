#import "@preview/bytefield:0.0.9": *

#show table.cell: set text(size: 10pt)
#set footnote(numbering: "*")

= Memory
Memory addresses are byte-granular and words are stored in little endian encoding. A 32-bit address space is supported.

Other memory details, including I/O mapping, are left to the memory controller.

== Stack Memory Mapping
By convention, the stack grows downwards from the top of the available memory.
To write new values to the stack, the stack pointer should first be decremented as needed, then memory can be pushed

By convention, the stack pointer should be word-aligned in code.
Hardware must support arbitrary 32-bit values in SP; memory accesses through SP remain subject to the MEM alignment requirements.

// === Interrupt mapping
// TODO
// TODO

== Program Memory
Program memory starts at 0x00001000; the platform must provide executable memory starting here.

#pagebreak()
= Registers

All mutable registers except 0x1 are reset to 0 when device is powered on or reset

== Program Registers
There are sixteen 32-bit CPU registers

=== Program register conventions

#table(
  columns: 3,
  table.header([Name], [Index], [Description]),
  link(<regs-stack>)[RegSP], [0x0], [stack pointer],
  link(<regs-return>)[RegRA], [0x1], [return address],

  link(<regs-args-returns>)[RegA0], [0x2], [argument/return 0],
  link(<regs-args-returns>)[RegA1], [0x3], [argument/return 1],
  link(<regs-args-returns>)[RegA2], [0x4], [argument/return 2],
  link(<regs-args-returns>)[RegA3], [0x5], [argument 3 (no return)],
  link(<regs-args-returns>)[RegA4], [0x6], [argument 4 (no return)],

  link(<regs-saved>)[RegS0], [0x7], [saved 0],
  link(<regs-saved>)[RegS1], [0x8], [saved 1],
  link(<regs-saved>)[RegS2], [0x9], [saved 2],
  link(<regs-saved>)[RegS3], [0xA], [saved 3],
  link(<regs-saved>)[RegS4], [0xB], [saved 4],
  link(<regs-saved>)[RegS5], [0xC], [saved 5],

  link(<regs-temp>)[RegT0], [0xD], [temporary 0],
  link(<regs-temp>)[RegT1], [0xE], [temporary 1],

  link(<regs-f>)[RegF], [0xF], [Hardware-tied to -1 / 0xFFFFFFFF; discard destination],
)

==== Stack register <regs-stack>
The stack register is conventionally used to point to the bottom address currently in use in the program's stack memory.
When more stack memory is needed, the stack register should first be moved down as required, and then the newly available memory can be written to.

==== Return register <regs-return>
TODO

Additionally, upon power-on or reset, the 0x1 register (RA) is set to a unique 32-bit identifier for the processor's specific subarchitecture.
ID 0 indicates that the processor supports only the base standard / architecture; other subarchitectures should use their own random 32-bit IDs. 

==== Arg/Return registers <regs-args-returns>
Conventionally used for passing data between functions.
A0, A1, and A2 are passed to the callee and then may be modified before returning.
A3 and A4 are also passed to the callee, but should return as the same value with which they were called.

==== Saved registers <regs-saved>
Values here belong to one context; when switching between functions, save previous values to stack and restore before returning

==== Temp registers <regs-temp>
Values here may conventionally be overwritten when switching between functions

==== F register <regs-f>
The 0xF register is hardware tied to -1 (0xFFFFFFFF; all ones). Memory reads to this register are still physically performed, but the values are discarded.

== Program Counter
A 32-bit program counter with LSB tied to 0 covers the full memory space,
i.e. a 2-byte aligned memory address

When powered on or reset, the program counter is set to 0x00001000. It increments by +2 each time an instruction runs#footnote([Branch/Jump instructions define their own behavior])

If the program counter is ever set to an odd number, the trailing bit is set to zero so as to make it even.

#pagebreak()

= Instructions

16-bit instructions;
4-bit opcodes, 4-bit reg addrs

== Instruction Types

=== Standard Instruction Type
#figure(
  bytefield(
    bpr: 16,
    msb: left,
    rows: 1.2em,
    bitheader("all"),
    bits(4)[\[15:12\] OPCODE],
    bits(4)[\[11:8\] regAddrA],
    bits(4)[\[7:4\] regAddrB],
    bits(4)[\[3:0\] regAddrC],
  ),
  caption: [Standard Instruction Type Bit Layout #footnote([Most significant bit is at the highest bit number, i.e. at the left])<bit-order>],
)

=== Immediate Instruction Type
#figure(
  bytefield(
    bpr: 16,
    msb: left,
    rows: 1.2em,
    bitheader("all"),
    bits(4)[\[15:12\] OPCODE],
    bits(8)[\[11:4\] ImmVal],
    bits(4)[\[3:0\] regAddrC],
  ),
  caption: [Immediate Instruction Type Bit Layout @bit-order],
)

=== Misc Instruction Type
#figure(
  bytefield(
    bpr: 16,
    msb: left,
    rows: 1.2em,
    bitheader("all"),
    bits(4)[\[15:12\] OPCODE],
    bits(4)[\[11:8\] FUNC],
    bits(
      4,
    )[\[7:4\] regAddrB / immB #footnote([Depending on the instruction or FUNC value, the operands can act either as immediate values or as register addresses]) <misc-operand>],
    bits(4)[\[3:0\] regAddrC / immC @misc-operand],
  ),
  caption: [Misc Instruction Type Bit Layout @bit-order],
)

#pagebreak()

== Instruction Table

#table(
  columns: 4,
  table.header([Name], [Opcode], [Description], [Type]),
  link(<instr-AND>)[AND], [0b0000 (0x0)], [A & B -> C], [STD],
  link(<instr-OR>)[OR], [0b0001 (0x1)], [A | B -> C], [STD],
  link(<instr-XOR>)[XOR], [0b0010 (0x2)], [A ^ B -> C], [STD],
  link(<instr-ADD>)[ADD], [0b0011 (0x3)], [A + B -> C], [STD],
  link(<instr-ADDI>)[ADDI], [0b0100 (0x4)], [C + IMM (signed) -> C], [IMM],
  link(<instr-SUB>)[SUB], [0b0101 (0x5)], [A - B -> C], [STD],
  link(<instr-BGE>)[BGE],
  [0b0110 (0x6)],
  [Iff A>=B (signed), add C (signed) + 2 to pc, then store previous pc+2 to C],
  [STD],

  link(<instr-BEZI>)[BEZI], [0b0111 (0x7)], [Iff C=0, add 2*IMM (signed) + 2 to pc #footnote([\"pc\" refers to the address of the current instruction; \"pc+2\" refers to the address of the instruction following the current instruction in memory])<pc>, then store previous pc+2@pc to C], [IMM],
  link(<instr-SRA>)[SRA], [0b1000 (0x8)], [Arithmetic rightshift (left if B\<0) A by B (signed) to C.], [STD],
  link(<instr-SRAI>)[SRAI], [0b1001 (0x9)], [Arithmetic rightshift (left if \<0) C by IMM (signed).], [IMM],

  link(<instr-MEM>)[MEM],
  [0b1010 (0xA)],
  [Read or write memory; FUNC: Operation; B: Mem. address); C: src/dest reg.],
  [MISC],

  link(<instr-ADDSI>)[ADDSI], [0b1011 (0xB)], [C = (C << 8) + IMM], [IMM],
  link(<instr-JALR>)[JALR], [0b1100 (0xC)], [Jump to 2*FUNC (unsigned) + B (unsigned) and link return address to C], [MISC],
  link(<instr-LI>)[LI], [0b1101 (0xD)], [C = (sign-extended IMM)], [IMM],
  link(<instr-BNEZI>)[BNEZI], [0b1110 (0xE)], [Iff C != 0 add 2*IMM (signed) + 2 to pc@pc], [IMM],
  link(<instr-ESCP>)[ESCP], [0b1111 (0xF)], [Extended/subarchitecture instructions with two operands], [MISC],
)

== Instruction Details

\"Value of register A\" here refers to the 32-bit value stored in the register at address A, where A is provided by the instruction bits;
likewise for B and C.

\"Immediate value\" here refers to the 8-bit immediate value stored in immediate-type instructions

\"FUNC\" here refers to the 4-bit immediate FUNC value stored in misc-type instructions

\"Address/Value of pc/Program Counter\" generally refers to the address in memory of the current instruction. \
\"Address/Value of pc/Program Counter + 2\" generally refers to the address of the instruction following the current instruction in memory.

=== AND <instr-AND>
Bitwise AND the values of registers A and B, then store the result in the register at address C

=== OR <instr-OR>
Bitwise OR the values of registers A and B, then store the result in register C

=== XOR <instr-XOR>
Bitwise XOR the values of registers A and B, then store the result in register C

=== ADD <instr-ADD>
Sum the values of registers A and B using 2's complement, then store the result in register C.
Carries/overflows are discarded.

=== ADDI <instr-ADDI>
Sum the value of register C with the signed immediate value from the instruction #footnote([Sign-extended, so the MSB of the immediate value is copied to the remaining 24 bits of a 32 bit number before being added]), then store the result in register C

=== SUB <instr-SUB>
Subtract the value of register B from the value of register A, then store the result in register C

=== BGE <instr-BGE>
If the signed value of register A is greater than or equal to the signed value of register B, then add the signed value of register C plus two to the program counter.
Then set the value of register C to the address of the instruction following this BGE instruction (previous program counter value +2)

If the branch is not taken, register C is not set

=== BEZI <instr-BEZI>
If the value of register C is zero, add twice the signed immediate value plus two to the program counter.
Then set the value of register C to the address of the instruction following this BEZI instruction (previous program counter value +2)

If the branch is not taken, register C is not set

=== SRA <instr-SRA>
Take the value of register B as a signed number B, and bit-shift the value of register A by B such that positive values of B will right-shift A, and negative values will left-shift A.
Store the result in register C.

If B is greater than or equal to +32, then register C will be filled with the sign bit of register A.
If B is less than or equal to -32, then register C will be set to zero.

=== SRAI <instr-SRAI>
Take the immediate value as a signed number IMM, and bit-shift the value of register C by IMM such that positive values of IMM will right-shift C, and negative values will left-shift C.
Store the result in register C.

If IMM is greater than or equal to +32, then register C will be filled with its sign bit.
If IMM is less than or equal to -32, then register C will be set to zero.

=== MEM <instr-MEM>
Read or write memory;

If FUNC\[3\] is 0, read memory to register C. If FUNC\[3\] is 1, write memory from the value of register C.

If FUNC\[2\] is 0, values read from memory that are less than 4 bytes will not be sign-extended.
If FUNC\[2\] is 1, values read from memory that are less than 4 bytes will be sign-extended.

FUNC\[2\] does not affect memory writes. If less than 4 bytes are written to memory, the least-significant bytes in the register are written to the lowest memory address.

The memory address used for reading and writing is the value of register B.
The address must be naturally aligned to the transfer size specified by FUNC\[1:0\]:
byte accesses may use any address, halfword accesses require an address divisible by 2, and word accesses require an address divisible by 4.
These requirements apply to both reads and writes, including reads whose destination is regF.

Software must not issue misaligned memory accesses. The behavior of a
misaligned MEM instruction is undefined by the base architecture.

#table(
  columns: 2,
  table.header([FUNC\[1:0\]], [Number of memory bytes operated on by MEM]),
  [0b00], [1],
  [0b01], [2],
  [0b10], [4],
  [0b11], [4 (same as 0b10)],
)

If memory is read to regF, memory is read and the value is discarded.

=== ADDSI <instr-ADDSI>
Leftshift the value of register C by 8 bits, then add the unsigned 8-bit immediate value to this. Store the result in register C.

=== JALR <instr-JALR>
Set the program counter to the value of register B plus twice the unsigned 4-bit immediate FUNC value.
Then set the value of register C to the address of the instruction following this JALR instruction (previous program counter value +2)

=== LI <instr-LI>
Set the value of register C to the sign-extended 8-bit IMM value

=== BNEZI <instr-BNEZI>
If the value of register C is not zero, add twice the signed 8-bit IMM value plus two to the program counter.
i.e., jump forwards or backwards by IMM instructions, starting at the instruction following this BNEZI

The value of register C is not overwritten; this is to allow simple loops to be easily created

=== ESCP <instr-ESCP>

// #table(
//   columns: 3,
//   table.header([Name], [Sub-Opcode], [Description]),
//   [...], [0b0000-0b1111 (0x0-0xF)], [Depends on subarchitecture],
// )

The existence/implementation of sub-ops is up to processor subarchitecture. This subarchitecture can be identified by the CPU identifier from RA after startup.

An unsupported ESCP instruction acts as a no-op.

// Draft for SCTX which is useful for switching contexts e.g. during an interrupt. May be implemented in some subarchitecture or future standard.
// 
// ==== SCTX <escp-sctx>
// Store value of pc+2 (next instruction) and mutable registers#footnote([0x0 through 0xE])<mut-registers> to memory address in regB, then restore values of pc and mutable registers@mut-registers from memory address in regC. If the address of regB is that of regF, nothing is written. If the address of regC is that of regF, no switching occurs

// #figure(
//   table(
//     columns: 17,
//     table.header([], ..range(0, 16).map(i => [#upper(str(i, base: 16))])),
//     [offset 0x0000], ..range(0, 4).map(i => table.cell(colspan: 4)[Reg 0x#upper(str(i, base: 16))]),
//     [offset 0x0010], ..range(4, 8).map(i => table.cell(colspan: 4)[Reg 0x#upper(str(i, base: 16))]),
//     [offset 0x0020], ..range(8, 12).map(i => table.cell(colspan: 4)[Reg 0x#upper(str(i, base: 16))]),
//     [offset 0x0030], ..range(12, 15).map(i => table.cell(colspan: 4)[Reg 0x#upper(str(i, base: 16))]), table.cell(colspan: 4)[PC],
//   ),
//   caption: [Memory layout of a SCTX source/destination in 4-byte little-endian words],
// )

// SCTX source/destination addresses may be word-unaligned

// Support for this instruction is indicated by a 1 bit in the CPU's information memory space at the most significant bit of 0x000003FF. A 0 bit indicates no support.
