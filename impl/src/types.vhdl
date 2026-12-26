library ieee;
use ieee.std_logic_1164.all;

--! datatypes used in the CPU

package types is
  subtype word is std_logic_vector(31 downto 0);
  subtype halfword is std_logic_vector(15 downto 0);
  subtype byte is std_logic_vector(7 downto 0);
  subtype nibble is std_logic_vector(3 downto 0);
  
  /*!
    a 4-bit address for a CPU register
  */
  subtype reg_addr is nibble;

  constant REGADDR_ONE : reg_addr := "1111";

  /*! 
    @brief 4-bit opcode for CPU instructions
  */
  subtype cpu_opcode is nibble;

  constant CPUOP_AND : cpu_opcode := "0000";
  constant CPUOP_OR : cpu_opcode := "0001";
  constant CPUOP_XOR : cpu_opcode := "0010";
  constant CPUOP_ADD : cpu_opcode := "0011";
  constant CPUOP_ADDI : cpu_opcode := "0100";
  constant CPUOP_SUB : cpu_opcode := "0101";
  constant CPUOP_BGE : cpu_opcode := "0110";
  constant CPUOP_BEZI : cpu_opcode := "0111";
  constant CPUOP_SRA : cpu_opcode := "1000";
  constant CPUOP_SRAI : cpu_opcode := "1001";
  constant CPUOP_MEM : cpu_opcode := "1010";
  constant CPUOP_ADDSI : cpu_opcode := "1011";
  constant CPUOP_JALR : cpu_opcode := "1100";
  constant CPUOP_LI : cpu_opcode := "1101";
  constant CPUOP_BNEZI : cpu_opcode := "1110";
  constant CPUOP_LOAD_IMM : cpu_opcode := "1111";

  subtype cpu_instruction is std_logic_vector(15 downto 0);

  type cpu_instruction_std is record
    opcode : cpu_opcode;
    reg_operand_a : reg_addr;
    reg_operand_b : reg_addr;
    reg_c: reg_addr;
  end record;

  type cpu_instruction_imm is record
    opcode : cpu_opcode;
    data : byte;
    reg_dest : reg_addr;
  end record;

  type cpu_instruction_misc is record
    opcode : cpu_opcode;
    func : nibble;
    inB : nibble;
    inC : nibble;
  end record;

end package;
