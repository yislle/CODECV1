library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity i2s_rx is
  port(
    clk       : in  std_logic;
    reset     : in  std_logic;
    bclk      : in  std_logic;
    lrclk     : in  std_logic;
    sdata     : in  std_logic;
    ready     : out std_logic;
    sample_l  : out signed(15 downto 0);
    sample_r  : out signed(15 downto 0)
  );
end entity;

architecture rtl of i2s_rx is
  signal bclk_d       : std_logic;
  signal bit_cnt      : integer range 0 to 31 := 31;
  signal current_chan : std_logic := '0';
  signal shift_reg    : signed(31 downto 0);
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        ready   <= '0';
        bit_cnt <= 31;
        shift_reg <= (others => '0');
      else
        ready <= '0';
        bclk_d <= bclk;
        if bclk_d = '0' and bclk = '1' then
          shift_reg <= shift_reg(30 downto 0) & sdata;
          if bit_cnt = 0 then
            if current_chan = '0' then
              sample_l <= signed(shift_reg(31 downto 16));
            else
              sample_r <= signed(shift_reg(31 downto 16));
              ready <= '1';
            end if;
            current_chan <= not current_chan;
            bit_cnt <= 31;
          else
            bit_cnt <= bit_cnt - 1;
          end if;
        end if;
      end if;
    end if;
  end process;
end architecture;

