library external_deps;
use external_deps.wishbone_pkg.t_wishbone_master_in;
use external_deps.wishbone_pkg.t_wishbone_master_out;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.types.all;
use work.alu_func.all;
use work.instruction_cache_pkg.instruction_cache_state;

entity cpu is
  port(
    clock : in std_logic;

    wb_master_in_data : in t_wishbone_master_in; -- wishbone to memory, for data
    wb_master_out_data : out t_wishbone_master_out;

    wb_master_in_instruction : in t_wishbone_master_in; -- wishbone to memory, for instructions
    wb_master_out_instruction : out t_wishbone_master_out
  );
end entity cpu;

architecture rtl of cpu is
  signal reg_r_a : reg_addr := (others => '0');
  signal reg_r_b : reg_addr := (others => '0');
  signal reg_r_c : reg_addr := (others => '0');
  signal reg_w_a : reg_addr := (others => '0');
  signal reg_w_en : std_logic := '0';
  signal reg_w_val : word := (others => '0');

  signal reg_r_a_out : word := (others => '0');
  signal reg_r_b_out : word := (others => '0');
  signal reg_r_c_out : word := (others => '0');

  signal alu_func : alu_function := alu_add;
  signal alu_in_a : word := (others => '0');
  signal alu_in_b : word := (others => '0');

  signal alu_out : word := (others => '0');

  signal instruction : cpu_instruction := (others => '0');
  signal opcd : cpu_opcode;
  signal instruction_std : cpu_instruction_std;
  signal instruction_imm : cpu_instruction_imm;
  signal instruction_misc : cpu_instruction_misc;

  signal pc : word := x"00001000";
  signal pc_inc : word := pc; -- pc + 2
  signal pc_next_addr : word := pc; -- next value of pc, either pc+2 or a jump dest
  signal pc_fetch_addr : word := pc;
  signal instruction_read_state : instruction_cache_state := stall;
  signal reg_w_en_out : std_logic := '0';
  signal instruction_load : std_logic;

  signal wb_cyc : std_logic := '0';
  signal wb_stb : std_logic := '0';

  signal wb_ack_i : std_logic := '0';
  signal wb_rty_i : std_logic := '0';
  signal wb_stall_i : std_logic := '0';
  signal mem_data_i : word := (others => '0');

  signal mem_data_shifted : word := (others => '0'); -- rightshifted so that the desired address is at 0, since we extract word-aligned
  signal master_out_data_sel_unshifted : std_logic_vector(3 downto 0);
  signal master_out_data_adr_alignment : natural range 0 to 3 := 0;

  signal instruction_complete : boolean := false;
