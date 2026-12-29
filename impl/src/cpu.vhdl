library external_deps;
use external_deps.wishbone_pkg.t_wishbone_master_in;
use external_deps.wishbone_pkg.t_wishbone_master_out;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.types.all;
use work.alu_function.all;


entity cpu is
  port(
    clock : in std_logic;
    rst : in std_logic;

    wb_master_in_data : in t_wishbone_master_in; -- wishbone to memory, for data
    wb_master_out_data : out t_wishbone_master_out;

    wb_master_in_instruction : in t_wishbone_master_in; -- wishbone to memory, for reading instructions
    wb_master_out_instruction : out t_wishbone_master_out
  );
end entity cpu;

architecture rtl of cpu is
  signal reg_r_a : reg_addr;
  signal reg_r_b : reg_addr;
  signal reg_r_c : reg_addr;
  signal reg_w_a : reg_addr;
  signal reg_w_en : std_logic;
  signal reg_w_val : word;

  signal reg_r_a_out : word;
  signal reg_r_b_out : word;
  signal reg_r_c_out : word;

  signal alu_func : alu_function;
  signal alu_in_a : word;
  signal alu_in_b : word;

  signal alu_out : word;

  signal instruction : cpu_instruction; -- TODO assign by reading memory
  signal opcd : cpu_opcode;
  signal instruction_std : cpu_instruction_std;
  signal instruction_imm : cpu_instruction_imm;
  signal instruction_misc : cpu_instruction_misc;

  signal program_counter : word := x"00001000";

  signal wb_instruction_out_stb : std_logic;

  procedure reset is begin
    program_counter <= x"00001000";
  end procedure reset;
begin
  init_reset : process(rst) is begin
    if rising_edge(rst) then
      reset;
    end if;
  end process;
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

  wb_master_out_instruction.cyc <= clock;
  wb_master_out_instruction.sel <= "0011";
  wb_master_out_instruction.adr <= program_counter;
  wb_master_out_instruction.we <= '0';
  wb_master_out_instruction.dat <= (others => '0');
  wb_master_out_instruction.stb <= wb_instruction_out_stb;

  instruction <= wb_master_in_instruction.dat;
  ack   : std_logic;
  err   : std_logic;
  rty   : std_logic;
  stall : std_logic;

  registers : entity work.regfile
    port map(
      clock => clock,
      reg_r_a => reg_r_a,
      reg_r_b => reg_r_b,
      reg_r_c => reg_r_c,
      reg_w_a => reg_w_a,
      reg_write_enable => reg_w_en,
      write_val => reg_w_val,
      reg_r_a_val => reg_r_a_out,
      reg_r_b_val => reg_r_b_out,
      reg_r_c_val => reg_r_c_out,
      rst => rst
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

    bit_ops: if opcd = cpuop_add
      or opcd = cpuop_sub
      or opcd = cpuop_or
      or opcd = cpuop_and
      or opcd = cpuop_xor
      or opcd = cpuop_sra generate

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
    end generate;

    imm_math: if opcd = cpuop_addi
      or opcd = cpuop_srai generate

      reg_w_val <= alu_out;
      reg_w_en <= '1';

      alu_func <=
        alu_add when opcd = cpuop_addi
        else alu_sra when opcd = cpuop_srai;

      alu_in_a <= reg_r_c_out;
      alu_in_b <= word(resize(signed(instruction_imm.data), word'length));
    end generate;

    addsi: if opcd = cpuop_addsi generate
      reg_w_val <= word(shift_left(unsigned(reg_r_c_out), 8)) or word(resize(unsigned(instruction_imm.data), word'length));
      reg_w_en <= '1';
    end generate;

    li: if opcd = cpuop_li generate
      reg_w_val <= word(resize(signed(instruction_imm.data), word'length));
      reg_w_en <= '1';
    end generate;

end architecture rtl;
