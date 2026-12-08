= Memory
Little-endian \
Memory addresses are byte-granular

== CPU Memory Mapping

The top 1KB of memory space \[FFFFFC00, FFFFFFFF\] is reserved for CPU information
// TODO: More detailed layout information

== IO Mapping

// TODO

== Interrupt mapping

// TODO

#pagebreak()
= Registers

All mutable registers are reset to 0 when device is powered/reset

== Program Registers
There are 16x 32-bit CPU registers

=== Program register conventions

#table(
  columns: 3,
  table.header([Name], [Index], [Description]),
  [RegSP], [0], [stack pointer],
  [RegRA], [1], [return address],

  [RegA0], [2], [argument/return 0],
  [RegA1], [3], [argument/return 1],
  [RegA2], [4], [argument/return 2],
  [RegA3], [5], [argument 3 (no return)],
  [RegA4], [6], [argument 4],

  [RegS0], [7], [saved 0],
  [RegS1], [8], [saved 1],
  [RegS2], [9], [saved 2],
  [RegS3], [A], [saved 3],
  [RegS4], [B], [saved 4],
  [RegS5], [C], [saved 5],

  [RegT0], [D], [temporary 0],
  [RegT1], [E], [temporary 1],

  [RegF], [F], [Hardware-tied to -1 / FFFFFFFF; discard destination],
)

==== Stack/Return registers
TODO

==== Arg/Return registers
Conventionally used for passing data between functions.
A0-A2 are callee-writable, A3-A4 should remain unchanged to the caller

==== Saved registers
Values here belong to one context; when switching between functions, save previous values to stack and restore before returning

==== Temp registers
Values here may conventionally be overwritten when switching between functions

== Program Counter
A 32-bit program counter with LSB tied to 0 covers the full memory space
i.e a 2-byte aligned memory address

Upon reset / power-on, the program counter is set to 0

#pagebreak()

= Instructions

16-bit instructions;
4-bit opcodes, 4-bit reg addrs

== Instruction Types
standard type: opcode, regA, regB, regC \
immediate type: opcode, immediate byte val (IMM), regC \
misc: sub-opcode (SUB), immB/regB, immC/regC

== Instruction Table
#table(
  columns: 3,
  table.header([Name], [Opcode], [Description]),
  [AND], [0000 (0)], [A & B -> C],
  [OR], [0001 (1)], [A | B -> C],
  [XOR], [0010 (2)], [A ^ B -> C],
  [ADD], [0011 (3)], [A + B -> C],
  [ADDI], [0100 (4)], [C + IMM (signed) -> C],
  [SUB], [0101 (5)], [A - B -> C],
  [BGE], [0110 (6)], [Iff A>=B (signed), add C (signed) + 2 to pc, then store previous pc+2 to C],
  [BEZI], [0111 (7)], [Iff C=0, add 2*IMM (signed) + 2 to pc, then store previous pc+2 to C],
  [SRA],
  [1000 (8)],
  [Arithmetic rightshift (left if B\<0) A by B (signed) to C.
    #footnote(
      [Leftshift of >=32 results in 0; Rightshift of >=32 results in 0 if sign bit is 0, otherwise -1 (FFFFFFFF)],
    ) <instr-shift>
  ],

  [SRAI], [1001 (9)], [Arithmetic rightshift (left if \<0) C by IMM (signed). @instr-shift],
  [MEM],
  [1010 (A)],
  [Read or write memory; SUB: Operation
    #footnote([SUB[1:0] + 1 : Number of bytes (gets rounded up to nearest power of 2)])
    #h(0.25em)
    #footnote(
      [SUB[3] = 0: Read, SUB[3] = 1: Write],
    )
    #h(0.25em)
    #footnote([SUB[2] = 0: Don't sign-extend, SUB[2] = 1: Sign-extend]),
    B: Mem. address
    #footnote([Unaligned access is permitted]),
    C: src/dest reg.
  ],

  [ADDSI], [1011 (B)], [C = (C << 8) + IMM],
  [JALR],
  [1100 (C)],
  [Jump to SUB+B (unsigned) #footnote([The sum's LSB is discarded]) and set C to pc+2],

  [LI], [1101 (D)], [C = (sign-extend IMM)],
  [BNEZI],
  [1110 (E)],
  [Iff C != 0 add 2*IMM (signed) + 2 to pc
    #footnote([To allow for simpler loops, C is intentionally not linked (not set to previous pc+2)])
  ],

  [ESCP], [1111 (F)], [Extended/subarchitecture instructions with two operands],
)

== ESCP

#table(
  columns: 3,
  table.header([Name], [Sub-Opcode], [Description]),
  [SCTX],
  [0000 (0)],
  [Switch Context: store value of pc and mutable registers to memory address in regB, and restore values of pc and mutable registers from memory address in regC. If regB is regF, nothing is written. If regC is regF, no switching occurs],
  [...], [0001 - 1111 (1-F)], [Depends on subarchitecture],
)

The existence/implementation of sub-ops is up to processor subarchitecture. This subarchitecture can be identified in the CPU's reserved information memory space.

// TODO: Definition in information memory space for support of SCTX