begin
  instruction_std.opcode <= instruction(15 downto 12);
  instruction_std.reg_operand_a <= instruction(11 downto 8);
  instruction_std.reg_operand_b <= instruction(7 downto 4);
  instruction_std.reg_c <= instruction(3 downto 0);

  instruction_imm.opcode <= instruction_std.opcode;
  instruction_imm.data <= instruction(11 downto 4);
  instruction_imm.reg_dest <= instruction_std.reg_c;

  instruction_misc.opcode <= instruction_std.opcode;
  instruction_misc.func <= instruction_std.reg_operand_a;
  instruction_misc.inb <= instruction_std.reg_operand_b;
  instruction_misc.inc  <= instruction_std.reg_c;

  opcd <= instruction_std.opcode;

  instruction_complete <=
    (wb_cyc = '1' and wb_ack_i = '1')
    or (wb_cyc = '0'
    and instruction_read_state = ready
    and opcd /= cpuop_mem);

  reg_w_en_out <= reg_w_en when instruction_complete else '0';

  pc_inc <= word( unsigned(pc) + 2 );
  pc_fetch_addr <= pc_next_addr(pc_next_addr'high downto 1) & '0' when instruction_complete else pc;
  instruction_load <= '1' when instruction_complete or instruction_read_state = stall else '0';

  master_out_data_adr_alignment <= to_integer(unsigned(wb_master_out_data.adr(1 downto 0)));

  wb_master_out_data.we <= instruction_misc.func(3);
  wb_master_out_data.dat <= word(
    shift_left(unsigned(reg_r_c_out), 8 * master_out_data_adr_alignment)
  );

  master_out_data_sel_unshifted <=
    "1111" when instruction_misc.func(1) = '1' else "0011" when instruction_misc.func(0) = '1' else "0001";
  wb_master_out_data.sel <= std_logic_vector(shift_left(unsigned(master_out_data_sel_unshifted), master_out_data_adr_alignment));

  wb_master_out_data.cyc <= wb_cyc;
  wb_master_out_data.stb <= wb_stb;
  wb_master_out_data.adr <= reg_r_b_out;
  wb_ack_i <= wb_master_in_data.ack;
  wb_rty_i <= wb_master_in_data.rty;
  wb_stall_i <= wb_master_in_data.stall;

  mem_data_shifted <= word(shift_right(unsigned(wb_master_in_data.dat), 8 * master_out_data_adr_alignment));

  mem_data_i <=
    mem_data_shifted when instruction_misc.func(1) = '1'
    else word(resize(unsigned(mem_data_shifted(halfword'high downto 0)), word'length)) when instruction_misc.func(0) = '1' and instruction_misc.func(2) = '0'
    else word(resize(unsigned(mem_data_shifted(byte'high downto 0)), word'length)) when instruction_misc.func(2) = '0'
    else word(resize(signed(mem_data_shifted(halfword'high downto 0)), word'length)) when instruction_misc.func(0) = '1' and instruction_misc.func(2) = '1'
    else word(resize(signed(mem_data_shifted(byte'high downto 0)), word'length));

  instruction_reader : entity work.instruction_cache
    port map(
      clock => clock,
      instruction_addr => pc_fetch_addr,
      instruction_val => instruction,
      instruction_load => instruction_load,
      ready_state => instruction_read_state,

      wb_master_in_instruction => wb_master_in_instruction,
      wb_master_out_instruction => wb_master_out_instruction
    );

  registers : entity work.regfile
    port map(
      clock => clock,
      reg_r_a => reg_r_a,
      reg_r_b => reg_r_b,
      reg_r_c => reg_r_c,
      reg_w_a => reg_w_a,
      reg_write_enable => reg_w_en_out,
      write_val => reg_w_val,
      reg_r_a_val => reg_r_a_out,
      reg_r_b_val => reg_r_b_out,
      reg_r_c_val => reg_r_c_out
    );

  alu : entity work.alu
    port map(
      func => alu_func,
      in_a => alu_in_a,
      in_b => alu_in_b,

      out_a => alu_out
    );

  reg_r_a <= instruction_std.reg_operand_a;
  reg_r_b <= instruction_std.reg_operand_b;
  reg_r_c <= instruction_std.reg_c;
  reg_w_a <= instruction_std.reg_c;

  instructions: process(all) is
  begin
    reg_w_en <= '0';
    reg_w_val <= (others => '0');
    alu_func <= alu_add;
    alu_in_a <= (others => '0');
    alu_in_b <= (others => '0');
    pc_next_addr <= pc_inc;

    case opcd is
    when cpuop_add
      | cpuop_sub
      | cpuop_or
      | cpuop_and
      | cpuop_xor
      | cpuop_sra =>

      reg_w_val <= alu_out;
      reg_w_en <= '1';

      alu_func <=
        alu_add when opcd = cpuop_add
        else alu_sub when opcd = cpuop_sub
        else alu_or when opcd = cpuop_or
        else alu_and when opcd = cpuop_and
        else alu_xor when opcd = cpuop_xor
        else alu_sra when opcd = cpuop_sra;

      alu_in_a <= reg_r_a_out;
      alu_in_b <= reg_r_b_out;

    when cpuop_addi | cpuop_srai =>

      reg_w_val <= alu_out;
      reg_w_en <= '1';

      alu_func <=
        alu_add when opcd = cpuop_addi
        else alu_sra when opcd = cpuop_srai;

      alu_in_a <= reg_r_c_out;
      alu_in_b <= word(resize(signed(instruction_imm.data), word'length));

    when cpuop_addsi =>
      reg_w_val <= word(shift_left(unsigned(reg_r_c_out), 8)) or word(resize(unsigned(instruction_imm.data), word'length));
      reg_w_en <= '1';

    when cpuop_li =>
      reg_w_val <= word(resize(signed(instruction_imm.data), word'length));
      reg_w_en <= '1';

    when cpuop_bge =>
      alu_func <= alu_add;

      alu_in_a <= pc_inc;
      alu_in_b <= reg_r_c_out;

      reg_w_val <= pc_inc;

      reg_w_en <= '1' when signed(reg_r_a_out) >= signed(reg_r_b_out) else '0';
      pc_next_addr <= alu_out when reg_w_en else pc_inc;

    when cpuop_bezi =>
      alu_func <= alu_add;

      alu_in_a <= pc_inc;
      alu_in_b <= word(
        shift_left(resize(signed(instruction_imm.data), word'length), 1)
      );

      reg_w_val <= pc_inc;

      reg_w_en <= '1' when reg_r_c_out = x"00000000" else '0';
      pc_next_addr <= alu_out when reg_w_en else pc_inc;

    when cpuop_mem =>
      reg_w_val <= mem_data_i;
      reg_w_en <= '1' when instruction_misc.func(3) = '0' else '0';
      -- Handled in clock edge code below

    when cpuop_jalr =>
      alu_func <= alu_add;

      alu_in_a <= reg_r_b_out;
      alu_in_b <= word(
        shift_left(resize(unsigned(instruction_misc.func), word'length), 1)
      );

      reg_w_val <= pc_inc;

      reg_w_en <= '1';
      pc_next_addr <= alu_out;

    when cpuop_bnezi =>
      alu_func <= alu_add;

      alu_in_a <= pc_inc;
      alu_in_b <= word(
        shift_left(resize(signed(instruction_imm.data), word'length), 1)
      );

      reg_w_en <= '0';
      pc_next_addr <= alu_out when reg_r_c_out /= x"00000000" else pc_inc;

    when others =>
      reg_w_en <= '0';
    end case;
  end process instructions;


  pc_write : process(clock) is
  begin
    if rising_edge(clock) then
      if wb_stb = '1' and wb_stall_i = '0' then
        wb_stb <= '0';
      end if;
      if wb_cyc = '1' then
        if wb_ack_i = '1' then
          wb_cyc <= '0';
        end if;
      elsif instruction_read_state = ready and opcd = cpuop_mem then
        wb_cyc <= '1';
        wb_stb <= '1';
      end if;

      if instruction_complete then
        pc <= pc_next_addr(pc_next_addr'high downto 1) & "0";
        end if;
    end if;
  end process;

end architecture rtl;
