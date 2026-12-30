"""Keep documented assembly and Python API examples executable."""
import re
import unittest
from pathlib import Path

from uncrust import assemble, assemble_with_listing

PROJECT = Path(__file__).resolve().parents[1]
DOCUMENTS = [PROJECT / 'README.md', PROJECT / 'docs/pseudoinstructions.md']


class DocumentationTests(unittest.TestCase):
    def test_assembly_code_blocks_assemble(self):
        for document in DOCUMENTS:
            snippets = re.findall(r'^```asm\n(.*?)^```', document.read_text(encoding='utf-8'), re.M | re.S)
            self.assertTrue(snippets, f'no assembly examples in {document.name}')
            for index, source in enumerate(snippets, 1):
                with self.subTest(document=document.name, example=index):
                    self.assertTrue(assemble(source))

    def test_python_api_code_blocks_execute(self):
        count = 0
        for document in DOCUMENTS:
            snippets = re.findall(r'^```python\n(.*?)^```', document.read_text(encoding='utf-8'), re.M | re.S)
            for index, source in enumerate(snippets, 1):
                with self.subTest(document=document.name, example=index):
                    exec(compile(source, f'{document.name}:example-{index}', 'exec'), {})
                    count += 1
        self.assertGreaterEqual(count, 2)

    def test_shipped_example_programs(self):
        self.assertEqual(assemble((PROJECT / 'example.crust').read_text(encoding='utf-8')),
                         bytes.fromhex('3d d0 fd 4f ed ef 1f c0'))
        code, _, labels = assemble_with_listing(
            (PROJECT / 'examples/pseudoinstructions.crust').read_text(encoding='utf-8'))
        self.assertEqual(len(code), 48)
        self.assertEqual(labels, {'leaf': 0x102A, 'done': 0x102E})
        self.assertEqual(code[-2:], bytes.fromhex('ff ef'))

    def test_documented_twenty_byte_layout(self):
        source = 'entry: LI32 0x12345678,a0\nBRA done\nLA entry,t0\ndone: RET'
        binary, listing, labels = assemble_with_listing(source)
        self.assertEqual(binary, bytes.fromhex('22d142b362b582b74fe00dd00db00db10db01fc0'))
        self.assertEqual(labels, {'entry': 0x1000, 'done': 0x1012})
        self.assertEqual(listing[0x1008], (2, 'BNEZI', ['4', 'f']))


if __name__ == '__main__':
    unittest.main()
