package instruction_cache_pkg is
  type instruction_cache_state is (
    ready, -- given addr is ready to be read from the cache
    stall  -- given addr is not yet in the cache, need more cycles
  );

  type refill_controller_state is (
    idle,             -- no transaction; free to start
    wait_ack_current, -- transaction ongoing; don't change transaction params
    wait_ack_next     -- transaction ongoing; don't change transaction params
  );
end package;

library external_deps;
use external_deps.wishbone_pkg.t_wishbone_master_in;
use external_deps.wishbone_pkg.t_wishbone_master_out;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.types.all;
use work.instruction_cache_pkg.all;

entity instruction_cache is
  port(
    clock : in std_logic;
    ready_state : out instruction_cache_state;

    instruction_addr : in word; -- byte address of the needed instruction
    instruction_val : out cpu_instruction;
    instruction_load : in std_logic; -- whether to load the next instruction

    wb_master_in_instruction : in t_wishbone_master_in; -- wishbone to memory, for reading instructions
    wb_master_out_instruction : out t_wishbone_master_out
  );
end entity;

architecture rtl of instruction_cache is
  type cache_line is record
    data : word;
    base : word; -- treat least-significant bit as validity bit; 1 means uninitialized
  end record;

  type cache_array is array (0 to 1) of cache_line;
  signal cache : cache_array := (
    others => (
      data => (others => '0'),
      base => (0 => '1', others => '0')
    )
  );

  signal hit_a : boolean;
  signal hit_b : boolean;
  signal instruction_a, instruction_b : cpu_instruction;

  signal wb_cyc : std_logic := '0';
  signal wb_stb : std_logic := '0';
  signal mem_read_addr : word;

  signal wb_ack_i : std_logic;
  signal wb_dat_i : word;
  signal wb_stall_i : std_logic;
  signal wb_rty_i : std_logic;

  signal requested_unmet : boolean; -- whether the curretly requested instruction is not cached

  signal next_requested_a : boolean;
  signal next_requested_b : boolean;
  signal next_unmet : boolean; -- whether the next sequential instruction pair is not cached

  signal instruction_addr_floored : word;
  signal next_addr : word;

  signal refill_state : refill_controller_state := idle;
  signal instruction_val_latched : cpu_instruction := (others => '1');
  signal instruction_val_imm : cpu_instruction;
  signal instruction_ready_latched : instruction_cache_state := stall;

begin
  wb_master_out_instruction.we <= '0';
  wb_master_out_instruction.sel <= "1111";
  wb_master_out_instruction.cyc <= wb_cyc;
  wb_master_out_instruction.stb <= wb_stb;
  wb_master_out_instruction.adr <= mem_read_addr;
  wb_master_out_instruction.dat <= (others => '0');

  wb_ack_i <= wb_master_in_instruction.ack;
  wb_dat_i <= wb_master_in_instruction.dat;
  wb_stall_i <= wb_master_in_instruction.stall;
  wb_rty_i <= wb_master_in_instruction.rty;

  next_addr <= std_logic_vector(unsigned(instruction_addr_floored) + 4);

  instruction_addr_floored <= instruction_addr(instruction_addr'high downto 2) & "00";

  hit_a <= instruction_addr_floored = cache(0).base;
  hit_b <= instruction_addr_floored = cache(1).base;
  requested_unmet <= not (hit_a or hit_b);

  next_requested_a <= next_addr = cache(0).base;
  next_requested_b <= next_addr = cache(1).base;
  next_unmet <= not (next_requested_a or next_requested_b);

  instruction_a <= cache(0).data(15 downto 0) when instruction_addr(1) = '0'
    else cache(0).data(31 downto 16);

  instruction_b <= cache(1).data(15 downto 0) when instruction_addr(1) = '0'
    else cache(1).data(31 downto 16);

  instruction_val_imm <= instruction_a when hit_a
    else instruction_b when hit_b
    else (others => '0');

  instruction_val <= instruction_val_latched;

  ready_state <= instruction_ready_latched;
  wb_cyc <= '0' when refill_state = idle else '1';

  latch_instruction : process(clock) is begin
    if rising_edge(clock) then
      if instruction_load = '1' then
        instruction_val_latched <= instruction_val_imm;

        if requested_unmet then
          instruction_ready_latched <= stall;
        else
          instruction_ready_latched <= ready;
        end if;
      end if;
    end if;
  end process;

  -- currently unoptimized pipeline wishbone where we still wait for ack before sending next read.
  -- can be sped up
  fetch_instructions : process(clock) is
    variable destination : integer range 0 to 1;
  begin
    if rising_edge(clock) then
      case refill_state is
        when idle =>
          if requested_unmet then
            refill_state <= wait_ack_current;
            mem_read_addr <= instruction_addr_floored;
            wb_stb <= '1';
          elsif next_unmet then
            refill_state <= wait_ack_next;
            mem_read_addr <= next_addr;
            wb_stb <= '1';
          else
            refill_state <= idle;
            mem_read_addr <= next_addr;
            wb_stb <= '0';
          end if;

        when wait_ack_current | wait_ack_next =>
          if wb_stb = '1' and wb_stall_i = '0' then
            wb_stb <= '0';
          end if;
          if wb_ack_i = '1' then
            destination := 0;
            if requested_unmet then
              if next_requested_a then
                destination := 1;
              end if;
            elsif hit_a then
              destination := 1;
            end if;

            cache(destination) <= (
              data => wb_dat_i,
              base => mem_read_addr
            );
            refill_state <= idle;
          elsif wb_rty_i = '1' then
            refill_state <= idle;
          end if;
      end case;
    end if;
  end process;

end architecture;
