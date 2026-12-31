package alu_func is
  type alu_function is (alu_add, alu_sub, alu_and, alu_or, alu_xor, alu_sra);
end package;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.types.all;
use work.alu_func.all;

entity alu is
  port(
    in_a : in word;
    in_b : in word;
    func : in alu_function;

    out_a : out word
  );
end entity alu;

architecture rtl of alu is
  signal in_b_int : integer;
begin
  in_b_int <=
  -32 when signed(in_b) <= -32 else
   32 when signed(in_b) >=  32 else
   to_integer(signed(in_b(5 downto 0)));

  out_a <=
    std_logic_vector(unsigned(in_a) + unsigned(in_b)) when func = alu_add
    else std_logic_vector(unsigned(in_a) - unsigned(in_b)) when func = alu_sub
    else (others => '0') when (func = alu_sra and in_b_int <= -in_a'length)
    else std_logic_vector( shift_right(signed(in_a), in_b_int)  ) when (func = alu_sra and in_b_int >= 0)
    else std_logic_vector( shift_left(signed(in_a), -in_b_int)  ) when (func = alu_sra and in_b_int < 0)
    else in_a and in_b when func = alu_and
    else in_a or in_b when func = alu_or
    else in_a xor in_b when func = alu_xor
    else (others => '0');
end architecture rtl;
