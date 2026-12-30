"""Relocation, expanded instruction counts, and source-listing regressions."""
import unittest

from uncrust import AssemblyError, assemble, assemble_with_listing


class AddressAndListingTests(unittest.TestCase):
    def test_la_keeps_four_words_at_every_origin(self):
        for origin in (0, 0x1000, 0x2000, 0x80000000):
            with self.subTest(origin=origin):
                code, listing, labels = assemble_with_listing('start: LA start,a0\nRET', origin)
                self.assertEqual(len(code), 10)
                self.assertEqual(labels['start'], origin)
                self.assertEqual([item[1] for item in listing.values()], ['LI', 'ADDSI', 'ADDSI', 'ADDSI', 'JALR'])
        self.assertEqual(assemble('start: LA start,a0', 0),
                         assemble('LI 0,a0\nADDSI 0,a0\nADDSI 0,a0\nADDSI 0,a0'))

    def test_la_offsets_are_bytes_and_can_produce_odd_addresses(self):
        source = 'LA target-0x2,a2\nLA target+1,t0\ntarget: NOP'
        code, _, labels = assemble_with_listing(source)
        self.assertEqual(labels['target'], 0x1010)
        self.assertEqual(code[:8], assemble('LI 0,a2\nADDSI 0,a2\nADDSI 16,a2\nADDSI 14,a2'))
        self.assertEqual(code[8:16], assemble('LI 0,t0\nADDSI 0,t0\nADDSI 16,t0\nADDSI 17,t0'))

    def test_forward_and_backward_address_references(self):
        source = 'start: LA end,a0\nLA start,t1\nend: RET'
        code, listing, labels = assemble_with_listing(source)
        self.assertEqual(labels, {'start': 0x1000, 'end': 0x1010})
        self.assertEqual(code[:8], assemble('LI 0,a0\nADDSI 0,a0\nADDSI 16,a0\nADDSI 16,a0'))
        self.assertEqual(listing[0x100E], (2, 'ADDSI', ['0', 't1']))

    def test_labels_follow_li32_variable_lengths(self):
        _, _, labels = assemble_with_listing(
            'one: LI32 -1,a0\ntwo: LI32 0x80,a0\nthree: LI32 0x7FFFFF,a0\n'
            'four: LI32 0x800000,a0\nend:')
        self.assertEqual(labels, {'one': 0x1000, 'two': 0x1002, 'three': 0x1006,
                                  'four': 0x100C, 'end': 0x1014})

    def test_branches_count_all_expanded_words(self):
        source = 'entry: LI32 0x12345678,a0\nBRA done\nLA entry,t0\ndone: RET'
        code, listing, labels = assemble_with_listing(source)
        self.assertEqual(labels['done'], 0x1012)
        self.assertEqual(listing[0x1008], (2, 'BNEZI', ['4', 'f']))
        self.assertEqual(code[8:10], assemble('BNEZI 4,f'))
        self.assertEqual(assemble('start: LI32 0x80,a0\nBRA start'),
                         assemble('LI 0,a0\nADDSI 128,a0\nBNEZI -3,f'))

    def test_forward_branch_limit_includes_macros(self):
        source = 'BRA end\nLI32 0x12345678,a0\n' + 'NOP\n' * 123 + 'end: RET'
        self.assertEqual(assemble(source)[:2], assemble('BNEZI 127,f'))
        with self.assertRaisesRegex(AssemblyError, r'-128\.\.127'):
            assemble(source.replace('end: RET', 'NOP\nend: RET'))

    def test_backward_branch_limit_includes_macros(self):
        source = 'start: LA start,a0\n' + 'NOP\n' * 123 + 'BRA start'
        self.assertEqual(assemble(source)[-2:], assemble('BNEZI -128,f'))
        with self.assertRaisesRegex(AssemblyError, r'-128\.\.127'):
            assemble(source.replace('BRA start', 'NOP\nBRA start'))

    def test_label_aliases_are_case_sensitive(self):
        code, _, labels = assemble_with_listing('First: alias: LI32 0x80,a0\nBRA First\nend:')
        self.assertEqual(labels, {'First': 0x1000, 'alias': 0x1000, 'end': 0x1006})
        self.assertEqual(len(code), 6)
        for source in ('First: NOP\nLA first,a0', 'First: NOP\nBRA first'):
            with self.assertRaisesRegex(AssemblyError, "undefined label 'first'"): assemble(source)

    def test_listing_exposes_canonical_instructions(self):
        _, listing, _ = assemble_with_listing('LBU t1,a0\nSW.FF sp,a0\nMOV a0,a1\nRET')
        self.assertEqual(listing, {
            0x1000: (1, 'MEM', ['0', 't1', 'a0']),
            0x1002: (2, 'MEM', ['15', 'sp', 'a0']),
            0x1004: (3, 'OR', ['a0', 'a0', 'a1']),
            0x1006: (4, 'JALR', ['0', 'ra', 'f']),
        })

    def test_listing_maps_expansions_to_original_source_lines(self):
        source = '# heading\n\nLI32 0x12345678,a0\n# gap\nLA end,t1\nend: RET'
        code, listing, labels = assemble_with_listing(source)
        self.assertEqual(list(listing), list(range(0x1000, 0x1000 + len(code), 2)))
        self.assertEqual([item[0] for item in listing.values()], [3] * 4 + [5] * 4 + [6])
        self.assertEqual(labels['end'], 0x1010)

    def test_origin_relocates_la_only(self):
        source = 'entry: LA entry,a0\nLI32 0x12345678,a1\nBRA entry'
        a, _, labels_a = assemble_with_listing(source)
        b, _, labels_b = assemble_with_listing(source, origin=0x2000)
        self.assertNotEqual(a[:8], b[:8])
        self.assertEqual(a[8:], b[8:])
        self.assertEqual(labels_a['entry'], 0x1000)
        self.assertEqual(labels_b['entry'], 0x2000)
        self.assertEqual(a, assemble(source, origin=0x1000))

    def test_invalid_origins_and_program_overflow(self):
        for origin in (-2, 1, 0x100000000, '0x1000', 1.5):
            with self.subTest(origin=origin), self.assertRaises(AssemblyError): assemble('NOP', origin)
        self.assertEqual(assemble('NOP', 0xFFFFFFFE), bytes.fromhex('ff 1f'))
        with self.assertRaisesRegex(AssemblyError, 'exceeds'):
            assemble('NOP\nNOP', 0xFFFFFFFE)

    def test_la_rejects_resolved_address_overflow(self):
        with self.assertRaisesRegex(AssemblyError, 'outside'):
            assemble('start: LA start-1,a0', 0)
        with self.assertRaisesRegex(AssemblyError, 'outside'):
            assemble('LA end+2,a0\nend: NOP', 0xFFFFFFF6)
        # The preceding odd address is legal, despite being outside signed INTEGER range.
        self.assertEqual(len(assemble('LA end+1,a0\nend: NOP', 0xFFFFFFF6)), 10)

    def test_invalid_label_expressions_and_registers(self):
        for expression in ('0x1000', 'target+1+2', 'target+-1', 'target--1',
                           'target+oops', 'target+', 'target + 1'):
            with self.subTest(expression=expression), self.assertRaises(AssemblyError):
                assemble(f'LA {expression},a0\ntarget: RET')
        with self.assertRaisesRegex(AssemblyError, 'unknown register'):
            assemble('target: LA target,bad')

    def test_errors_keep_source_line_numbers(self):
        for instruction in ('LA absent,a0', 'LI32 0x100000000,a0', 'LA target+,a0', 'LW bad,a0'):
            with self.subTest(instruction=instruction), self.assertRaisesRegex(AssemblyError, '^line 3:'):
                assemble('# comment\n\n' + instruction)
        with self.assertRaisesRegex(AssemblyError, "line 2: duplicate label 'x'"):
            assemble('x: LI32 0x12345678,a0\nx: RET')
        self.assertEqual(assemble_with_listing('start: end:', 0), (b'', {}, {'start': 0, 'end': 0}))


if __name__ == '__main__':
    unittest.main()
