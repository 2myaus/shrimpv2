library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.types.all;

entity tb_regfile is
  generic(
    debug_logs : boolean := true
  );
begin
end entity;

architecture tb_regfile_a of tb_regfile is
  signal clock : std_logic := '0';

  signal addr_a : reg_addr := "0000";
  signal addr_b : reg_addr := "0000";
  signal addr_w : reg_addr := "0000";

  signal write_enable : std_logic := '0';
  signal val_in : word := (others => '0');

  signal val_out_a : word;
  signal val_out_b : word;
  signal val_out_w : word;

begin
  r1 : entity work.regfile generic map(
    debug_logs => debug_logs
  ) port map
  (
    clock => clock,
    reg_r_a => addr_a,
    reg_r_b => addr_b,
    reg_r_c => addr_w,
    reg_w_a => addr_w,
    write_val => val_in,
    reg_write_enable => write_enable,
    reg_r_a_val => val_out_a,
    reg_r_b_val => val_out_b,
    reg_r_c_val => val_out_w
  );

  reg_proc: process is
    constant val_0 : word := (others => '0');
    constant val_1 : word := (others => '1');
    constant val_test_a : word := (31 => '1', others => '0');
    constant val_test_b : word := (0 => '1', others => '0');

    procedure cycle is begin
      wait for 25 ns;
      clock <= not clock;
      wait for 50 ns;
      clock <= not clock;
      wait for 25 ns;
    end procedure;

    procedure test_reg(reg : reg_addr) is begin
      addr_a <= regaddr_one;
      addr_b <= regaddr_one;

      addr_w <= reg;
      val_in <= val_0;
      write_enable <= '1';
      cycle;
      write_enable <= '0';
      assert val_out_w = val_0;
      assert val_out_a = val_1 report "One-register (F) is not reading 1";
      assert val_out_b = val_1 report "One-register (F) is not reading 1";

      addr_a <= reg;
      addr_w <= reg;
      val_in <= val_test_a;
      assert val_out_w = val_0;
      write_enable <= '1';
      cycle;
      write_enable <= '0';
      assert val_out_w = val_test_a;
      assert val_out_a = val_test_a;
      assert val_out_b /= val_test_a;

      addr_a <= regaddr_one;
      addr_b <= reg;
      addr_w <= reg;
      val_in <= val_test_b;
      assert val_out_w = val_test_a;
      write_enable <= '1';
      cycle;
      write_enable <= '0';
      assert val_out_w = val_test_b;
      assert val_out_a /= val_test_b;
      assert val_out_b = val_test_b;

      addr_a <= reg;
      addr_b <= reg;
      addr_w <= reg;
      val_in <= val_1;
      assert val_out_w = val_test_b;
      write_enable <= '1';
      cycle;
      write_enable <= '0';
      assert val_out_w = val_1;
      assert val_out_a = val_1;
      assert val_out_b = val_1;

      val_in <= val_0;
      assert val_out_w = val_1;
      write_enable <= '1';
      cycle;
      write_enable <= '0';
      assert val_out_w = val_0;
      assert val_out_a = val_0;
      assert val_out_b = val_0;
      
    end procedure;
  begin

    for reg_idx in 0 to 14 loop
      test_reg(std_logic_vector(to_unsigned(reg_idx, reg_addr'length)));
    end loop;
    std.env.finish;
  
  end process reg_proc;

end architecture;
