library ieee;
use ieee.std_logic_1164.all;

use std.textio.all;

library external_deps;

use external_deps.wishbone_pkg.t_wishbone_slave_in;
use external_deps.wishbone_pkg.t_wishbone_slave_out;
use external_deps.wishbone_pkg.t_wishbone_master_in;
use external_deps.wishbone_pkg.t_wishbone_master_out;
use external_deps.wishbone_pkg.t_wishbone_interface_mode;

use work.types.all;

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

  signal last_gpio_out : word := x"00000000";
  signal gpio_out : word;
  signal cycle_count : natural := 0;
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
      wb_s_o => wb_mem_o,
      gpio_out => gpio_out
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

  check_status: process(clock) is begin
    if rising_edge(clock) then
      if last_gpio_out(15 downto 8) /= gpio_out(15 downto 8) then
        if gpio_out(15 downto 8) = x"01" then
          report "GPIO indicates processing started";
        elsif gpio_out(15 downto 8) = x"02" then
          report "GPIO indicates processing ended; exit code " & to_hstring(gpio_out(7 downto 0));

          assert gpio_out(7 downto 0) = x"00" report "Exited with nonzero";

          std.env.finish;
        end if;
      end if;

      if cycle_count = 10 and gpio_out(15 downto 8) = x"00" then
        assert gpio_out(15 downto 8) /= x"00" report "No process starting indication after 10 cycles";
        std.env.finish;
      end if;

      last_gpio_out <= gpio_out;
      cycle_count <= cycle_count + 1;
    end if;
  end process;

end architecture;
