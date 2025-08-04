library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity i2s_tx is
  port(
    clk         : in  std_logic;
    reset       : in  std_logic;
    bclk        : in  std_logic;
    lrclk       : in  std_logic;
    sample_l    : in  signed(15 downto 0);
    sample_r    : in  signed(15 downto 0);
    sample_valid: in  std_logic;
    sdout       : out std_logic
  );
end entity;

architecture rtl of i2s_tx is
  signal bclk_d    : std_logic;
  signal bit_cnt   : integer range 0 to 31 := 31;
  signal shift_reg : signed(31 downto 0);
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        sdout   <= '0';
        bit_cnt <= 31;
      else
        bclk_d <= bclk;
        if lrclk /= bclk_d then
          bit_cnt <= 31;
          if sample_valid = '1' then
            shift_reg <= sample_l & sample_r;
          end if;
        elsif bclk_d = '1' and bclk = '0' then
          sdout <= std_logic(shift_reg(bit_cnt));
          if bit_cnt > 0 then
            bit_cnt <= bit_cnt - 1;
          end if;
        end if;
      end if;
    end if;
  end process;
end architecture;
