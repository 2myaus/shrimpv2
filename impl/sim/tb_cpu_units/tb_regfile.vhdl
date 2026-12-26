library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.types.all;

entity regfile_tb is
  generic(
    debug_logs : boolean := true
  );
begin
end entity;

architecture regfile_tb_a of regfile_tb is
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

  clock_cycle: process is begin
    wait for 100 ns;
    clock <= not clock;
  end process clock_cycle;

  reg_proc: process is begin
    wait for 50 ns;

    addr_w <= "0001";
    val_in <= (31 => '1', others => '0');

    wait for 100 ns;

    assert val_out_w = (others => '0');
    write_enable <= '1';

    wait for 100 ns;

    assert val_out_w = (31 => '1', others => '0');
    write_enable <= '0';

    wait for 100 ns;

    addr_a <= "0001";
    addr_b <= "0001";

    wait for 100 ns;

    assert val_out_a = (31 => '1', others => '0');
    assert val_out_b = (31 => '1', others => '0');

    val_in <= (0 => '1', others => '0');
    addr_w <= "1111";

    wait for 100 ns;

    assert val_out_w = (others => '1');
    write_enable <= '1';
    
    wait for 100 ns;

    write_enable <= '0';
    assert val_out_w = (others => '1');

  end process reg_proc;

end architecture;
