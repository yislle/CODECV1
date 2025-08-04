-- ********************************************************************
-- top.vhd: Integración grabación/reproducción audio en DE1
-- Versión final corregida con handshakes y latches
-- ********************************************************************
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity top is
  port(
    CLOCK_50    : in  std_logic;
    RESET_N     : in  std_logic;                     -- activo-bajo
    KEY         : in  std_logic_vector(3 downto 0);
    LEDG        : out std_logic_vector(7 downto 0);
    LEDR        : out std_logic_vector(9 downto 0);
    -- SDRAM Interface
    DRAM_ADDR   : out std_logic_vector(12 downto 0);
    DRAM_BA     : out std_logic_vector(1 downto 0);
    DRAM_CAS_N  : out std_logic;
    DRAM_CKE    : out std_logic;
    DRAM_CLK    : out std_logic;
    DRAM_CS_N   : out std_logic;
    DRAM_DQ     : inout std_logic_vector(15 downto 0);
    DRAM_LDQM   : out std_logic;
    DRAM_RAS_N  : out std_logic;
    DRAM_UDQM   : out std_logic;
    DRAM_WE_N   : out std_logic;
    -- Audio Interface
    AUD_BCLK    : in  std_logic;
    AUD_ADCLRCK : in  std_logic;
    AUD_DACLRCK : in  std_logic;
    AUD_ADCDAT  : in  std_logic;
    AUD_DACDAT  : out std_logic;
    AUD_XCK     : out std_logic;
    -- I2C for WM8731
    I2C_SCLK    : out std_logic;
    I2C_SDAT    : inout std_logic
  );
end entity;

architecture rtl of top is
  alias rst_n_i : std_logic is RESET_N;

  -- System signals
  signal clk            : std_logic := '0';
  signal key0_pressed   : std_logic;
  signal key1_pressed   : std_logic;

  -- I2C / I2S
  signal i2c_done       : std_logic;
  signal sample_valid   : std_logic;
  signal sample_l       : signed(15 downto 0);
  signal sample_r       : signed(15 downto 0);

  -- SDRAM writer/reader handshakes
  signal writer_done_i  : std_logic;
  signal reader_done_i  : std_logic;

  signal rec_done_i     : std_logic;
  signal play_done_i    : std_logic;

  signal start_rec      : std_logic := '0';
  signal start_play     : std_logic := '0';

  -- FSM and LED blink
  type state_t is (IDLE, RECORDING, REC_DONE, PLAYING);
  signal state          : state_t := IDLE;
  signal led_blink      : std_logic := '0';

  -- SDRAM control
  signal sdram_addr     : unsigned(23 downto 0);
  signal sdram_wr_en    : std_logic;
  signal sdram_wr_data  : std_logic_vector(15 downto 0);
  signal sdram_rd_en    : std_logic;
  signal sdram_rd_data  : std_logic_vector(15 downto 0);
  signal sdram_rd_val   : std_logic;

  -- Reader → TX
  signal sdram_data_rd    : std_logic_vector(15 downto 0);
  signal sdram_data_valid : std_logic;

  -- Data for TX
  signal data_tx        : signed(15 downto 0);

