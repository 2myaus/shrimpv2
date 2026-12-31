library ieee;
use ieee.std_logic_1164.all;

library external_deps;
use external_deps.wishbone_pkg.t_wishbone_slave_in;
use external_deps.wishbone_pkg.t_wishbone_slave_out;
use external_deps.wishbone_pkg.t_wishbone_master_in;
use external_deps.wishbone_pkg.t_wishbone_master_out;
use external_deps.wishbone_pkg.t_wishbone_interface_mode;

use work.types.all;

entity mem is
  generic(
    file_name : string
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

architecture rtl of mem is
  signal wb_a_m_i : t_wishbone_master_in;
  signal wb_a_m_o : t_wishbone_master_out;

  signal wb_b_m_i : t_wishbone_master_in;
  signal wb_b_m_o : t_wishbone_master_out;

  signal gpio_i : word := x"00000000";

  signal wb_mem_request_a : t_wishbone_master_out;
  signal wb_mem_request_b : t_wishbone_master_out;

  signal slaves_rst : std_logic := '1'; -- active-high reset

  function clean_wishbone_master_out(in_val: t_wishbone_master_out) return t_wishbone_master_out is
    variable out_val : t_wishbone_master_out := in_val;
  begin
    if out_val.cyc = '0' then
      out_val.adr := (others => '0');
      out_val.sel := (others => '0');
    end if;

    return out_val;
  end function;
begin

  -- stops X from being set in wishbone components, which was causing warnings
  wb_mem_request_a <= clean_wishbone_master_out(wb_a_m_o);
  wb_mem_request_b <= clean_wishbone_master_out(wb_b_m_o);

  process(clock) is begin
    if rising_edge(clock) then
      if slaves_rst /= '0' then
        slaves_rst <= '0';
      end if;
    end if;
  end process;

  memory: entity external_deps.xwb_dpram
    generic map(
      g_size => 30000,
      g_init_file => file_name,
      g_slave1_interface_mode => pipelined,
      g_slave2_interface_mode => pipelined,
      g_slave1_granularity => external_deps.wishbone_pkg.byte,
      g_slave2_granularity => external_deps.wishbone_pkg.byte
    )
    port map(
      clk_sys_i => clock,
      rst_n_i => not slaves_rst,
      slave1_i => wb_mem_request_a,
      slave1_o => wb_a_m_i,
      slave2_i => wb_mem_i,
      slave2_o => wb_mem_o
    );

  gpio: entity external_deps.xwb_gpio_port
    generic map(
      g_interface_mode => pipelined,
      g_address_granularity => external_deps.wishbone_pkg.byte
    )
    port map(
      clk_sys_i => clock,
      rst_n_i => not slaves_rst,
      slave_i => wb_mem_request_b,
      slave_o => wb_b_m_i,
      gpio_in_i => gpio_i,
      gpio_out_o => gpio_out
    );

  bridge: entity external_deps.xwb_split
    generic map(
      g_mask => x"FFFFFFF8"
    )
    port map(
      clk_sys_i => clock,
      rst_n_i => not slaves_rst,
      slave_i => wb_s_i,
      slave_o => wb_s_o,
      master_i(0) => wb_b_m_i,
      master_i(1) => wb_a_m_i,
      master_o(0) => wb_b_m_o,
      master_o(1) => wb_a_m_o
    );
end architecture;
