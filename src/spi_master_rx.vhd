-- =============================================================================
-- Файл        : spi_master_rx.vhd
-- Робота      : ЛР3 з АПКС, SPI Master (варіант 9: протокол SPI, мова VHDL)
-- Автор       : Лінчевський І. І., група КІ-406, НУ "Львівська політехніка", 2026
--
-- Призначення : приймач SPI Master (Rx), лінія MISO.
--   Приймач не має власного автомата: момент вибірки йому підказує
--   передавач стробом sample (фронт вибірки SCK з урахуванням CPHA).
--   На кожен sample біт MISO засувається в зсувний регістр справа
--   (старший біт приходить першим). Після DATA_W біт готовий байт
--   переписується в rx_data, і на один такт видається rx_valid.
--   Строб load (новий байт прийнято до передачі) обнуляє лічильник біт,
--   тож збій одного кадру не зсуває наступні.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;

entity spi_master_rx is
  generic (
    DATA_W : positive := 8              -- розрядність слова
  );
  port (
    clk      : in  std_logic;           -- системний тактовий сигнал
    rst      : in  std_logic;           -- синхронне скидання, активний рівень '1'
    load     : in  std_logic;           -- від передавача: почався новий байт
    sample   : in  std_logic;           -- від передавача: зараз фронт вибірки
    miso     : in  std_logic;           -- лінія даних від веденого
    rx_data  : out std_logic_vector(DATA_W-1 downto 0);  -- прийнятий байт
    rx_valid : out std_logic            -- строб '1' на 1 такт: rx_data оновлено
  );
end entity spi_master_rx;

architecture rtl of spi_master_rx is
  signal sh_reg  : std_logic_vector(DATA_W-1 downto 0) := (others => '0');
                                         -- зсувний регістр MISO
  signal bit_cnt : natural range 0 to DATA_W-1 := 0;
                                         -- скільки біт уже прийнято в байті
  signal data_r  : std_logic_vector(DATA_W-1 downto 0) := (others => '0');
                                         -- вихідний регістр прийнятого байта
  signal valid_r : std_logic := '0';     -- регістр строба rx_valid
begin

  p_rx : process (clk)
    variable next_sh : std_logic_vector(DATA_W-1 downto 0);
  begin
    if rising_edge(clk) then
      valid_r <= '0';                    -- строб за замовчуванням неактивний
      if rst = '1' then
        sh_reg  <= (others => '0');
        bit_cnt <= 0;
        data_r  <= (others => '0');
      elsif load = '1' then
        bit_cnt <= 0;                    -- новий байт: лічба з нуля
      elsif sample = '1' then
        -- Засуваємо біт MISO праворуч: перший прийнятий біт стане старшим.
        next_sh := sh_reg(DATA_W-2 downto 0) & miso;
        sh_reg  <= next_sh;
        if bit_cnt = DATA_W-1 then
          data_r  <= next_sh;            -- байт зібрано повністю
          valid_r <= '1';
          bit_cnt <= 0;
        else
          bit_cnt <= bit_cnt + 1;
        end if;
      end if;
    end if;
  end process p_rx;

  rx_data  <= data_r;
  rx_valid <= valid_r;

end architecture rtl;
