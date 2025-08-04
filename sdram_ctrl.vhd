-- ********************************************************************
-- sdram_ctrl.vhd: Controlador físico de SDRAM IS42S16400
-- ********************************************************************
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sdram_ctrl is
  port(
    clk        : in  std_logic;
    reset      : in  std_logic;                       -- reset activo alto
    -- Señales abstractas de acceso
    write_en   : in  std_logic;                       -- inicia ciclo de escritura
    write_data : in  std_logic_vector(15 downto 0);
    read_en    : in  std_logic;                       -- inicia ciclo de lectura
    read_data  : out std_logic_vector(15 downto 0);
    read_valid : out std_logic;                       -- indica dato válido
    -- Interfaz física SDRAM
    DRAM_DQ    : inout std_logic_vector(15 downto 0);
    DRAM_ADDR  : out   std_logic_vector(12 downto 0);
    DRAM_BA    : out   std_logic_vector(1 downto 0);
    DRAM_CS_N  : out   std_logic;
    DRAM_RAS_N : out   std_logic;
    DRAM_CAS_N : out   std_logic;
    DRAM_WE_N  : out   std_logic;
    DRAM_CLK   : out   std_logic;
    DRAM_CKE   : out   std_logic;
    DRAM_LDQM  : out   std_logic;
    DRAM_UDQM  : out   std_logic
  );
end entity;

architecture rtl of sdram_ctrl is
  -- Temporizaciones (ciclos @50MHz)
  constant tRP    : integer := 2;
  constant tRFC   : integer := 3;
  constant tRCD   : integer := 2;
  constant CL     : integer := 2;

  -- FSM de control
  type state_t is (
    INIT, INIT_WAIT,
    PRECHARGE, PRE_WAIT,
    AUTO_REF1, AR1_WAIT,
    AUTO_REF2, AR2_WAIT,
    LOAD_MODE, MRS_WAIT,
    IDLE,
    ACTIVE_WRITE, AW_WAIT,
    WRITE, WR_WAIT,
    ACTIVE_READ, AR_WAIT,
    READ, RD_WAIT
  );
  signal state    : state_t := INIT;
  signal timer    : integer range 0 to 200 := 0;

  -- Dirección de acceso (24 bits)
  signal addr_in  : unsigned(23 downto 0) := (others => '0');

  -- División fila/columna
  signal addr_row : std_logic_vector(11 downto 0);
  signal addr_col : std_logic_vector(7 downto 0);

  -- Señales de comando
  signal cs_n, ras_n, cas_n, we_n : std_logic;
  signal ba        : std_logic_vector(1 downto 0);
  signal addr_bus  : std_logic_vector(12 downto 0);

  -- Datos bidireccional
  signal dq_out    : std_logic_vector(15 downto 0);
  signal dq_oe     : std_logic := '0';

  -- Buffer de lectura
  signal read_buf  : std_logic_vector(15 downto 0);
