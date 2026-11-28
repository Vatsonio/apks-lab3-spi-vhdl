-- =============================================================================
-- Файл        : spi_master_tx.vhd
-- Робота      : ЛР3 з АПКС, SPI Master (варіант 9: протокол SPI, мова VHDL)
-- Автор       : Лінчевський І. І., група КІ-406, НУ "Львівська політехніка", 2026
--
-- Призначення : передавач SPI Master (Tx). Містить:
--   * скінченний автомат (FSM), що керує кадром обміну;
--   * генератор SCK на основі дільника spi_clk_div;
--   * керування лінією вибору веденого SS (активний рівень '0');
--   * зсувний регістр MOSI (старший біт першим, MSB first);
--   * строби load і sample для приймача MISO (spi_master_rx).
--
-- Режими SPI (усі чотири, задаються входами cpol і cpha перед стартом):
--   режим 0: CPOL=0, CPHA=0   режим 1: CPOL=0, CPHA=1
--   режим 2: CPOL=1, CPHA=0   режим 3: CPOL=1, CPHA=1
--   CPOL задає рівень SCK у спокої. CPHA задає, на якому фронті кадру
--   читаються дані: CPHA=0 на першому (передньому) фронті кожного біта,
--   CPHA=1 на другому (задньому). Дані змінюються на протилежному фронті.
--
-- Часові параметри кадру (T_h = DIV тактів clk, півперіод SCK):
--   SS=0 до першого фронту SCK : 2*T_h (стан S_LEAD плюс перший півперіод)
--   період SCK                 : 2*T_h, шпаруватість 50 %
--   останній фронт до SS=1     : T_h (стан S_TRAIL)
--   мінімальний час SS=1       : T_h (стан S_GAP) плюс щонайменше 1 такт
--
-- Пакетний обмін: якщо tx_last = '0', після байта SS лишається активним
-- (стан S_HOLD), і наступний tx_start продовжує той самий кадр.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;

entity spi_master_tx is
  generic (
    CLK_DIV : positive := 4;            -- тактів clk на півперіод SCK
    DATA_W  : positive := 8             -- розрядність слова (біт на байт)
  );
  port (
    -- Системні сигнали
    clk      : in  std_logic;           -- системний тактовий сигнал
    rst      : in  std_logic;           -- синхронне скидання, активний рівень '1'
    -- Режим SPI. Має бути сталим щонайменше 1 такт до tx_start
    -- і не змінюватись, доки кадр не завершено (SS = '1').
    cpol     : in  std_logic;           -- полярність SCK у спокої
    cpha     : in  std_logic;           -- фаза вибірки даних
    -- Інтерфейс користувача
    tx_start : in  std_logic;           -- строб '1' на 1 такт: почати передачу байта
    tx_data  : in  std_logic_vector(DATA_W-1 downto 0);  -- байт для MOSI
    tx_last  : in  std_logic;           -- '1': байт останній, після нього SS = '1'
    ready    : out std_logic;           -- '1': можна подавати tx_start
    done     : out std_logic;           -- строб '1' на 1 такт: байт передано
    -- Строби для приймача MISO
    load     : out std_logic;           -- строб: прийнято новий байт до передачі
    sample   : out std_logic;           -- строб: зараз фронт вибірки MISO
    -- Лінії шини SPI
    sck      : out std_logic;           -- тактовий сигнал шини
    mosi     : out std_logic;           -- дані від ведучого до веденого
    ss_n     : out std_logic            -- вибір веденого, активний рівень '0'
  );
end entity spi_master_tx;

architecture rtl of spi_master_tx is

  -- ---------------------------------------------------------------------------
  -- Стани автомата передавача
  --   S_IDLE  : спокій, SS = '1', SCK = CPOL, чекаємо tx_start
  --   S_LEAD  : SS = '0', на MOSI вже старший біт, витримка T_h
  --   S_XFER  : передача, 2*DATA_W фронтів SCK, кожен через T_h
  --   S_TRAIL : SCK повернувся в спокій, витримка T_h перед зняттям SS
  --   S_HOLD  : пакетний режим, SS = '0', чекаємо наступний байт
  --   S_GAP   : SS = '1', мінімальна пауза T_h між кадрами
  -- ---------------------------------------------------------------------------
  type state_t is (S_IDLE, S_LEAD, S_XFER, S_TRAIL, S_HOLD, S_GAP);
  signal state : state_t;                -- поточний стан (після скидання S_IDLE)
  -- Початкове значення стану не задається навмисно: стан визначає скидання,
  -- а Yosys розпізнає такий регістр як автомат (FSM) і може його перекодувати.

  -- Номер стану 0..5 лише для осцилограм: VCD з GHDL не зберігає
  -- перелічувані типи. Сигнал нікуди не йде, тому синтез його вилучає.
  signal state_no : natural range 0 to 5;

  -- Внутрішні регістри
  signal sh_reg   : std_logic_vector(DATA_W-1 downto 0) := (others => '0');
                                         -- зсувний регістр MOSI, MSB виходить першим
  signal edge_cnt : natural range 0 to 2*DATA_W-1 := 0;
                                         -- номер фронту SCK у байті: 0 .. 2*DATA_W-1
  signal sck_r    : std_logic := '0';    -- поточний рівень лінії SCK
  signal ss_n_r   : std_logic := '1';    -- поточний рівень лінії SS
  signal cpha_r   : std_logic := '0';    -- CPHA, зафіксований на старті кадру
  signal last_r   : std_logic := '1';    -- tx_last поточного байта
  signal done_r   : std_logic := '0';    -- регістр строба done

  -- Сигнали зв'язку з дільником і комбінаційні ознаки
  signal div_clr    : std_logic;         -- '1': дільник стоїть (S_IDLE, S_HOLD)
  signal tick       : std_logic;         -- минув півперіод SCK
  signal accept     : std_logic;         -- tx_start прийнято в цьому такті
  signal edge_odd   : std_logic;         -- '1': фронт непарний, тобто задній
  signal is_sample  : boolean;           -- фронт, на якому читаються дані
  signal is_shift   : boolean;           -- фронт, на якому MOSI бере наступний біт

