-- =============================================================================
-- Файл        : spi_master.vhd
-- Робота      : ЛР3 з АПКС, SPI Master (варіант 9: протокол SPI, мова VHDL)
-- Автор       : Лінчевський І. І., група КІ-406, НУ "Львівська політехніка", 2026
--
-- Призначення : верхній рівень SPI Master. З'єднує передавач (spi_master_tx:
--   автомат, генератор SCK, SS, MOSI) і приймач (spi_master_rx: MISO).
--   Саме цей модуль синтезується для ПЛІС.
--
-- Використання:
--   1. Виставити cpol, cpha (режим 0..3) щонайменше за 1 такт до старту.
--   2. Коли ready = '1', подати tx_data, tx_last і строб tx_start на 1 такт.
--   3. Через 2*DATA_W півперіодів SCK приходить rx_valid з байтом rx_data
--      від веденого, а після витримки T_h строб done.
--   4. tx_last = '0' лишає SS активним для пакетного обміну кількома байтами.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;

entity spi_master is
  generic (
    CLK_DIV : positive := 4;            -- тактів clk на півперіод SCK:
                                        -- f_SCK = f_clk / (2 * CLK_DIV)
    DATA_W  : positive := 8             -- розрядність слова, не менше 2
  );
  port (
    -- Системні сигнали
    clk      : in  std_logic;           -- системний тактовий сигнал
    rst      : in  std_logic;           -- синхронне скидання, активний '1'
    -- Режим SPI
    cpol     : in  std_logic;           -- полярність SCK у спокої
    cpha     : in  std_logic;           -- фаза вибірки даних
    -- Передача (бік користувача)
    tx_start : in  std_logic;           -- строб старту передачі байта
    tx_data  : in  std_logic_vector(DATA_W-1 downto 0);  -- байт для MOSI
    tx_last  : in  std_logic;           -- '1': після байта зняти SS
    ready    : out std_logic;           -- '1': готовий прийняти tx_start
    done     : out std_logic;           -- строб: байт передано
    -- Прийом (бік користувача)
    rx_data  : out std_logic_vector(DATA_W-1 downto 0);  -- байт з MISO
    rx_valid : out std_logic;           -- строб: rx_data оновлено
    -- Шина SPI
    sck      : out std_logic;           -- тактовий сигнал шини
    mosi     : out std_logic;           -- дані до веденого
    miso     : in  std_logic;           -- дані від веденого
    ss_n     : out std_logic            -- вибір веденого, активний '0'
  );
end entity spi_master;

architecture rtl of spi_master is
  signal load   : std_logic;            -- передавач прийняв новий байт
  signal sample : std_logic;            -- фронт вибірки MISO
begin

  -- Передавач: автомат кадру, генератор SCK, SS, MOSI
  u_tx : entity work.spi_master_tx
    generic map (CLK_DIV => CLK_DIV, DATA_W => DATA_W)
    port map (
      clk => clk, rst => rst, cpol => cpol, cpha => cpha,
      tx_start => tx_start, tx_data => tx_data, tx_last => tx_last,
      ready => ready, done => done, load => load, sample => sample,
      sck => sck, mosi => mosi, ss_n => ss_n
    );

  -- Приймач: зсувний регістр MISO
  u_rx : entity work.spi_master_rx
    generic map (DATA_W => DATA_W)
    port map (
      clk => clk, rst => rst, load => load, sample => sample,
      miso => miso, rx_data => rx_data, rx_valid => rx_valid
    );

end architecture rtl;
