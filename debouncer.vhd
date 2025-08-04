library ieee;
use ieee.std_logic_1164.all;

entity debouncer is
  port(
    clk    : in  std_logic;
    button : in  std_logic;
    result : out std_logic
  );
end entity;

architecture rtl of debouncer is
  signal sync_0, sync_1 : std_logic;
begin
  process(clk)
  begin
    if rising_edge(clk) then
      sync_0 <= button;
      sync_1 <= sync_0;
      result <= sync_1;
    end if;
  end process;
end architecture;
