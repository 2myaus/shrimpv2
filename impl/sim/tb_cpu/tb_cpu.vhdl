library ieee;
use ieee.std_logic_1164.all;

use std.textio.all;

library external_deps;

use external_deps.wishbone_pkg.all;

entity cpu_tb is
  generic(
    file_name : string := "tb_code.bin"
  );
  port(
    cpu_wb_i : t_wishbone_master_in;
    cpu_wb_o : t_wishbone_master_out
  );
end entity;

architecture cpu_tb_a of cpu_tb is
  signal clock: std_logic := '0';
  signal reset: std_logic := '0';
  signal ram_slave2_wb_i : t_wishbone_master_in;
  signal ram_slave2_wb_o : t_wishbone_master_out;
begin
  memory: entity external_deps.xwb_dpram
    generic map(
      g_init_file => file_name,
      g_slave1_interface_mode => classic,
      g_slave2_interface_mode => classic,
      g_slave1_granularity => byte,
      g_slave2_granularity => byte
    )
    port map(
      clk_sys_i => clock,
      rst_n_i => reset,
      slave1_i => cpu_wb_o,
      slave1_o => cpu_wb_i,
      slave2_i => ram_slave2_wb_o,
      slave2_o => ram_slave2_wb_i
    );

  clock_cycle: process is begin
    wait for 100 ns;
    clock <= not clock;
  end process clock_cycle;

end architecture;
