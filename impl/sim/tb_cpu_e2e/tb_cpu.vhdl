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

entity tb_cpu is
  generic(
    file_name : string := "tb_code.mem"
  );
end entity;

architecture tb_cpu_a of tb_cpu is
  signal clock: std_logic := '0';
  -- signal reset: std_logic := '0';
  signal wb_instr_i : t_wishbone_slave_in;
  signal wb_instr_o : t_wishbone_slave_out;

  signal wb_mem_i : t_wishbone_slave_in;
  signal wb_mem_o : t_wishbone_slave_out;

  signal last_gpio_out : word := (others => '0');
  signal gpio_out : word;
  signal cycle_count : natural := 0;

  signal status_watch_byte : byte;
  signal last_status_watch_byte : byte;
  signal return_watch_byte : byte;
begin

  status_watch_byte <= gpio_out(23 downto 16);
  last_status_watch_byte <= last_gpio_out(23 downto 16);
  return_watch_byte <= gpio_out(7 downto 0);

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

  check_status: process(clock) is
    alias cpu_regs is << signal .tb_cpu.processor.registers.regs : std_logic_vector(511 downto 0) >>;
  begin
    if rising_edge(clock) then
      if last_status_watch_byte /= status_watch_byte then
        if status_watch_byte = x"01" then
          report "GPIO indicates processing started";
        elsif status_watch_byte = x"02" then
          report "GPIO indicates processing ended; exit code " & to_hstring(return_watch_byte);

          if return_watch_byte /= x"00" then
            report "Registers indicate failure at case " & integer'image(to_integer(unsigned(cpu_regs(95 downto 64))));
          end if;

          assert return_watch_byte = x"00" report "Exited with nonzero";

          std.env.finish;
        end if;
      end if;

      if cycle_count = 256 and status_watch_byte /= x"01" then
        assert status_watch_byte = x"01" report "No process starting indication after 256 cycles";
        std.env.finish;
      end if;

      if cycle_count mod 2048 = 0 then
        report "run " & natural'image(cycle_count) & " cycles";
      end if;

      last_gpio_out <= gpio_out;
      cycle_count <= cycle_count + 1;
    end if;
  end process;

end architecture;
