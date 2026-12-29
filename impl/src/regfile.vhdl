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

    -- rst : in std_logic
  );
end entity;


architecture rtl of regfile is
  signal regs : std_logic_vector(word'length*16-1 downto 0) := (others => '0');

  function addr_to_reg_val(addr : reg_addr; signal reg_vec: in std_logic_vector) return word is
    variable index : integer;
  begin
    if addr = regaddr_one then
      return (word'length-1 downto 0 => '1');
    end if;
    index := to_integer(unsigned(addr));
    return reg_vec((index+1)*word'length-1 downto index*word'length);
  end function;

  procedure write_reg_val(addr : reg_addr; val : word; signal reg_vec : out std_logic_vector) is
    variable index : integer;
  begin
    if addr = regaddr_one then
      return;
    end if;

    index := to_integer(unsigned(addr));
    reg_vec((index+1)*word'length-1 downto index*word'length) <= val;

    if debug_logs then
      report "value " & to_hstring(val) & " written to register " & to_hstring(addr);
    end if;
  end;

  procedure reset is begin
    regs <= (others => '0');
  end procedure reset;

begin
  reg_r_a_val <= addr_to_reg_val(reg_r_a, regs);
  reg_r_b_val <= addr_to_reg_val(reg_r_b, regs);
  reg_r_c_val <= addr_to_reg_val(reg_r_c, regs);

  init_rst: process(rst) is begin
    if rising_edge(rst) then
      reset;
    end if;
  end process;

  cyc: process(clock) is
  begin
    if rising_edge(clock) and reg_write_enable = '1' then
      write_reg_val(reg_w_a, write_val, regs);
    end if;
  end process;

end architecture;
