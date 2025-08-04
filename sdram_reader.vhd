-- ********************************************************************
-- sdram_reader.vhd: Lectura de muestras desde SDRAM
-- Genera sample_out/sample_valid y 'done'
-- ********************************************************************
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sdram_reader is
  port(
    clk          : in  std_logic;
    reset_n      : in  std_logic;                   -- reset activo-bajo
    start        : in  std_logic;                   -- pulso para iniciar
    done         : out std_logic;                   -- pulso al terminar
    addr_out     : out unsigned(23 downto 0);       -- dirección lineal
    read_data    : in  std_logic_vector(15 downto 0);
    read_valid   : in  std_logic;
    read_en      : out std_logic;
    sample_out   : out std_logic_vector(15 downto 0);
    sample_valid : out std_logic
  );
end entity;

architecture rtl of sdram_reader is
  constant TOTAL_SAMPLES : unsigned(23 downto 0) := to_unsigned(48000*10, 24);
  type state_t is (IDLE, REQ, WAIT_READ, FINISHED);
  signal state    : state_t := IDLE;
  signal addr_cnt : unsigned(23 downto 0) := (others => '0');
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if reset_n = '0' then
        state        <= IDLE;
        addr_cnt     <= (others => '0');
        read_en      <= '0';
        done         <= '0';
        sample_valid <= '0';
      else
        case state is

          when IDLE =>
            read_en      <= '0';
            sample_valid <= '0';
            done         <= '0';
            if start = '1' then
              state    <= REQ;
              addr_cnt <= (others => '0');
            end if;

          when REQ =>
            addr_out <= addr_cnt;
            read_en  <= '1';
            state    <= WAIT_READ;

          when WAIT_READ =>
            read_en <= '0';
            if read_valid = '1' then
              sample_out   <= read_data;
              sample_valid <= '1';
              if addr_cnt = TOTAL_SAMPLES - 1 then
                state <= FINISHED;
              else
                addr_cnt <= addr_cnt + 1;
                state    <= REQ;
              end if;
            else
              sample_valid <= '0';
            end if;

          when FINISHED =>
            done  <= '1';
            state <= IDLE;

        end case;
      end if;
    end if;
  end process;
end architecture;

