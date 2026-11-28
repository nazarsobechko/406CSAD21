--------------------------------------------------------------------------------
-- SPI Master (Mode 0: CPOL = 0, CPHA = 0), MSB first, full duplex
--
-- Mode 0 означає:
--   * SCLK у спокої = '0'
--   * дані читаються (семплюються) по ПЕРЕДНЬОМУ фронту SCLK (0 -> 1)
--   * дані змінюються по ЗАДНЬОМУ фронту SCLK (1 -> 0)
--
-- Модуль одночасно передає (MOSI, "Tx") і приймає (MISO, "Rx") DATA_WIDTH біт.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity spi_master is
  generic (
    CLK_DIV    : positive := 4;  -- скільки тактів clk триває пів-періоду SCLK
                                 -- f_sclk = f_clk / (2 * CLK_DIV)
    DATA_WIDTH : positive := 8   -- розрядність слова
  );
  port (
    clk      : in  std_logic;                                  -- системний такт
    reset    : in  std_logic;                                  -- синхронний скидання, '1' = активний
    start    : in  std_logic;                                  -- імпульс '1' на 1 такт = почати обмін
    data_in  : in  std_logic_vector(DATA_WIDTH-1 downto 0);    -- слово для передачі (Tx)
    miso     : in  std_logic;                                  -- лінія від slave
    sclk     : out std_logic;                                  -- тактовий сигнал SPI
    mosi     : out std_logic;                                  -- лінія до slave
    ss_n     : out std_logic;                                  -- вибір slave, активний '0'
    data_out : out std_logic_vector(DATA_WIDTH-1 downto 0);    -- прийняте слово (Rx)
    busy     : out std_logic;                                  -- '1' поки йде обмін
    done     : out std_logic                                   -- імпульс '1' на 1 такт, коли обмін завершено
  );
end entity spi_master;

architecture rtl of spi_master is

  -- Стани автомата (FSM)
  type state_t is (IDLE, TRANSFER, FINISH);
  signal state : state_t := IDLE;

  signal clk_cnt  : integer range 0 to CLK_DIV-1 := 0;   -- лічильник дільника частоти
  signal bit_cnt  : integer range 0 to DATA_WIDTH := 0;  -- скільки біт уже передано
  signal tx_shift : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0'); -- зсувний регістр Tx
  signal rx_shift : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0'); -- зсувний регістр Rx

  -- Внутрішні регістри для вихідних портів
  signal sclk_r : std_logic := '0';
  signal mosi_r : std_logic := '0';
  signal ss_r   : std_logic := '1';
  signal busy_r : std_logic := '0';

begin

  sclk <= sclk_r;
  mosi <= mosi_r;
  ss_n <= ss_r;
  busy <= busy_r;

  process (clk)
  begin
    if rising_edge(clk) then
      done <= '0';  -- done за замовчуванням '0', піднімається лише у FINISH

      if reset = '1' then
        state    <= IDLE;
        clk_cnt  <= 0;
        bit_cnt  <= 0;
        sclk_r   <= '0';
        mosi_r   <= '0';
        ss_r     <= '1';
        busy_r   <= '0';
        tx_shift <= (others => '0');
        rx_shift <= (others => '0');
        data_out <= (others => '0');
      else
        case state is

          ------------------------------------------------------------------
          -- IDLE: чекаємо команду start
          ------------------------------------------------------------------
          when IDLE =>
            sclk_r <= '0';
            ss_r   <= '1';
            busy_r <= '0';
            if start = '1' then
              tx_shift <= data_in;                    -- фіксуємо слово для передачі
              mosi_r   <= data_in(DATA_WIDTH-1);      -- виставляємо старший біт до першого фронту
              ss_r     <= '0';                        -- вибираємо slave
              busy_r   <= '1';
              bit_cnt  <= 0;
              clk_cnt  <= 0;
              state    <= TRANSFER;
            end if;

          ------------------------------------------------------------------
          -- TRANSFER: генеруємо SCLK, зсуваємо біти
          ------------------------------------------------------------------
          when TRANSFER =>
            if clk_cnt = CLK_DIV-1 then
              clk_cnt <= 0;
              if sclk_r = '0' then
                -- ПЕРЕДНІЙ фронт: читаємо MISO у регістр прийому
                sclk_r   <= '1';
                rx_shift <= rx_shift(DATA_WIDTH-2 downto 0) & miso;
              else
                -- ЗАДНІЙ фронт: зсуваємо Tx, виставляємо наступний біт на MOSI
                sclk_r  <= '0';
                bit_cnt <= bit_cnt + 1;
                if bit_cnt = DATA_WIDTH-1 then
                  state <= FINISH;                    -- усі біти передано
                else
                  tx_shift <= tx_shift(DATA_WIDTH-2 downto 0) & '0';
                  mosi_r   <= tx_shift(DATA_WIDTH-2);
                end if;
              end if;
            else
              clk_cnt <= clk_cnt + 1;
            end if;

          ------------------------------------------------------------------
          -- FINISH: знімаємо SS, віддаємо результат, сигналізуємо done
          ------------------------------------------------------------------
          when FINISH =>
            ss_r     <= '1';
            busy_r   <= '0';
            mosi_r   <= '0';
            data_out <= rx_shift;
            done     <= '1';
            state    <= IDLE;

        end case;
      end if;
    end if;
  end process;

end architecture rtl;
