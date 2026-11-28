-- =============================================================================
-- Файл        : tb_spi_master.vhd
-- Робота      : ЛР3 з АПКС, SPI Master (варіант 9: протокол SPI, мова VHDL)
-- Автор       : Лінчевський І. І., група КІ-406, НУ "Львівська політехніка", 2026
--
-- Призначення : тестбенч (VHDL-2008) для spi_master.
--   * Генерує CLK 100 МГц і синхронний RESET.
--   * Подає байти на вхід передавача в усіх чотирьох режимах SPI:
--     три окремі кадри по одному байту і один пакетний кадр з 4 байтів.
--   * Модель веденого spi_slave_model відповідає своїми байтами по MISO,
--     тому перевіряється і передача (MOSI), і прийом (MISO).
--   * Самоперевірка через assert (процедура check): байти в обидва боки,
--     кількість rx_valid, рівень SS після кожного байта, кількість кадрів,
--     а модель веденого додатково перевіряє часові параметри шини.
--   * Наприкінці друкує підсумок "SUMMARY ... passed=N failed=0".
--
-- Узагальнені параметри (задаються з командного рядка GHDL ключем -g):
--   CLK_DIV      : дільник SCK, який перевіряється (1, 4, 5 у run_all.py);
--   INJECT_FAULT : true вмикає контрольний прогін з навмисною помилкою
--                  (ведений працює з іншою фазою CPHA), тест має впасти.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.tb_spi_pkg.all;

entity tb_spi_master is
  generic (
    CLK_DIV      : positive := 4;
    INJECT_FAULT : boolean  := false
  );
end entity tb_spi_master;

architecture sim of tb_spi_master is

  constant CLK_PERIOD : time := 10 ns;                    -- f_clk = 100 МГц
  constant T_HALF     : time := CLK_DIV*CLK_PERIOD;     -- півперіод SCK
  constant T_SCK      : time := 2*T_HALF;               -- період SCK
  constant TIMEOUT    : time := 100*T_SCK;              -- запас на очікування

  -- Сигнали DUT
  signal clk      : std_logic := '0';
  signal rst      : std_logic := '1';
  signal cpol     : std_logic := '0';
  signal cpha     : std_logic := '0';
  signal tx_start : std_logic := '0';
  signal tx_data  : std_logic_vector(7 downto 0) := (others => '0');
  signal tx_last  : std_logic := '1';
  signal ready    : std_logic;
  signal done     : std_logic;
  signal rx_data  : std_logic_vector(7 downto 0);
  signal rx_valid : std_logic;
  signal sck      : std_logic;
  signal mosi     : std_logic;
  signal miso     : std_logic;
  signal ss_n     : std_logic;

  -- Режим моделі веденого (у контрольному прогоні CPHA навмисно інша)
  signal s_cpol   : std_logic := '0';
  signal s_cpha   : std_logic := '0';

  -- Виходи моделі веденого
  signal s_rx_byte  : std_logic_vector(7 downto 0);
  signal s_rx_count : natural;
  signal s_frames   : natural;

  -- Монітор прийому ведучого
  signal m_rx_count : natural := 0;
  signal m_rx_last  : std_logic_vector(7 downto 0) := (others => '0');

  -- Номер поточного режиму і байта (для осцилограм)
  signal mode_no : natural := 0;
  signal byte_no : natural := 0;

  signal running : boolean := true;

  function to_sl (b : boolean) return std_logic is
  begin
    if b then return '1'; else return '0'; end if;
  end function;

