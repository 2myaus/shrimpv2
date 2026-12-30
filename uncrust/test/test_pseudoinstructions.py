"""Encoding and expansion regressions for the public pseudoinstruction syntax."""
import unittest

from uncrust import AssemblyError, assemble, assemble_with_listing, encode_instruction


class MemoryAliasTests(unittest.TestCase):
    aliases = [
        'LBU', 'LHU', 'LW', 'LW.F3', 'LB', 'LH', 'LW.F6', 'LW.F7',
        'SB', 'SH', 'SW', 'SW.FB', 'SB.FC', 'SH.FD', 'SW.FE', 'SW.FF',
    ]

    def test_every_func_has_an_exact_alias(self):
        for func, name in enumerate(self.aliases):
            for address in ('sp', 'ra', 't1', 'f'):
                for value in ('sp', 'a2', 't0', 'f'):
                    with self.subTest(func=func, address=address, value=value):
                        expected = assemble(f'MEM {func},{address},{value}')
                        actual = assemble(f'{name} {address},{value}')
                        self.assertEqual(actual, expected)
                        self.assertEqual(len(actual), 2)
                        self.assertEqual(encode_instruction(name, [address, value]),
                                         int.from_bytes(expected, 'little'))

    def test_address_register_is_first_for_loads_and_stores(self):
        self.assertEqual(assemble('LBU t1,a0'), bytes.fromhex('e2 a0'))
        self.assertEqual(assemble('SW t1,a0'), bytes.fromhex('e2 aa'))
        self.assertNotEqual(assemble('SW t1,a0'), assemble('SW a0,t1'))

    def test_case_and_numeric_register_aliases(self):
        for name in self.aliases:
            with self.subTest(name=name):
                self.assertEqual(assemble(f'{name.lower()} R14,A2'), assemble(f'{name} t1,a2'))

    def test_address_and_value_may_be_the_same_register(self):
        for func, name in enumerate(self.aliases):
            for register in ('sp', 'a0', 'ra', 'f'):
                with self.subTest(name=name, register=register):
                    self.assertEqual(assemble(f'{name} {register},{register}'),
                                     assemble(f'MEM {func},{register},{register}'))

    def test_alternate_encodings_are_not_canonicalized(self):
        for names in [('LW', 'LW.F3', 'LW.F6', 'LW.F7'),
                      ('SB', 'SB.FC'), ('SH', 'SH.FD'),
                      ('SW', 'SW.FB', 'SW.FE', 'SW.FF')]:
            with self.subTest(names=names):
                self.assertEqual(len({assemble(f'{name} t1,a0') for name in names}), len(names))

    def test_invalid_memory_alias_operands(self):
        for name in self.aliases:
            for operands in ('a0', 'a0,a1,a2', '1,a0', 'a0,16', 'r16,a0'):
                with self.subTest(name=name, operands=operands), self.assertRaises(AssemblyError):
                    assemble(f'{name} {operands}')
        for name in ('SW.F3', 'LW.F2', 'LW.F03', 'SB.F10'):
            with self.subTest(name=name), self.assertRaises(AssemblyError):
                assemble(f'{name} t1,a0')


class SingleWordAliasTests(unittest.TestCase):
    expansions = [
        ('MOV a3,a2', 'OR a3,a3,a2'), ('CLR t0', 'XOR t0,t0,t0'),
        ('NOT a0,a2', 'XOR a0,f,a2'), ('NOP', 'OR f,f,f'),
        ('JMP s5', 'JALR 0,s5,f'), ('CALL t1', 'JALR 0,t1,ra'),
        ('RET', 'JALR 0,ra,f'), ('BRA -1', 'BNEZI -1,f'),
        ('INC sp', 'ADDI 1,sp'), ('DEC a0', 'ADDI -1,a0'),
    ]

    def test_exact_base_expansions_and_single_word_api(self):
        for alias, base in self.expansions:
            with self.subTest(alias=alias):
                actual = assemble(alias)
                self.assertEqual(actual, assemble(base))
                self.assertEqual(len(actual), 2)
                mnemonic, *operands = alias.replace(',', ' ').split()
                self.assertEqual(encode_instruction(mnemonic, operands), int.from_bytes(actual, 'little'))

    def test_known_control_and_data_encodings(self):
        for source, expected in [
            ('MOV t1,a0', 0x1EE2), ('NOT t1,a0', 0x2EF2), ('CLR a0', 0x2222),
            ('NOP', 0x1FFF), ('JMP t1', 0xC0EF), ('CALL t1', 0xC0E1),
            ('RET', 0xC01F), ('BRA -1', 0xEFFF), ('INC sp', 0x4010), ('DEC a0', 0x4FF2),
        ]:
            with self.subTest(source=source):
                self.assertEqual(assemble(source), expected.to_bytes(2, 'little'))

    def test_register_aliases_and_in_place_operands(self):
        names = ['sp', 'ra', 'a0', 'a1', 'a2', 'a3', 'a4', 's0',
                 's1', 's2', 's3', 's4', 's5', 't0', 't1', 'f']
        for index, name in enumerate(names):
            for template in ('MOV {0},{0}', 'NOT {0},{0}', 'CLR {0}', 'JMP {0}',
                             'CALL {0}', 'INC {0}', 'DEC {0}'):
                with self.subTest(register=name, template=template):
                    self.assertEqual(assemble(template.format(name)), assemble(template.format(f'R{index}')))

    def test_bra_accepts_numeric_bases(self):
        for value in ('-1', '-0x1', '-0b1', '-0o1'):
            with self.subTest(value=value):
                self.assertEqual(assemble(f'bRa {value}'), bytes.fromhex('ff ef'))
        self.assertEqual(assemble('BRA +0'), bytes.fromhex('0f e0'))

    def test_invalid_alias_arity_and_registers(self):
        for source in ('MOV a0', 'MOV a0,a1,a2', 'CLR', 'CLR a0,a1', 'NOT a0',
                       'NOP a0', 'JMP', 'JMP missing', 'CALL missing', 'RET a0',
                       'BRA', 'BRA 128', 'BRA -129', 'INC 1', 'DEC bad'):
            with self.subTest(source=source), self.assertRaises(AssemblyError):
                assemble(source)


