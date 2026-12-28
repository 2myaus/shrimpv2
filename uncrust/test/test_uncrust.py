import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
from pathlib import Path
from types import SimpleNamespace

from uncrust import AssemblyError, assemble, encode_instruction, main


class EncodingTests(unittest.TestCase):
    def test_all_opcodes_against_known_little_endian_bytes(self):
        examples = {
            "AND sp ra a0": "12 00",
            "OR a0 a1 a2": "34 12",
            "XOR a2 a3 a4": "56 24",
            "ADD s0 s1 s2": "89 37",
            "ADDI -1 t0": "fd 4f",
            "SUB s3 s4 s5": "bc 5a",
            "BGE t0 t1 f": "ef 6d",
            "BEZI -2 a0": "e2 7f",
            "SRA a0 t1 a0": "e2 82",
            "SRAI -8 a1": "83 9f",
            "MEM 10 sp a0": "02 aa",
            "ADDSI 0xab s0": "b7 ba",
            "JALR 15 ra f": "1f cf",
            "LI -128 a0": "02 d8",
            "BNEZI 127 t0": "fd e7",
            "ESCP 3 t0 4": "d4 f3",
        }
        for source, expected in examples.items():
            with self.subTest(source=source):
                self.assertEqual(assemble(source), bytes.fromhex(expected))

    def test_register_aliases(self):
        names = [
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
        for index, name in enumerate(names):
            with self.subTest(name=name):
                self.assertEqual(encode_instruction("li", ["0", name]), 0xD000 | index)
                self.assertEqual(
                    assemble(f"AND {name} {name} {name}"),
                    assemble(f"AND r{index} r{index} r{index}"),
                )

    def test_comments_case_and_integer_notation(self):
        source = (
            "\n# comment\n; comment\nLi -0x1, T0 # suffix\nAdDsI 0b1010 T0; suffix\n"
        )
        self.assertEqual(assemble(source), bytes.fromhex("fd df ad b0"))
        self.assertEqual(assemble("LI +0o17 r0"), bytes.fromhex("f0 d0"))
        self.assertEqual(assemble("\n # empty\n; still empty"), b"")

    def test_signed_immediate_limits(self):
        for mnemonic in ("addi", "bezi", "srai", "li", "bnezi"):
            with self.subTest(mnemonic=mnemonic):
                self.assertEqual(
                    encode_instruction(mnemonic, ["-128", "sp"]) & 0xFFF, 0x800
                )
                self.assertEqual(
                    encode_instruction(mnemonic, ["127", "f"]) & 0xFFF, 0x7FF
                )
                for value in ("-129", "128", "0xff"):
                    with self.assertRaises(AssemblyError):
                        assemble(f"{mnemonic} {value} a0")

    def test_unsigned_immediate_limits(self):
        self.assertEqual(assemble("ADDSI 255 f"), bytes.fromhex("ff bf"))
        for value in ("-1", "256"):
            with self.assertRaises(AssemblyError):
                assemble(f"ADDSI {value} f")

    def test_all_misc_function_values(self):
        for function in range(16):
            with self.subTest(function=function):
                self.assertEqual(
                    encode_instruction("mem", [str(function), "t0", "a0"]),
                    0xA0D2 + function * 0x100,
                )
                self.assertEqual(
                    encode_instruction("jalr", [str(function), "ra", "f"]),
                    0xC01F + function * 0x100,
                )
                self.assertEqual(
                    assemble(f"ESCP {function} 13 14"),
                    assemble(f"ESCP {function} t0 t1"),
                )

    def test_escp_operand_limits(self):
        self.assertEqual(assemble("ESCP 0 0 15"), bytes.fromhex("0f f0"))
        for source in ("ESCP 0 -1 0", "ESCP 0 16 0", "ESCP 0 0 -1", "ESCP 0 0 16"):
            with self.subTest(source=source), self.assertRaises(AssemblyError):
                assemble(source)


class LabelTests(unittest.TestCase):
    def test_forward_backward_self_and_adjacent_labels(self):
        source = """
start: entry: LI 3 t0
loop: ADDI -1 t0
      BNEZI loop t0
      BEZI done a0
self: BNEZI self f
done:
"""
        self.assertEqual(
            assemble(source), bytes.fromhex("3d d0 fd 4f ed ef 12 70 ff ef")
        )
        self.assertEqual(
            assemble("BNEZI next f\nnext: LI 0 f"), assemble("BNEZI 0 f\nLI 0 f")
        )
        self.assertEqual(assemble("BEZI entry f\nentry: alias:"), assemble("BEZI 0 f"))

    def test_branch_range_limits(self):
        padding = "LI 0 sp\n"
        for mnemonic in ("BEZI", "BNEZI"):
            with self.subTest(mnemonic=mnemonic):
                forward = assemble(f"{mnemonic} end f\n" + padding * 127 + "end:")
                self.assertEqual(forward[:2], assemble(f"{mnemonic} 127 f"))
                backward = assemble("start:\n" + padding * 127 + f"{mnemonic} start f")
                self.assertEqual(backward[-2:], assemble(f"{mnemonic} -128 f"))
                for source in (
                    f"{mnemonic} end f\n" + padding * 128 + "end:",
                    "start:\n" + padding * 128 + f"{mnemonic} start f",
                ):
                    with self.assertRaisesRegex(AssemblyError, r"-128\.\.127"):
                        assemble(source)

    def test_label_errors(self):
        for source, message in (
            ("a:\na:", "line 2: duplicate label 'a'"),
            ("BEZI missing a0", "line 1: undefined label 'missing'"),
            ("Loop: BNEZI loop a0", "line 1: undefined label 'loop'"),
        ):
            with (
                self.subTest(source=source),
                self.assertRaises(AssemblyError) as raised,
            ):
                assemble(source)
            self.assertEqual(str(raised.exception), message)


class ErrorTests(unittest.TestCase):
    def test_invalid_operands_and_instructions(self):
        for source in (
            "NOPE a0",
            "ADD a0 a1",
            "LI 1 a0 extra",
            "LI",
            "MEM 0 a0",
            "LI 0 a5",
            "LI 0 s6",
            "LI 0 r16",
            "LI 0 2",
            "LI 1.5 a0",
            "MEM 16 a0 a1",
            "MEM -1 a0 a1",
            "MEM 0 1 a0",
            "JALR -1 ra f",
            "JALR 16 ra f",
            "ESCP 16 0 0",
            "ESCP 0 bad 0",
        ):
            with self.subTest(source=source), self.assertRaises(AssemblyError):
                assemble(source)

    def test_error_line_number_counts_blank_lines_and_comments(self):
        with self.assertRaisesRegex(AssemblyError, "line 4: unknown register 'oops'"):
            assemble("# header\n\nLI 1 a0\nADD a0 oops a0")


class CommandLineTests(unittest.TestCase):
    def run_assembler(self, *arguments):
        stdout, stderr = StringIO(), StringIO()
        with redirect_stdout(stdout), redirect_stderr(stderr):
            try:
                returncode = main(list(map(str, arguments)))
            except SystemExit as error:
                returncode = error.code
        return SimpleNamespace(
            returncode=returncode,
            stdout=stdout.getvalue(),
            stderr=stderr.getvalue(),
        )

    def test_cli_output_and_error_preserves_existing_output(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "program.crust"
            output = Path(directory) / "program.bin"
            source.write_text("LI -1 f\nJALR 0 ra f\n", encoding="utf-8")
            result = self.run_assembler(source, output)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(output.read_bytes(), bytes.fromhex("ff df 1f c0"))
            source.write_text("\nLI 128 f", encoding="utf-8")
            result = self.run_assembler(source, output)
            self.assertEqual(result.returncode, 1)
            self.assertIn(f"{source}:line 2:", result.stderr)
            self.assertNotIn("Traceback", result.stderr)
            self.assertEqual(output.read_bytes(), bytes.fromhex("ff df 1f c0"))

    def test_cli_input_and_output_errors(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "program.crust"
            output = Path(directory) / "missing" / "program.bin"
            result = self.run_assembler(source, output)
            self.assertEqual(result.returncode, 1)
            self.assertIn(str(source), result.stderr)
            source.write_bytes(b"\xff")
            self.assertEqual(self.run_assembler(source, output).returncode, 1)
            source.write_text("LI 0 a0", encoding="utf-8")
            result = self.run_assembler(source, output)
            self.assertEqual(result.returncode, 1)
            self.assertIn(str(output), result.stderr)

    def test_cli_argument_errors(self):
        self.assertEqual(self.run_assembler().returncode, 2)

    def test_cli_help(self):
        result = self.run_assembler("--help")
        self.assertEqual(result.returncode, 0)
        self.assertIn("usage: uncrust", result.stdout)
        self.assertEqual(result.stderr, "")


if __name__ == "__main__":
    unittest.main()
