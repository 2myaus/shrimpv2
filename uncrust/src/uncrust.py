"""Assemble shrimpv2 crust into little-endian 16-bit instructions.

Operands retain the base ISA's order: source(s) first, destination last.
Memory aliases use ADDRESS_REGISTER, VALUE_REGISTER (including stores).
LI32 loads a full 32-bit constant in 1..4 instructions. LA loads a label's
absolute byte address in exactly four instructions. All other aliases emit
one instruction. LI itself still requires a signed byte.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path

INSTRUCTIONS = {
    "and": (0x0, "rrr"),
    "or": (0x1, "rrr"),
    "xor": (0x2, "rrr"),
    "add": (0x3, "rrr"),
    "addi": (0x4, "ir"),
    "sub": (0x5, "rrr"),
    "bge": (0x6, "rrr"),
    "bezi": (0x7, "ir"),
    "sra": (0x8, "rrr"),
    "srai": (0x9, "ir"),
    "mem": (0xA, "nrr"),
    "addsi": (0xB, "ur"),
    "jalr": (0xC, "nrr"),
    "li": (0xD, "ir"),
    "bnezi": (0xE, "ir"),
    "escp": (0xF, "nxx"),
}

REGISTER_NAMES = [
    "sp", "ra", "a0", "a1", "a2", "a3", "a4", "s0",
    "s1", "s2", "s3", "s4", "s5", "t0", "t1", "f",
]
REGISTERS = {name: index for index, name in enumerate(REGISTER_NAMES)} | {
    f"r{index}": index for index in range(16)
}

# r: register, i: signed byte, u: unsigned byte, n: nibble, x: register or nibble.
FIELDS = {
    "r": (4, 0, 15),
    "i": (8, -128, 127),
    "u": (8, 0, 255),
    "n": (4, 0, 15),
    "x": (4, 0, 15),
}
LABEL = re.compile(r"([A-Za-z_][A-Za-z_0-9]*):")
IDENTIFIER = re.compile(r"[A-Za-z_][A-Za-z_0-9]*")
LABEL_EXPRESSION = re.compile(r"([A-Za-z_][A-Za-z_0-9]*)(?:([+-])([^+\-\s]+))?")
DEFAULT_ORIGIN = 0x1000
WORD_MASK = 0xFFFFFFFF

# .F<hex> selects a noncanonical FUNC without silently changing its encoding.
MEM_ALIASES = {
    "lbu": 0x0,
    "lhu": 0x1,
    "lw": 0x2,
    "lw.f3": 0x3,
    "lb": 0x4,
    "lh": 0x5,
    "lw.f6": 0x6,
    "lw.f7": 0x7,
    "sb": 0x8,
    "sh": 0x9,
    "sw": 0xA,
    "sw.fb": 0xB,
    "sb.fc": 0xC,
    "sh.fd": 0xD,
    "sw.fe": 0xE,
    "sw.ff": 0xF,
}

# Integers select operands; strings are literal operands of the base instruction.
SINGLE_ALIASES = {
    "mov": (2, "or", (0, 0, 1)),
    "clr": (1, "xor", (0, 0, 0)),
    "not": (2, "xor", (0, "f", 1)),
    "nop": (0, "or", ("f", "f", "f")),
    "jmp": (1, "jalr", ("0", 0, "f")),
    "call": (1, "jalr", ("0", 0, "ra")),
    "ret": (0, "jalr", ("0", "ra", "f")),
    "bra": (1, "bnezi", (0, "f")),
    "inc": (1, "addi", ("1", 0)),
    "dec": (1, "addi", ("-1", 0)),
}


class AssemblyError(ValueError):
    pass


def _integer(token: str) -> int:
    try:
        return int(token, 0)
    except ValueError:
        raise AssemblyError(f"invalid integer '{token}'") from None


def _arity(mnemonic: str, operands: list[str], expected: int) -> None:
    if len(operands) != expected:
        raise AssemblyError(
            f"{mnemonic.upper()} expects {expected} operands, got {len(operands)}"
        )


def parse_operand(token: str, field: str) -> int:
    if field in "rx" and token.lower() in REGISTERS:
        return REGISTERS[token.lower()]
    if field == "r":
        raise AssemblyError(f"unknown register '{token}'")
    value = _integer(token)
    width, minimum, maximum = FIELDS[field]
    if not minimum <= value <= maximum:
        raise AssemblyError(f"operand '{token}' must be in {minimum}..{maximum}")
    return value & ((1 << width) - 1)


def _canonical(mnemonic: str, operands: list[str]) -> tuple[str, list[str]]:
    name = mnemonic.lower()
    if name in MEM_ALIASES:
        _arity(name, operands, 2)
        return "mem", [str(MEM_ALIASES[name]), *operands]
    if name in SINGLE_ALIASES:
        count, base, pattern = SINGLE_ALIASES[name]
        _arity(name, operands, count)
        return base, [operands[item] if isinstance(item, int) else item for item in pattern]
    if name in {"li32", "la"}:
        raise AssemblyError(f"{name.upper()} may expand to multiple instructions; use assemble()")
    if name not in INSTRUCTIONS:
        raise AssemblyError(f"unknown instruction '{name}'")
    _arity(name, operands, len(INSTRUCTIONS[name][1]))
    return name, list(operands)


def encode_instruction(mnemonic: str, operands: list[str]) -> int:
    """Encode one base instruction or single-instruction alias as a 16-bit word."""
    mnemonic, operands = _canonical(mnemonic, operands)
    word, fields = INSTRUCTIONS[mnemonic]
    for token, field in zip(operands, fields):
        word = (word << FIELDS[field][0]) | parse_operand(token, field)
    return word


def _constant_words(value: int, register: str, fixed: bool = False) -> list[tuple[str, list[str]]]:
    value &= WORD_MASK
    octets = value.to_bytes(4, "big")
    for count in ([4] if fixed else range(1, 5)):
        tail = octets[-count:]
        high = tail[0] if tail[0] < 128 else tail[0] - 256
        reconstructed = high
        for byte in tail[1:]:
            reconstructed = (reconstructed << 8) + byte
        if reconstructed & WORD_MASK == value:
            return [("li", [str(high), register])] + [
                ("addsi", [str(byte), register]) for byte in tail[1:]
            ]
    raise AssertionError("a 32-bit value must fit four constant-building instructions")


def _li32(operands: list[str]) -> list[tuple[str, list[str]]]:
    _arity("li32", operands, 2)
    value = _integer(operands[0])
    if not -(1 << 31) <= value <= WORD_MASK:
        raise AssemblyError(f"LI32 value '{operands[0]}' must be in -2147483648..4294967295")
    parse_operand(operands[1], "r")
    return _constant_words(value, operands[1])


def _label_expression(token: str) -> tuple[str, int]:
    match = LABEL_EXPRESSION.fullmatch(token)
    if match is None:
        raise AssemblyError(f"invalid label expression '{token}'")
    name, sign, offset = match.groups()
    displacement = _integer(offset) if offset is not None else 0
    return name, -displacement if sign == "-" else displacement


def _word_count(mnemonic: str, operands: list[str]) -> int:
    name = mnemonic.lower()
    if name == "li32":
        return len(_li32(operands))
    if name == "la":
        _arity(name, operands, 2)
        _label_expression(operands[0])
        parse_operand(operands[1], "r")
        return 4
    _canonical(name, operands)
    return 1


def assemble_with_listing(
    source: str, origin: int = DEFAULT_ORIGIN
) -> tuple[bytes, dict[int, tuple[int, str, list[str]]], dict[str, int]]:
    """Return bytes, a PC-to-(source line, base mnemonic, operands) map, and label addresses."""
    if not isinstance(origin, int) or not 0 <= origin <= WORD_MASK or origin & 1:
        raise AssemblyError("origin must be an even 32-bit byte address")
    labels: dict[str, int] = {}
    instructions: list[tuple[int, str, list[str], int]] = []
    position = 0
    for line_number, line in enumerate(source.splitlines(), 1):
        line = re.split(r"[#;]", line, maxsplit=1)[0].strip()
        while match := LABEL.match(line):
            name = match[1]
            if name in labels:
                raise AssemblyError(f"line {line_number}: duplicate label '{name}'")
            labels[name] = position
            line = line[match.end():].lstrip()
        if line:
            mnemonic, *operands = re.split(r"[\s,]+", line)
            try:
                count = _word_count(mnemonic, operands)
                if origin + 2 * (position + count) > 1 << 32:
                    raise AssemblyError("program exceeds the 32-bit address space")
            except AssemblyError as error:
                raise AssemblyError(f"line {line_number}: {error}") from None
            instructions.append((line_number, mnemonic.lower(), operands, position))
            position += count

    output = bytearray()
    listing: dict[int, tuple[int, str, list[str]]] = {}
    for line_number, mnemonic, operands, position in instructions:
        try:
            if mnemonic == "li32":
                expanded = _li32(operands)
            elif mnemonic == "la":
                name, offset = _label_expression(operands[0])
                if name not in labels:
                    raise AssemblyError(f"undefined label '{name}'")
                address = origin + 2 * labels[name] + offset
                if not 0 <= address <= WORD_MASK:
                    raise AssemblyError(f"LA address for '{operands[0]}' is outside the 32-bit address space")
                expanded = _constant_words(address, operands[1], fixed=True)
            else:
                expanded = [_canonical(mnemonic, operands)]
            for offset, (base, fields) in enumerate(expanded):
                fields = list(fields)
                if base in {"bezi", "bnezi"} and IDENTIFIER.fullmatch(fields[0]):
                    target = fields[0]
                    if target not in labels:
                        raise AssemblyError(f"undefined label '{target}'")
                    fields[0] = str(labels[target] - position - offset - 1)
                pc = origin + len(output)
                word = encode_instruction(base, fields)
                output.extend(word.to_bytes(2, "little"))
                listing[pc] = (line_number, base.upper(), fields)
        except AssemblyError as error:
            raise AssemblyError(f"line {line_number}: {error}") from None
    return bytes(output), listing, {name: origin + 2 * index for name, index in labels.items()}


def assemble(source: str, origin: int = DEFAULT_ORIGIN) -> bytes:
    return assemble_with_listing(source, origin)[0]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="uncrust", description=__doc__)
    parser.add_argument("source", type=Path, help="assembly source file (.crust)")
    parser.add_argument("output", type=Path, help="output binary file")
    parser.add_argument("--origin", type=lambda text: int(text, 0), default=DEFAULT_ORIGIN,
                        help="byte load address for LA (default: 0x1000; no padding emitted)")
    arguments = parser.parse_args(argv)
    try:
        source = arguments.source.read_text(encoding="utf-8")
        binary = assemble(source, arguments.origin)
    except AssemblyError as error:
        parser.exit(1, f"{arguments.source}:{error}\n")
    except (OSError, UnicodeError) as error:
        parser.exit(1, f"{arguments.source}: {error}\n")
    try:
        arguments.output.write_bytes(binary)
    except OSError as error:
        parser.exit(1, f"{arguments.output}: {error}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
