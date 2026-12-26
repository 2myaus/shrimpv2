library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.types.all;

--! internal CPU registers, there are 16. addressed with 4 bits
entity regfile is
  generic(
    debug_logs : boolean := false
  );
  port(
    reg_r_a : in reg_addr;
    reg_r_b : in reg_addr;
    reg_r_c : in reg_addr;
    reg_w_a : in reg_addr; -- Register to write to

    write_val : in word; -- Value that gets written to reg_w
    reg_write_enable : in std_logic; -- Whether to write on clock signal

    clock : in std_logic;

    reg_r_a_val : out word; -- Value in reg_r_a
    reg_r_b_val : out word;  -- Value in reg_r_b
    reg_r_c_val : out word  -- Value in reg_r_c
  );
end entity;


architecture regfile_a of regfile is
  signal regs : std_logic_vector(32*16-1 downto 0);

  function addr_to_reg_val(addr : reg_addr; signal reg_vec: in std_logic_vector) return word is
    variable index : integer;
  begin
    index := to_integer(unsigned(addr));
    return reg_vec((index+1)*32-1 downto index*32);
  end function;

  procedure write_reg_val(addr : reg_addr; val : word; signal regs : out std_logic_vector) is
    variable index : integer;
  begin
    if addr = regaddr_one then
      return;
    end if;

    index := to_integer(unsigned(addr));
    regs((index+1)*32-1 downto index*32) <= val;

    if debug_logs then
      report "value" & to_hstring(val) & "written to register " & to_hstring(addr);
    end if;
  end;

begin
  -- one-reg
  regs(32*16-1 downto 32*15) <= "11111111111111111111111111111111";

  reg_r_a_val <= addr_to_reg_val(reg_r_a, regs);
  reg_r_b_val <= addr_to_reg_val(reg_r_b, regs);
  reg_r_c_val <= addr_to_reg_val(reg_r_c, regs);

  process(clock) is
  begin
    if rising_edge(clock) and reg_write_enable = '1' then
      write_reg_val(reg_w_a, write_val, regs);
    end if;
  end process;

end architecture;
