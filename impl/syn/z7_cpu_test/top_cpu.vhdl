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
  );
  port(
    led: out std_logic_vector(3 downto 0);
    clk : in std_logic
  );
end entity;

architecture tb_cpu_a of top_cpu is
  -- signal reset: std_logic := '0';
  signal wb_instr_i : t_wishbone_slave_in;
  signal wb_instr_o : t_wishbone_slave_out;

  signal wb_mem_i : t_wishbone_slave_in;
  signal wb_mem_o : t_wishbone_slave_out;

  signal gpio_out : word;

  signal clk_cpu: std_logic;

  component clk_wiz_0 is
    port (
      clk     : in std_logic;
      clk_cpu : out std_logic;
      reset   : in std_logic;
      locked  : out std_logic
    );
  end component;
begin
  led <= gpio_out(15 downto 12);

  clk_wizard: clk_wiz_0
    port map(
      clk => clk,
      clk_cpu => clk_cpu,
      reset => '0',
      locked => open
    );
  memory: entity work.mem
    generic map(
      file_name => file_name
    )
    port map(
      clock => clk_cpu,
      wb_mem_i => wb_instr_i,
      wb_mem_o => wb_instr_o,
      wb_s_i => wb_mem_i,
      wb_s_o => wb_mem_o,
      gpio_out => gpio_out
    );

  processor: entity work.cpu
    port map(
      clock => clk_cpu,
      wb_master_in_data => wb_mem_o,
      wb_master_out_data => wb_mem_i,
      wb_master_in_instruction => wb_instr_o,
      wb_master_out_instruction => wb_instr_i
    );
end architecture;
