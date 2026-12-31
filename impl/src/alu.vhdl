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
  function bounded_sra(a, b : word) return word is
  begin
    if signed(b) >= 32 then
      return (a'range => a(a'high));
    elsif signed(b) <= -32 then
      return (a'range => '0');
    elsif b(b'high) = '0' then
      return std_logic_vector(
        shift_right(signed(a), to_integer(unsigned(b(4 downto 0))))
      );
    else
    return std_logic_vector(
      shift_left(
        unsigned(a(30 downto 0) & '0'),
        to_integer(unsigned(not b(4 downto 0)))
      )
    );
  end if;
  end function;

begin
  out_a <=
    std_logic_vector(unsigned(in_a) + unsigned(in_b)) when func = alu_add
    else std_logic_vector(unsigned(in_a) - unsigned(in_b)) when func = alu_sub
    else bounded_sra(in_a, in_b) when func = alu_sra
    else in_a and in_b when func = alu_and
    else in_a or in_b when func = alu_or
    else in_a xor in_b when func = alu_xor
    else (others => '0');
end architecture rtl;