begin

  -- ===========================================================================
  -- Блок 1. Генератор SCK: дільник частоти. Рахує лише в активних станах.
  -- ===========================================================================
  div_clr <= '1' when (state = S_IDLE or state = S_HOLD) else '0';

  u_div : entity work.spi_clk_div
    generic map (DIV => CLK_DIV)
    port map (clk => clk, rst => rst, clr => div_clr, tick => tick);

  -- ===========================================================================
  -- Блок 2. Класифікація фронтів SCK.
  -- Кожен байт починається з SCK у спокої, тому парні фронти (0, 2, ...)
  -- передні, непарні (1, 3, ...) задні.
  --   CPHA=0: вибірка на парних фронтах, зсув MOSI на непарних;
  --   CPHA=1: вибірка на непарних фронтах, зсув MOSI на парних.
  -- Старший біт виставляється на MOSI одразу при прийомі байта, тому зсувів
  -- рівно DATA_W-1: не зсуваємо на фронті 0 і на останньому фронті.
  -- ===========================================================================
  edge_odd  <= '1' when (edge_cnt mod 2 = 1) else '0';
  is_sample <= (edge_odd = cpha_r);
  is_shift  <= (edge_odd /= cpha_r) and edge_cnt /= 0 and edge_cnt /= 2*DATA_W-1;

  -- Байт приймається лише у станах очікування (S_IDLE або S_HOLD).
  accept <= tx_start when (state = S_IDLE or state = S_HOLD) else '0';

  -- ===========================================================================
  -- Блок 3. Автомат керування кадром (синхронний, один процес).
  -- ===========================================================================
  p_fsm : process (clk)
  begin
    if rising_edge(clk) then
      done_r <= '0';                     -- строб done за замовчуванням неактивний
      if rst = '1' then
        state    <= S_IDLE;
        sh_reg   <= (others => '0');
        edge_cnt <= 0;
        sck_r    <= cpol;
        ss_n_r   <= '1';
        cpha_r   <= '0';
        last_r   <= '1';
      else
        case state is

          when S_IDLE =>
            sck_r  <= cpol;               -- у спокої SCK стежить за CPOL
            ss_n_r <= '1';
            if accept = '1' then
              sh_reg   <= tx_data;        -- MSB одразу з'являється на MOSI
              cpha_r   <= cpha;           -- фаза фіксується на весь кадр
              last_r   <= tx_last;
              edge_cnt <= 0;
              ss_n_r   <= '0';            -- вибрати веденого
              state    <= S_LEAD;
            end if;

          when S_LEAD =>                  -- витримка між SS=0 і першим фронтом
            if tick = '1' then
              state <= S_XFER;
            end if;

          when S_XFER =>                  -- 2*DATA_W фронтів SCK
            if tick = '1' then
              sck_r <= not sck_r;         -- черговий фронт SCK
              if is_shift then
                sh_reg <= sh_reg(DATA_W-2 downto 0) & '0';  -- наступний біт на MOSI
              end if;
              if edge_cnt = 2*DATA_W-1 then
                edge_cnt <= 0;            -- останній фронт: SCK знову в спокої
                state    <= S_TRAIL;
              else
                edge_cnt <= edge_cnt + 1;
              end if;
            end if;

          when S_TRAIL =>                 -- витримка після останнього фронту
            if tick = '1' then
              done_r <= '1';              -- байт передано і прийнято
              if last_r = '1' then
                ss_n_r <= '1';            -- кінець кадру: зняти вибір веденого
                state  <= S_GAP;
              else
                state  <= S_HOLD;         -- пакет: SS лишається активним
              end if;
            end if;

          when S_HOLD =>                  -- пакет: чекаємо наступний байт
            if accept = '1' then
              sh_reg   <= tx_data;
              last_r   <= tx_last;
              edge_cnt <= 0;
              state    <= S_LEAD;
            end if;

          when S_GAP =>                   -- мінімальна пауза з SS = '1'
            if tick = '1' then
              state <= S_IDLE;
            end if;

        end case;
      end if;
    end if;
  end process p_fsm;

  state_no <= state_t'pos(state);

  -- ===========================================================================
  -- Блок 4. Виходи. Лінії шини йдуть прямо з регістрів (без комбінаційних
  -- гонок на SCK, MOSI і SS).
  -- ===========================================================================
  sck    <= sck_r;
  mosi   <= sh_reg(DATA_W-1);
  ss_n   <= ss_n_r;
  ready  <= '1' when (state = S_IDLE or state = S_HOLD) else '0';
  done   <= done_r;
  load   <= accept;
  -- Вибірка MISO відбувається в тому самому такті clk, у якому змінюється SCK:
  -- ведений виставив біт на пів періоду SCK раніше, тож дані вже сталі.
  sample <= '1' when (state = S_XFER and tick = '1' and is_sample) else '0';

end architecture rtl;
