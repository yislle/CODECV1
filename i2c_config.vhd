library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity i2c_config is
  port(
    clk       : in  std_logic;
    reset     : in  std_logic;
    i2c_sclk  : out std_logic;
    i2c_sdat  : inout std_logic;
    done      : out std_logic
  );
end entity;

architecture rtl of i2c_config is
  type state_t is (IDLE, SEND, WAIT_ACK, DONE_STATE);
  signal state     : state_t := IDLE;
  signal bit_cnt   : integer range 0 to 7 := 7;
  signal clk_cnt   : integer range 0 to 7 := 0;
  signal sda_out   : std_logic := '1';
  signal sda_oe    : std_logic := '0';
  signal sclk_internal : std_logic := '1';  -- señal interna para manejar SCL
  constant REG_ADDR : std_logic_vector(7 downto 0) := x"1A";
  constant REG_DATA : std_logic_vector(7 downto 0) := x"00";
begin
  i2c_sclk <= sclk_internal; -- asignación a la salida
  i2c_sdat <= '0' when sda_oe='1' else 'Z';

  process(clk, reset)
  begin
    if reset='1' then
      state   <= IDLE;
      done    <= '0';
      sda_oe  <= '0';
      sclk_internal <= '1';
    elsif rising_edge(clk) then
      case state is
        when IDLE =>
          state <= SEND;
          bit_cnt<=7;
          done  <= '0';
        when SEND =>
          sclk_internal <= not sclk_internal;  -- uso de señal interna
          if clk_cnt=7 then
            clk_cnt<=0;
            if bit_cnt=0 then state<=WAIT_ACK; else bit_cnt<=bit_cnt-1; end if;
          else
            clk_cnt<=clk_cnt+1;
          end if;
        when WAIT_ACK =>
          state<=DONE_STATE;
        when DONE_STATE =>
          done<= '1';
      end case;
    end if;
  end process;
end architecture;
