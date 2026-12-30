#!/usr/bin/env python3
"""Convert raw bytes to one 32-bit binary-text RAM word per line."""

import argparse
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="Raw binary image")
    parser.add_argument("output", type=Path, help="Text RAM initialization file")
    parser.add_argument("--endian", choices=("little", "big"), default="little")
    args = parser.parse_args()

    data = args.input.read_bytes()
    with args.output.open("w", encoding="ascii", newline="\n") as output:
        for offset in range(0, len(data), 4):
            chunk = data[offset:offset + 4].ljust(4, b"\x00")
            value = int.from_bytes(chunk, args.endian)
            output.write(f"{value:032b}\n")


if __name__ == "__main__":
    main()
