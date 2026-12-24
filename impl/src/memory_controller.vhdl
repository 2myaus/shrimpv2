library ieee;
use ieee.std_logic_1164.all;

use work.wishbone_pkg.all;

entity mem_controller is
  port(
    wb_s_i: t_wishbone_slave_in;
    wb_s_o: t_wishbone_slave_out
  );
end entity;
