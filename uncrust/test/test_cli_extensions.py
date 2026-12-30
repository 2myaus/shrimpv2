"""CLI regressions for macro expansion, origin handling, and installed-module entry points."""
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
from pathlib import Path
from types import SimpleNamespace

from uncrust import main

PROJECT = Path(__file__).resolve().parents[1]


class ExtendedCommandLineTests(unittest.TestCase):
    def invoke(self, *arguments):
        stdout, stderr = StringIO(), StringIO()
        with redirect_stdout(stdout), redirect_stderr(stderr):
            try:
                result = main([str(argument) for argument in arguments])
            except SystemExit as error:
                result = error.code
        return SimpleNamespace(code=result, stdout=stdout.getvalue(), stderr=stderr.getvalue())

    def test_pseudoinstruction_output_bytes(self):
        with tempfile.TemporaryDirectory() as directory:
            source, output = Path(directory) / 'test.crust', Path(directory) / 'program.bin'
            source.write_text('LI32 0x12345678,a0\nSW sp,a0', encoding='utf-8')
            result = self.invoke(source, output)
            self.assertEqual(result.code, 0, result.stderr)
            self.assertEqual(output.read_bytes(), bytes.fromhex('22 d1 42 b3 62 b5 82 b7 02 aa'))

    def test_origin_option_before_or_after_positionals(self):
        with tempfile.TemporaryDirectory() as directory:
            source, output = Path(directory) / 'test.crust', Path(directory) / 'program.bin'
            source.write_text('here: LA here,a0\nRET', encoding='utf-8')
            for args in [('--origin', '0x2000', source, output), (source, output, '--origin', '0x2000')]:
                with self.subTest(args=args):
                    result = self.invoke(*args)
                    self.assertEqual(result.code, 0, result.stderr)
                    self.assertEqual(output.read_bytes(), bytes.fromhex('02 d0 02 b0 02 b2 02 b0 1f c0'))

    def test_origin_does_not_pad_the_output(self):
        with tempfile.TemporaryDirectory() as directory:
            source, output = Path(directory) / 'test.crust', Path(directory) / 'program.bin'
            source.write_text('here: LA here,a0', encoding='utf-8')
            self.assertEqual(self.invoke(source, output, '--origin', '0x80000000').code, 0)
            self.assertEqual(output.stat().st_size, 8)

    def test_origin_argument_parsing_errors(self):
        for arguments in [('in.crust', 'out.bin', '--origin'),
                          ('in.crust', 'out.bin', '--origin', 'nope')]:
            with self.subTest(arguments=arguments):
                self.assertEqual(self.invoke(*arguments).code, 2)
        self.assertIn('--origin', self.invoke('--help').stdout)

    def test_origin_semantic_errors_preserve_output(self):
        with tempfile.TemporaryDirectory() as directory:
            source, output = Path(directory) / 'test.crust', Path(directory) / 'program.bin'
            source.write_text('NOP', encoding='utf-8')
            for origin in ('-1', '1', '0x100000000'):
                with self.subTest(origin=origin):
                    output.write_bytes(b'keep')
                    result = self.invoke(source, output, '--origin', origin)
                    self.assertEqual(result.code, 1)
                    self.assertIn('origin', result.stderr)
                    self.assertEqual(output.read_bytes(), b'keep')

    def test_invalid_macro_does_not_create_or_truncate_output(self):
        with tempfile.TemporaryDirectory() as directory:
            source, output = Path(directory) / 'test.crust', Path(directory) / 'program.bin'
            for text in ('LI32 0x12345678,a0\nLA missing,t1', 'LI32 0x100000000,a0', 'SW bad,a0'):
                with self.subTest(source=text):
                    source.write_text(text, encoding='utf-8')
                    if output.exists(): output.unlink()
                    self.assertEqual(self.invoke(source, output).code, 1)
                    self.assertFalse(output.exists())
                    output.write_bytes(b'keep')
                    self.assertEqual(self.invoke(source, output).code, 1)
                    self.assertEqual(output.read_bytes(), b'keep')

    def test_macro_error_reports_original_file_and_line(self):
        with tempfile.TemporaryDirectory() as directory:
            source, output = Path(directory) / 'test.crust', Path(directory) / 'program.bin'
            source.write_text('# heading\nLI32 0x12345678,a0\nLA absent,t1', encoding='utf-8')
            result = self.invoke(source, output)
            self.assertEqual(result.code, 1)
            self.assertIn(f"{source}:line 3: undefined label 'absent'", result.stderr)
            self.assertNotIn('Traceback', result.stderr)

    def test_standalone_script_accepts_macros_and_origin(self):
        with tempfile.TemporaryDirectory() as directory:
            source, output = Path(directory) / 'test.crust', Path(directory) / 'program.bin'
            source.write_text('here: LA here,a0\nRET', encoding='utf-8')
            result = subprocess.run([sys.executable, str(PROJECT / 'src/uncrust.py'),
                                     str(source), str(output), '--origin', '0x2000'],
                                    cwd=directory, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(output.read_bytes(), bytes.fromhex('02 d0 02 b0 02 b2 02 b0 1f c0'))

    def test_padx1000_preserves_expanded_program(self):
        with tempfile.TemporaryDirectory() as directory:
            source, binary, image = (Path(directory) / name for name in ('test.crust', 'program.bin', 'image.bin'))
            source.write_text('LI32 0x12345678,a0\nSW sp,a0', encoding='utf-8')
            self.assertEqual(self.invoke(source, binary).code, 0)
            result = subprocess.run([sys.executable, str(PROJECT / 'src/padx1000.py'), str(binary), str(image)],
                                    cwd=directory, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(image.read_bytes(), bytes(0x1000) + binary.read_bytes())


if __name__ == '__main__':
    unittest.main()
