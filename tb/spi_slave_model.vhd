-- =============================================================================
-- Файл        : spi_slave_model.vhd
-- Робота      : ЛР3 з АПКС, SPI Master (варіант 9: протокол SPI, мова VHDL)
-- Автор       : Лінчевський І. І., група КІ-406, НУ "Львівська політехніка", 2026
--
-- Призначення : поведінкова модель веденого SPI Slave (лише для симуляції).
--   * Працює в режимі, заданому входами cpol і cpha (може навмисно не
--     збігатися з режимом ведучого: так тестбенч перевіряє сам себе).
--   * Приймає байти з MOSI на фронтах вибірки і віддає їх тестбенчу.
--   * Відповідає по MISO своїми байтами slave_byte(n), де n кількість уже
--     прийнятих ним байтів. Біт з'являється на MISO через T_V після фронту
--     зсуву (як у реальних мікросхем).
--   * Перевіряє протокол: рівень SCK у спокої, період SCK, час встановлення
--     і утримання MOSI, витримки SS до першого і після останнього фронту,
--     ціле число байтів у кадрі.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use work.tb_spi_pkg.all;

entity spi_slave_model is
  generic (
    T_V    : time := 3 ns;              -- затримка появи біта на MISO
    T_SCK  : time := 80 ns;             -- очікуваний період SCK
    T_SU   : time := 40 ns;             -- мін. встановлення MOSI до фронту вибірки
    T_H    : time := 40 ns;             -- мін. утримання MOSI після фронту вибірки
    T_LEAD : time := 80 ns;             -- мін. витримка від SS=0 до першого фронту
    T_LAG  : time := 40 ns              -- мін. витримка від останнього фронту до SS=1
  );
  port (
    cpol        : in  std_logic;        -- режим веденого: полярність SCK
    cpha        : in  std_logic;        -- режим веденого: фаза вибірки
    sck         : in  std_logic;        -- лінії шини SPI
    mosi        : in  std_logic;
    ss_n        : in  std_logic;
    miso        : out std_logic := 'Z'; -- '1'/'0' під час кадру, 'Z' поза ним
    rx_byte     : out std_logic_vector(7 downto 0) := (others => '0');
                                        -- останній прийнятий з MOSI байт
    rx_count    : out natural := 0;     -- скільки байтів прийнято за тест
    frame_count : out natural := 0      -- скільки кадрів SS завершено
  );
end entity spi_slave_model;

architecture behav of spi_slave_model is
  signal t_sample : time := 0 ns;       -- час останнього фронту вибірки
begin

  p_slave : process (ss_n, sck)
    variable rx_sh       : std_logic_vector(7 downto 0) := (others => '0');
    variable tx_sh       : std_logic_vector(7 downto 0) := (others => '0');
    variable bit_in      : natural := 0;     -- біт прийнято в поточному байті
    variable bit_out     : natural := 8;     -- біт видано (8: потрібен новий байт)
    variable lead_cnt    : natural := 0;     -- передніх фронтів у поточному байті
    variable bytes_done  : natural := 0;     -- байтів прийнято за весь тест
    variable frame_bits  : natural := 0;     -- біт у поточному кадрі
    variable frames      : natural := 0;
    variable t_ss_fall   : time := 0 ns;
    variable t_last_edge : time := 0 ns;
    variable t_prev_lead : time := 0 ns;
    variable first_edge  : boolean := true;
    variable leading     : boolean;
    variable smp_edge    : boolean;
  begin
    if falling_edge(ss_n) then
      -- ---------------- Початок кадру ----------------
      check(sck = cpol, "slave: SCK is not at CPOL level when SS falls");
      t_ss_fall  := now;
      first_edge := true;
      frame_bits := 0;
      bit_in     := 0;
      lead_cnt   := 0;
      tx_sh      := slave_byte(bytes_done);
      bit_out    := 0;
      if cpha = '0' then                 -- CPHA=0: MSB потрібен до першого фронту
        miso    <= tx_sh(7) after T_V;
        bit_out := 1;
      end if;

    elsif rising_edge(ss_n) then
      -- ---------------- Кінець кадру ----------------
      frames      := frames + 1;
      frame_count <= frames;
      check(frame_bits > 0 and frame_bits mod 8 = 0,
            "slave: frame length is not a whole number of bytes");
      check(sck = cpol, "slave: SCK is not idle when SS rises");
      check(now-t_last_edge >= T_LAG, "slave: SS released too early after last SCK edge");
      miso <= 'Z' after T_V;

    elsif sck'event and ss_n = '0' then
      -- ---------------- Фронт SCK усередині кадру ----------------
      if first_edge then
        check(now-t_ss_fall >= T_LEAD, "slave: first SCK edge too soon after SS fall");
        first_edge := false;
      end if;
      t_last_edge := now;
      leading  := (sck /= cpol);               -- рух SCK зі стану спокою
      smp_edge := (leading = (cpha = '0'));    -- CPHA=0: передній, CPHA=1: задній

      if leading then                          -- контроль періоду SCK у байті
        if lead_cnt = 8 then
          lead_cnt := 0;                       -- почався наступний байт пакета
        end if;
        if lead_cnt > 0 then
          check(now-t_prev_lead = T_SCK, "slave: wrong SCK period");
        end if;
        t_prev_lead := now;
        lead_cnt    := lead_cnt + 1;
      end if;

      if smp_edge then
        -- Фронт вибірки: читаємо MOSI
        check(mosi = '0' or mosi = '1', "slave: MOSI is not 0/1 at sample edge");
        check(mosi'last_event >= T_SU, "slave: MOSI setup time violated");
        rx_sh      := rx_sh(6 downto 0) & mosi;
        bit_in     := bit_in + 1;
        frame_bits := frame_bits + 1;
        t_sample   <= now;
        if bit_in = 8 then
          bytes_done := bytes_done + 1;
          rx_byte    <= rx_sh;
          rx_count   <= bytes_done;
          bit_in     := 0;
        end if;
      else
        -- Фронт зсуву: виставляємо наступний біт на MISO
        if bit_out = 8 then
          tx_sh   := slave_byte(bytes_done);   -- наступний байт пакета
          bit_out := 0;
        end if;
        miso    <= tx_sh(7-bit_out) after T_V;
        bit_out := bit_out + 1;
      end if;
    end if;
  end process p_slave;

  -- Утримання MOSI: дані не мають змінюватися раніше ніж через T_H
  -- після фронту вибірки (перевіряється на кожній зміні MOSI в кадрі).
  p_hold : process (mosi)
  begin
    if ss_n = '0' and t_sample > 0 ns then
      check(now-t_sample >= T_H, "slave: MOSI hold time violated");
    end if;
  end process p_hold;

end architecture behav;
