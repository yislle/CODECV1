-- ********************************************************************
-- sdram_writer.vhd: Escritura de muestras en SDRAM
-- Graba 48000×10 muestras, luego genera 'done'
-- ********************************************************************
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sdram_writer is
  port(
    clk          : in  std_logic;
    reset_n      : in  std_logic;                 -- reset activo-bajo
    start        : in  std_logic;                 -- pulso para iniciar
    done         : out std_logic;                 -- pulso al terminar
    sample_in    : in  std_logic_vector(15 downto 0);
    sample_valid : in  std_logic;                 -- indica muestra válida
    addr_out     : out unsigned(23 downto 0);
    write_data   : out std_logic_vector(15 downto 0);
    write_en     : out std_logic
  );
end entity;

architecture rtl of sdram_writer is
  constant TOTAL_SAMPLES : unsigned(23 downto 0) := to_unsigned(48000*10, 24);
  type state_t is (IDLE, WRITE, FINISHED);
  signal state    : state_t := IDLE;
  signal addr_cnt : unsigned(23 downto 0) := (others => '0');
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if reset_n = '0' then
        state     <= IDLE;
        addr_cnt  <= (others => '0');
        write_en  <= '0';
        done      <= '0';
      else
        case state is
          when IDLE =>
            write_en <= '0';
            done     <= '0';
            if start = '1' then
              state    <= WRITE;
              addr_cnt <= (others => '0');
            end if;

          when WRITE =>
            if sample_valid = '1' then
              write_en   <= '1';
              write_data <= sample_in;
              addr_out   <= addr_cnt;
              if addr_cnt = TOTAL_SAMPLES - 1 then
                state <= FINISHED;
              else
                addr_cnt <= addr_cnt + 1;
              end if;
            else
              write_en <= '0';
            end if;

          when FINISHED =>
            write_en <= '0';
            done     <= '1';
            state    <= IDLE;
        end case;
      end if;
    end if;
  end process;
end architecture;

