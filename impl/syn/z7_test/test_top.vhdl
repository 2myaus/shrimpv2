library ieee;
use ieee.std_logic_1164.all;

entity test_top is
  port(
    sw : in std_logic_vector(1 downto 0);
    led : out std_logic_vector(3 downto 0)  );
end;

architecture test_a of test_top is
begin
  led(1 downto 0) <= sw(1 downto 0);
  led(3 downto 2) <= sw(1 downto 0);
end architecture;
