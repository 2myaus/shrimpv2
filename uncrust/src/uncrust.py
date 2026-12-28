"""uncrust: assemble shrimpv2 source into little-endian 16-bit instructions."""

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
    "sp",
    "ra",
    "a0",
    "a1",
    "a2",
    "a3",
    "a4",
    "s0",
    "s1",
    "s2",
    "s3",
    "s4",
    "s5",
    "t0",
    "t1",
    "f",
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


class AssemblyError(ValueError):
    pass


def parse_operand(token: str, field: str) -> int:
    if field in "rx" and token.lower() in REGISTERS:
        return REGISTERS[token.lower()]
    if field == "r":
        raise AssemblyError(f"unknown register '{token}'")
    try:
        value = int(token, 0)
    except ValueError:
        raise AssemblyError(f"invalid integer '{token}'") from None
    width, minimum, maximum = FIELDS[field]
    if not minimum <= value <= maximum:
        raise AssemblyError(f"operand '{token}' must be in {minimum}..{maximum}")
    return value & ((1 << width) - 1)


def encode_instruction(mnemonic: str, operands: list[str]) -> int:
    mnemonic = mnemonic.lower()
    if mnemonic not in INSTRUCTIONS:
        raise AssemblyError(f"unknown instruction '{mnemonic}'")
    word, fields = INSTRUCTIONS[mnemonic]
    if len(operands) != len(fields):
        raise AssemblyError(
            f"{mnemonic.upper()} expects {len(fields)} operands, got {len(operands)}"
        )
    for token, field in zip(operands, fields):
        word = (word << FIELDS[field][0]) | parse_operand(token, field)
    return word


def assemble(source: str) -> bytes:
    labels: dict[str, int] = {}
    instructions: list[tuple[int, list[str]]] = []
    for line_number, line in enumerate(source.splitlines(), 1):
        line = re.split(r"[#;]", line, maxsplit=1)[0].strip()
        while match := LABEL.match(line):
            name = match[1]
            if name in labels:
                raise AssemblyError(f"line {line_number}: duplicate label '{name}'")
            labels[name] = len(instructions)
            line = line[match.end() :].lstrip()
        if line:
            instructions.append((line_number, re.split(r"[\s,]+", line)))

    output = bytearray()
    for position, (line_number, tokens) in enumerate(instructions):
        mnemonic, *operands = tokens
        try:
            if (
                mnemonic.lower() in {"bezi", "bnezi"}
                and operands
                and IDENTIFIER.fullmatch(operands[0])
            ):
                target = operands[0]
                if target not in labels:
                    raise AssemblyError(f"undefined label '{target}'")
                operands[0] = str(labels[target] - position - 1)
            output.extend(encode_instruction(mnemonic, operands).to_bytes(2, "little"))
        except AssemblyError as error:
            raise AssemblyError(f"line {line_number}: {error}") from None
    return bytes(output)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="uncrust", description=__doc__)
    parser.add_argument("source", type=Path, help="assembly source file (.crust)")
    parser.add_argument("output", type=Path, help="output binary file")
    arguments = parser.parse_args(argv)
    try:
        source = arguments.source.read_text(encoding="utf-8")
        binary = assemble(source)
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
