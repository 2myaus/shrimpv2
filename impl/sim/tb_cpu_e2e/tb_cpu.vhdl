library ieee;
use ieee.std_logic_1164.all;

use std.textio.all;

library external_deps;

use external_deps.wishbone_pkg.all;

entity cpu_tb is
  generic(
    file_name : string := "tb_code.bin"
  );
end entity;

architecture cpu_tb_a of cpu_tb is
  signal clock: std_logic := '0';
  -- signal reset: std_logic := '0';
  signal wb_instr_i : t_wishbone_slave_in;
  signal wb_instr_o : t_wishbone_slave_out;

  signal wb_mem_i : t_wishbone_slave_in;
  signal wb_mem_o : t_wishbone_slave_out;
begin

  memory: entity work.mem_tester
    generic map(
      file_name => file_name
    )
    port map(
      clock => clock,
      wb_mem_i => wb_instr_i,
      wb_mem_o => wb_instr_o,
      wb_s_i => wb_mem_i,
      wb_s_o => wb_mem_o
    );

  processor: entity work.cpu
    port map(
      clock => clock,
      wb_master_in_data => wb_mem_o,
      wb_master_out_data => wb_mem_i,
      wb_master_in_instruction => wb_instr_o,
      wb_master_out_instruction => wb_instr_i
    );

  clock_cycle: process is begin
    wait for 100 ns;
    clock <= not clock;
  end process clock_cycle;

end architecture;
