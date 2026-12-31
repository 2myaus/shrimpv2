library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use std.textio.all;

library external_deps;

use external_deps.wishbone_pkg.t_wishbone_slave_in;
use external_deps.wishbone_pkg.t_wishbone_slave_out;
use external_deps.wishbone_pkg.t_wishbone_master_in;
use external_deps.wishbone_pkg.t_wishbone_master_out;
use external_deps.wishbone_pkg.t_wishbone_interface_mode;

use work.types.all;

entity top_cpu is
  generic(
    file_name : string := "../../gpio_blink.mem"
    -- file_name : string := "im_not_a_real_file.mem"
  );
  port(
    clk: in std_logic;
    led: out std_logic_vector(3 downto 0)
  );
end entity;

architecture tb_cpu_a of top_cpu is
  -- signal reset: std_logic := '0';
  signal wb_instr_i : t_wishbone_slave_in;
  signal wb_instr_o : t_wishbone_slave_out;

  signal wb_mem_i : t_wishbone_slave_in;
  signal wb_mem_o : t_wishbone_slave_out;

  signal gpio_out : word;

  signal divided_clk : std_logic := '0';
begin
  led <= gpio_out(15 downto 12);
  memory: entity work.mem
    generic map(
      file_name => file_name
    )
    port map(
      clock => divided_clk,
      wb_mem_i => wb_instr_i,
      wb_mem_o => wb_instr_o,
      wb_s_i => wb_mem_i,
      wb_s_o => wb_mem_o,
      gpio_out => gpio_out
    );

  processor: entity work.cpu
    port map(
      clock => divided_clk,
      wb_master_in_data => wb_mem_o,
      wb_master_out_data => wb_mem_i,
      wb_master_in_instruction => wb_instr_o,
      wb_master_out_instruction => wb_instr_i
    );

  process(clk) is begin
    if rising_edge(clk) then
      divided_clk <= not divided_clk;
    end if;
  end process;
end architecture;
