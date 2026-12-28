#!/usr/bin/env python3
"""Prepend 0x1000 zero bytes to a binary so its program starts at offset 0x1000."""

import argparse
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="input binary file")
    parser.add_argument("output", type=Path, help="zero-padded output binary file")
    arguments = parser.parse_args()
    try:
        program = arguments.source.read_bytes()
        arguments.output.write_bytes(bytes(0x1000) + program)
    except OSError as error:
        parser.exit(1, f"{parser.prog}: {error}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
