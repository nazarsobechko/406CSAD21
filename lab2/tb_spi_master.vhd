--------------------------------------------------------------------------------
-- Testbench для spi_master (Mode 0)
--  * генерує clk і reset
--  * подає тестові дані на Tx (data_in + start)
--  * містить просту модель slave-пристрою (приймає по MOSI, віддає по MISO)
--  * перевіряє, що Master коректно передав і прийняв слово
-- Потребує VHDL-2008:  ghdl -a --std=08 ...
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use std.env.finish;

entity tb_spi_master is
end entity tb_spi_master;

architecture sim of tb_spi_master is

  constant CLK_PERIOD : time := 10 ns;                         -- 100 МГц
  constant SLAVE_DATA : std_logic_vector(7 downto 0) := x"3C"; -- що slave відправляє master-у

  signal clk      : std_logic := '0';
  signal reset    : std_logic := '1';
  signal start    : std_logic := '0';
  signal data_in  : std_logic_vector(7 downto 0) := (others => '0');
  signal miso     : std_logic := '0';
  signal sclk     : std_logic;
  signal mosi     : std_logic;
  signal ss_n     : std_logic;
  signal data_out : std_logic_vector(7 downto 0);
  signal busy     : std_logic;
  signal done     : std_logic;

  -- Регістри моделі slave
  signal s_tx : std_logic_vector(7 downto 0) := (others => '0');
  signal s_rx : std_logic_vector(7 downto 0) := (others => '0');

begin

  -- Перевіряємий модуль (DUT)
  dut : entity work.spi_master
    generic map (CLK_DIV => 4, DATA_WIDTH => 8)
    port map (
      clk => clk, reset => reset, start => start, data_in => data_in,
      miso => miso, sclk => sclk, mosi => mosi, ss_n => ss_n,
      data_out => data_out, busy => busy, done => done
    );

  -- Генератор тактового сигналу
  clk <= not clk after CLK_PERIOD / 2;

  -- Модель SPI slave (Mode 0)
  slave : process (ss_n, sclk)
  begin
    if ss_n = '1' then
      -- slave не вибраний: готуємо дані до наступного обміну
      s_tx <= SLAVE_DATA;
      miso <= SLAVE_DATA(7);
    else
      if rising_edge(sclk) then
        s_rx <= s_rx(6 downto 0) & mosi;       -- читаємо MOSI по передньому фронту
      elsif falling_edge(sclk) then
        miso <= s_tx(6);                       -- виставляємо наступний біт по задньому
        s_tx <= s_tx(6 downto 0) & '0';
      end if;
    end if;
  end process slave;

  -- Сценарій тесту
  stim : process

    procedure do_transfer (constant tx : in std_logic_vector(7 downto 0)) is
    begin
      wait until rising_edge(clk);
      data_in <= tx;
      start   <= '1';                          -- імпульс start на 1 такт
      wait until rising_edge(clk);
      start   <= '0';
      wait until done = '1';                   -- чекаємо завершення обміну

      assert data_out = SLAVE_DATA
        report "FAIL: Master received wrong data (Rx)"
        severity error;
      assert s_rx = tx
        report "FAIL: Slave received wrong data (Tx)"
        severity error;

      report "OK: sent 0x" & to_hstring(tx) &
             ", received 0x" & to_hstring(data_out);
      wait for 5 * CLK_PERIOD;
    end procedure;

  begin
    -- Скидання
    reset <= '1';
    wait for 5 * CLK_PERIOD;
    reset <= '0';
    wait for 5 * CLK_PERIOD;

    -- Кілька обмінів з різними даними
    do_transfer(x"A5");
    do_transfer(x"5A");
    do_transfer(x"FF");
    do_transfer(x"00");

    report "TEST FINISHED" severity note;
    finish;
  end process stim;

end architecture sim;
