library ieee;
use ieee.std_logic_1164.all;

library external_deps;
use external_deps.wishbone_pkg.t_wishbone_slave_in;
use external_deps.wishbone_pkg.t_wishbone_slave_out;
use external_deps.wishbone_pkg.t_wishbone_master_in;
use external_deps.wishbone_pkg.t_wishbone_master_out;
use external_deps.wishbone_pkg.t_wishbone_interface_mode;

use work.types.all;

entity mem_tester is
  generic(
    file_name : string := "tb_code.bin"
  );
  port(
    clock : in std_logic;

    wb_mem_i : in t_wishbone_slave_in;
    wb_mem_o : out t_wishbone_slave_out;

    wb_s_i : in t_wishbone_slave_in;
    wb_s_o : out t_wishbone_slave_out;

    gpio_out : out word
  );
end entity;

architecture rtl of mem_tester is
  signal wb_a_m_i : t_wishbone_master_in;
  signal wb_a_m_o : t_wishbone_master_out;

  signal wb_b_m_i : t_wishbone_master_in;
  signal wb_b_m_o : t_wishbone_master_out;

  signal gpio_o : word := x"00000000";
  signal gpio_i : word;
begin
  gpio_out <= gpio_o; 
  memory: entity external_deps.xwb_dpram
    generic map(
      g_init_file => file_name,
      g_slave1_interface_mode => classic,
      g_slave2_interface_mode => classic,
      g_slave1_granularity => external_deps.wishbone_pkg.byte,
      g_slave2_granularity => external_deps.wishbone_pkg.byte
    )
    port map(
      clk_sys_i => clock,
      rst_n_i => '0',
      slave1_i => wb_a_m_o,
      slave1_o => wb_a_m_i,
      slave2_i => wb_mem_i,
      slave2_o => wb_mem_o
    );

  gpio: entity external_deps.xwb_gpio_port
    generic map(
      g_interface_mode => classic,
      g_address_granularity => external_deps.wishbone_pkg.byte
    )
    port map(
      clk_sys_i => clock,
      rst_n_i => '0',
      slave_i => wb_b_m_o,
      slave_o => wb_b_m_i,
      gpio_in_i => gpio_i,
      gpio_out_o => gpio_o
    );

  bridge: entity external_deps.xwb_split
    generic map(
      g_mask => x"FFFFF000"
    )
    port map(
      clk_sys_i => clock,
      rst_n_i => '0',
      slave_i => wb_s_i,
      slave_o => wb_s_o,
      master_i(0) => wb_a_m_i,
      master_o(0) => wb_a_m_o,
      master_i(1) => wb_b_m_i,
      master_o(1) => wb_b_m_o
    );
end architecture;