begin
  -- Clock routing
  clk     <= CLOCK_50;
  AUD_XCK <= clk;

  -- Single-driver LED assignments
  LEDG <= (7 downto 1 => '0', 0 => led_blink);
  LEDR <= (9 downto 1 => '0', 0 => rec_done_i);

  -- Debounce keys
  debouncer_key0: entity work.debouncer
    port map(clk    => clk,
             button => not KEY(0),
             result => key0_pressed);

  debouncer_key1: entity work.debouncer
    port map(clk    => clk,
             button => not KEY(1),
             result => key1_pressed);

  -- Main FSM with handshake generation
  process(clk, rst_n_i)
  begin
    if rst_n_i = '0' then
      start_rec   <= '0';
      start_play  <= '0';
      led_blink   <= '0';
      state       <= IDLE;
    elsif rising_edge(clk) then
      -- start_rec handshake: assert in IDLE, deassert on writer_done_i
      if state = IDLE and i2c_done = '1' and key0_pressed = '1' then
        start_rec <= '1';
      elsif writer_done_i = '1' then
        start_rec <= '0';
      end if;

      -- start_play handshake: assert in REC_DONE, deassert on reader_done_i
      if state = REC_DONE and key1_pressed = '1' then
        start_play <= '1';
      elsif reader_done_i = '1' then
        start_play <= '0';
      end if;

      -- FSM transitions
      case state is
        when IDLE =>
          led_blink <= '0';
          if start_rec = '1' then
            state <= RECORDING;
          end if;

        when RECORDING =>
          led_blink <= not led_blink;
          if writer_done_i = '1' then
            state <= REC_DONE;
          end if;

        when REC_DONE =>
          -- rec_done_i is latched below
          if start_play = '1' then
            state <= PLAYING;
          elsif start_rec = '1' then
            -- start new recording
            state <= RECORDING;
          end if;

        when PLAYING =>
          if reader_done_i = '1' then
            state <= IDLE;
          end if;

        when others =>
          state <= IDLE;
      end case;
    end if;
  end process;

  -- Latch writer_done_i → rec_done_i
  process(clk, rst_n_i)
  begin
    if rst_n_i = '0' then
      rec_done_i <= '0';
    elsif rising_edge(clk) then
      if writer_done_i = '1' then
        rec_done_i <= '1';
      elsif start_rec = '1' and state = RECORDING then
        rec_done_i <= '0';
      end if;
    end if;
  end process;

  -- Latch reader_done_i → play_done_i
  process(clk, rst_n_i)
  begin
    if rst_n_i = '0' then
      play_done_i <= '0';
    elsif rising_edge(clk) then
      if reader_done_i = '1' then
        play_done_i <= '1';
      elsif start_play = '1' and state = PLAYING then
        play_done_i <= '0';
      end if;
    end if;
  end process;

  -- Default TX data
  data_tx <= signed(sdram_data_rd) when sdram_data_valid = '1' else (others => '0');

  -- I2C configuration
  i2c_config_inst: entity work.i2c_config
    port map(clk     => clk,
             reset   => not rst_n_i,
             i2c_sclk=> I2C_SCLK,
             i2c_sdat=> I2C_SDAT,
             done    => i2c_done);

  -- I2S receiver
  i2s_rx_inst: entity work.i2s_rx
    port map(clk       => clk,
             reset     => not rst_n_i,
             bclk      => AUD_BCLK,
             lrclk     => AUD_ADCLRCK,
             sdata     => AUD_ADCDAT,
             ready     => sample_valid,
             sample_l  => sample_l,
             sample_r  => sample_r);

  -- SDRAM writer
  sdram_writer_inst: entity work.sdram_writer
    port map(clk          => clk,
             reset_n      => rst_n_i,
             start        => start_rec,
             done         => writer_done_i,
             sample_in    => std_logic_vector(sample_l),
             sample_valid => sample_valid,
             addr_out     => sdram_addr,
             write_data   => sdram_wr_data,
             write_en     => sdram_wr_en);

  -- SDRAM controller
  sdram_ctrl_inst: entity work.sdram_ctrl
    port map(clk        => clk,
             reset      => not rst_n_i,
             write_en   => sdram_wr_en,
             write_data => sdram_wr_data,
             read_en    => sdram_rd_en,
             read_data  => sdram_rd_data,
             read_valid => sdram_rd_val,
             DRAM_DQ    => DRAM_DQ,
             DRAM_ADDR  => DRAM_ADDR,
             DRAM_BA    => DRAM_BA,
             DRAM_CS_N  => DRAM_CS_N,
             DRAM_RAS_N => DRAM_RAS_N,
             DRAM_CAS_N => DRAM_CAS_N,
             DRAM_WE_N  => DRAM_WE_N,
             DRAM_CLK   => DRAM_CLK,
             DRAM_CKE   => DRAM_CKE,
             DRAM_LDQM  => DRAM_LDQM,
             DRAM_UDQM  => DRAM_UDQM);

  -- SDRAM reader
  sdram_reader_inst: entity work.sdram_reader
    port map(clk          => clk,
             reset_n      => rst_n_i,
             start        => start_play,
             done         => reader_done_i,
             addr_out     => sdram_addr,
             read_data    => sdram_rd_data,
             read_valid   => sdram_rd_val,
             read_en      => sdram_rd_en,
             sample_out   => sdram_data_rd,
             sample_valid => sdram_data_valid);

  -- I2S transmitter
  i2s_tx_inst: entity work.i2s_tx
    port map(clk         => clk,
             reset       => not rst_n_i,
             bclk        => AUD_BCLK,
             lrclk       => AUD_DACLRCK,
             sample_l    => data_tx,
             sample_r    => data_tx,
             sample_valid=> sdram_data_valid,
             sdout       => AUD_DACDAT);

end architecture;