class ConstantMacroTests(unittest.TestCase):
    def test_exact_shortest_expansions_at_sign_boundaries(self):
        cases = {
            '0': 'LI 0,a2', '0x7F': 'LI 127,a2',
            '0x80': 'LI 0,a2\nADDSI 128,a2',
            '0x7FFF': 'LI 127,a2\nADDSI 255,a2',
            '0x8000': 'LI 0,a2\nADDSI 128,a2\nADDSI 0,a2',
            '0x007FFFFF': 'LI 127,a2\nADDSI 255,a2\nADDSI 255,a2',
            '0x00800000': 'LI 0,a2\nADDSI 128,a2\nADDSI 0,a2\nADDSI 0,a2',
            '0xFFFFFFFF': 'LI -1,a2', '0xFFFFFF80': 'LI -128,a2',
            '0xFFFFFF7F': 'LI -1,a2\nADDSI 127,a2',
            '0xFFFF8000': 'LI -128,a2\nADDSI 0,a2',
            '0xFFFF7FFF': 'LI -1,a2\nADDSI 127,a2\nADDSI 255,a2',
            '0x12345678': 'LI 18,a2\nADDSI 52,a2\nADDSI 86,a2\nADDSI 120,a2',
            '-0x80000000': 'LI -128,a2\nADDSI 0,a2\nADDSI 0,a2\nADDSI 0,a2',
        }
        for value, expansion in cases.items():
            with self.subTest(value=value):
                self.assertEqual(assemble(f'LI32 {value},a2'), assemble(expansion))

    def test_signed_and_unsigned_bit_pattern_spellings(self):
        for signed, unsigned in [(-1, 0xFFFFFFFF), (-128, 0xFFFFFF80),
                                 (-32768, 0xFFFF8000), (-2147483648, 0x80000000)]:
            with self.subTest(signed=signed):
                self.assertEqual(assemble(f'LI32 {signed},a0'), assemble(f'LI32 {unsigned:#x},a0'))

    def test_positive_ff_is_not_negative_one(self):
        self.assertEqual(assemble('LI32 0xFF,a0'), assemble('LI 0,a0\nADDSI 255,a0'))
        self.assertNotEqual(assemble('LI32 0xFF,a0'), assemble('LI -1,a0'))
        with self.assertRaises(AssemblyError): assemble('LI 0xFF,a0')

    def test_expansion_has_no_scratch_register(self):
        for index in range(16):
            code, listing, _ = assemble_with_listing(f'LI32 0x12345678,r{index}')
            with self.subTest(register=index):
                self.assertEqual(len(code), 8)
                self.assertEqual([item[1] for item in listing.values()], ['LI', 'ADDSI', 'ADDSI', 'ADDSI'])
                self.assertTrue(all(item[2][-1] == f'r{index}' for item in listing.values()))

    def test_numeric_bases_and_case(self):
        expected = assemble('LI32 255,t0')
        for value in ('0xFF', '0b11111111', '+0o377'):
            with self.subTest(value=value):
                self.assertEqual(assemble(f'li32 {value},T0'), expected)

    def test_invalid_values_registers_and_arity(self):
        for source in ('LI32 -2147483649,a0', 'LI32 0x100000000,a0', 'LI32 label,a0',
                       'LI32 1+2,a0', 'LI32 1.0,a0', 'LI32 1,bad', 'LI32 1', 'LI32 1,a0,a1'):
            with self.subTest(source=source), self.assertRaises(AssemblyError): assemble(source)

    def test_encode_instruction_always_rejects_multiword_macro_names(self):
        for mnemonic in ('LI32', 'LA'):
            with self.subTest(mnemonic=mnemonic), self.assertRaisesRegex(AssemblyError, 'use assemble'):
                encode_instruction(mnemonic, ['0', 'a0'])


if __name__ == '__main__':
    unittest.main()