begin
  -- Mapeo físico
  DRAM_CS_N  <= cs_n;
  DRAM_RAS_N <= ras_n;
  DRAM_CAS_N <= cas_n;
  DRAM_WE_N  <= we_n;
  DRAM_BA    <= ba;
  DRAM_ADDR  <= addr_bus;
  DRAM_CLK   <= clk;
  DRAM_CKE   <= '1';
  DRAM_LDQM  <= '0';
  DRAM_UDQM  <= '0';
  DRAM_DQ    <= dq_out when dq_oe = '1' else (others => 'Z');

  -- Salida de lectura
  read_data  <= read_buf;
  read_valid <= '1' when state = RD_WAIT and timer = CL else '0';

  -- Fila/columna
  addr_row <= std_logic_vector(addr_in(23 downto 12));
  addr_col <= std_logic_vector(addr_in(11 downto 4));

  process(clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        state    <= INIT;
        timer    <= 0;
        cs_n     <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
        dq_oe    <= '0';
      else
        case state is

          when INIT =>
            cs_n  <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            timer <= 0;
            state <= INIT_WAIT;

          when INIT_WAIT =>
            timer <= timer + 1;
            if timer = 200 then
              state <= PRECHARGE;
            end if;

          when PRECHARGE =>
            cs_n    <= '0'; ras_n <= '0'; cas_n <= '1'; we_n <= '0';
            addr_bus(10) <= '1';
            timer   <= 0;
            state   <= PRE_WAIT;

          when PRE_WAIT =>
            timer <= timer + 1;
            cs_n  <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            if timer = tRP then
              state <= AUTO_REF1;
            end if;

          when AUTO_REF1 =>
            cs_n    <= '0'; ras_n <= '0'; cas_n <= '0'; we_n <= '1';
            timer   <= 0;
            state   <= AR1_WAIT;

          when AR1_WAIT =>
            timer <= timer + 1;
            cs_n  <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            if timer = tRFC then
              state <= AUTO_REF2;
            end if;

          when AUTO_REF2 =>
            cs_n    <= '0'; ras_n <= '0'; cas_n <= '0'; we_n <= '1';
            timer   <= 0;
            state   <= AR2_WAIT;

          when AR2_WAIT =>
            timer <= timer + 1;
            cs_n  <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            if timer = tRFC then
              state <= LOAD_MODE;
            end if;

          when LOAD_MODE =>
            cs_n    <= '0'; ras_n <= '0'; cas_n <= '0'; we_n <= '0';
            ba      <= "00";
            addr_bus<= "0001000100000";  -- 13-bit MRS: burst=1, seq, CAS=2
            timer   <= 0;
            state   <= MRS_WAIT;

          when MRS_WAIT =>
            timer <= timer + 1;
            cs_n  <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            if timer = 1 then
              state <= IDLE;
            end if;

          when IDLE =>
            cs_n   <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            dq_oe  <= '0';
            if write_en = '1' then
              addr_in <= addr_in + 1;
              state   <= ACTIVE_WRITE;
            elsif read_en = '1' then
              addr_in <= addr_in + 1;
              state   <= ACTIVE_READ;
            end if;

          when ACTIVE_WRITE =>
            cs_n    <= '0'; ras_n <= '0'; cas_n <= '1'; we_n <= '1';
            ba      <= "00";
            addr_bus<= addr_row & '0';           -- 13-bit fila+0
            timer   <= 0;
            state   <= AW_WAIT;

          when AW_WAIT =>
            timer <= timer + 1;
            cs_n  <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            if timer = tRCD then
              state <= WRITE;
            end if;

          when WRITE =>
            cs_n    <= '0'; ras_n <= '1'; cas_n <= '0'; we_n <= '0';
            ba      <= "00";
            addr_bus<= "00000" & addr_col;       -- 13-bit 5’0’ + columna
            dq_out  <= write_data;
            dq_oe   <= '1';
            timer   <= 0;
            state   <= WR_WAIT;

          when WR_WAIT =>
            timer <= timer + 1;
            cs_n  <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            dq_oe <= '0';
            if timer = 1 then
              state <= IDLE;
            end if;

          when ACTIVE_READ =>
            cs_n    <= '0'; ras_n <= '0'; cas_n <= '1'; we_n <= '1';
            ba      <= "00";
            addr_bus<= addr_row & '0';           -- fila+0
            timer   <= 0;
            state   <= AR_WAIT;

          when AR_WAIT =>
            timer <= timer + 1;
            cs_n  <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            if timer = tRCD then
              state <= READ;
            end if;

          when READ =>
            cs_n    <= '0'; ras_n <= '1'; cas_n <= '0'; we_n <= '1';
            ba      <= "00";
            addr_bus<= "00000" & addr_col;       -- 5’0’ + col
            dq_oe   <= '0';
            timer   <= 0;
            state   <= RD_WAIT;

          when RD_WAIT =>
            timer <= timer + 1;
            cs_n  <= '0'; ras_n <= '1'; cas_n <= '1'; we_n <= '1';
            if timer = CL then
              read_buf <= DRAM_DQ;
              state     <= IDLE;
            end if;

          when others =>
            state <= IDLE;

        end case;
      end if;
    end if;
  end process;
end architecture;