begin

  -- ---------------------------------------------------------------------------
  -- Тактовий сигнал CLK
  -- ---------------------------------------------------------------------------
  clk <= not clk after CLK_PERIOD / 2 when running else '0';

  -- ---------------------------------------------------------------------------
  -- Пристрій, що перевіряється (DUT)
  -- ---------------------------------------------------------------------------
  dut : entity work.spi_master
    generic map (CLK_DIV => CLK_DIV, DATA_W => 8)
    port map (
      clk => clk, rst => rst, cpol => cpol, cpha => cpha,
      tx_start => tx_start, tx_data => tx_data, tx_last => tx_last,
      ready => ready, done => done, rx_data => rx_data, rx_valid => rx_valid,
      sck => sck, mosi => mosi, miso => miso, ss_n => ss_n
    );

  -- ---------------------------------------------------------------------------
  -- Модель веденого. Мінімальні часові вимоги відповідають специфікації
  -- передавача: встановлення і утримання MOSI не менше півперіоду SCK.
  -- ---------------------------------------------------------------------------
  slave : entity work.spi_slave_model
    generic map (
      T_V => 3 ns, T_SCK => T_SCK, T_SU => T_HALF, T_H => T_HALF,
      T_LEAD => 2*T_HALF, T_LAG => T_HALF
    )
    port map (
      cpol => s_cpol, cpha => s_cpha, sck => sck, mosi => mosi, ss_n => ss_n,
      miso => miso, rx_byte => s_rx_byte, rx_count => s_rx_count,
      frame_count => s_frames
    );

  s_cpol <= cpol;
  s_cpha <= cpha xor to_sl(INJECT_FAULT);

  -- ---------------------------------------------------------------------------
  -- Монітор rx_valid: рахує прийняті ведучим байти
  -- ---------------------------------------------------------------------------
  p_mon : process (clk)
  begin
    if rising_edge(clk) then
      if rx_valid = '1' then
        m_rx_count <= m_rx_count + 1;
        m_rx_last  <= rx_data;
      end if;
    end if;
  end process p_mon;

  -- ---------------------------------------------------------------------------
  -- Основний сценарій
  -- ---------------------------------------------------------------------------
  p_main : process
    variable n          : natural := 0;    -- номер байта за весь тест
    variable frames_exp : natural := 0;    -- скільки кадрів має побачити ведений

    -- Передати один байт і перевірити обмін в обидва боки.
    procedure xfer (last : std_logic) is
      variable tx_b, exp_rx : std_logic_vector(7 downto 0);
    begin
      tx_b   := master_byte(n);
      exp_rx := slave_byte(n);
      byte_no <= n;
      if ready /= '1' then
        wait until rising_edge(clk) and ready = '1' for TIMEOUT;
      end if;
      check(ready = '1', "ready timeout before byte " & integer'image(n));
      wait until rising_edge(clk);
      tx_data  <= tx_b;
      tx_last  <= last;
      tx_start <= '1';
      wait until rising_edge(clk);
      tx_start <= '0';
      wait until rising_edge(clk) and done = '1' for TIMEOUT;
      check(done = '1', "done timeout for byte " & integer'image(n));
      -- Прийом ведучим (MISO)
      check(m_rx_count = n + 1, "master rx_valid count, byte " & integer'image(n));
      check(m_rx_last = exp_rx, "master got " & hex(m_rx_last) & ", slave sent " & hex(exp_rx));
      -- Передача ведучим (MOSI), як її побачив ведений
      check(s_rx_count = n + 1, "slave byte count, byte " & integer'image(n));
      check(s_rx_byte = tx_b, "slave got " & hex(s_rx_byte) & ", master sent " & hex(tx_b));
      -- SS після байта: '1' в кінці кадру, '0' всередині пакета
      check(ss_n = last, "SS level after byte " & integer'image(n));
      report "mode " & integer'image(mode_no) & " byte " & integer'image(n) &
             ": MOSI " & hex(tx_b) & " -> slave got " & hex(s_rx_byte) &
             " | MISO " & hex(exp_rx) & " -> master got " & hex(m_rx_last) &
             " | last=" & std_logic'image(last);
      n := n + 1;
    end procedure;

  begin
    -- Скидання на 5 тактів
    rst <= '1';
    for i in 1 to 5 loop
      wait until rising_edge(clk);
    end loop;
    rst <= '0';
    wait until rising_edge(clk);
    check(ss_n = '1' and ready = '1' and sck = '0', "state after reset");

    for m in 0 to 3 loop
      mode_no <= m;
      cpol <= to_sl(m / 2 = 1);
      cpha <= to_sl(m mod 2 = 1);
      for i in 1 to 3 loop
        wait until rising_edge(clk);
      end loop;
      check(sck = cpol and ss_n = '1', "idle bus for mode " & integer'image(m));
      report "=== SPI mode " & integer'image(m) & " (CPOL=" & std_logic'image(cpol) &
             ", CPHA=" & std_logic'image(cpha) & ") ===";

      -- Три окремі кадри по одному байту
      for i in 1 to 3 loop
        xfer('1');
        frames_exp := frames_exp + 1;
      end loop;

      -- Пакетний кадр з чотирьох байтів: SS не знімається між ними
      for i in 1 to 4 loop
        xfer(to_sl(i = 4));
      end loop;
      frames_exp := frames_exp + 1;

      for i in 1 to 4*CLK_DIV loop
        wait until rising_edge(clk);
      end loop;
      check(s_frames = frames_exp, "slave frame count after mode " & integer'image(m));
    end loop;

    report "SUMMARY: CLK_DIV=" & integer'image(CLK_DIV) &
           " bytes=" & integer'image(n) &
           " frames=" & integer'image(s_frames) &
           " checks passed=" & integer'image(checks_passed) &
           " failed=" & integer'image(checks_failed);
    if checks_failed = 0 then
      report "TEST PASSED";
    else
      report "TEST FAILED" severity failure;
    end if;
    running <= false;
    wait;
  end process p_main;

end architecture sim;
