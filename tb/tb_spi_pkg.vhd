-- =============================================================================
-- Файл        : tb_spi_pkg.vhd
-- Робота      : ЛР3 з АПКС, SPI Master (варіант 9: протокол SPI, мова VHDL)
-- Автор       : Лінчевський І. І., група КІ-406, НУ "Львівська політехніка", 2026
--
-- Призначення : спільні для тестбенча і моделі веденого засоби (VHDL-2008,
--   лише для симуляції):
--   * таблиці тестових байтів ведучого і відповідей веденого;
--   * лічильник перевірок (захищений тип) і процедура check з assert;
--   * перетворення вектора на шістнадцятковий рядок для журналу.
-- Повідомлення журналу англійською (ASCII), бо рядкові літерали VHDL
-- не допускають кирилиці.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package tb_spi_pkg is

  type byte_array_t is array (natural range <>) of std_logic_vector(7 downto 0);

  -- Байти, які ведучий надсилає по MOSI (n-й байт усього тесту береться
  -- з позиції n mod 16). Є крайні випадки: 00, FF, 80, 01, AA, 55.
  constant MASTER_TABLE : byte_array_t(0 to 15) := (
    x"A5", x"3C", x"00", x"FF", x"80", x"01", x"AA", x"55",
    x"C9", x"36", x"7E", x"81", x"0F", x"F0", x"5D", x"B2");

  -- Байти, якими ведений відповідає по MISO (інші, ніж у ведучого,
  -- щоб відрізнити справжню відповідь від відлуння MOSI).
  constant SLAVE_TABLE : byte_array_t(0 to 15) := (
    x"5A", x"C3", x"FF", x"00", x"01", x"80", x"55", x"AA",
    x"96", x"69", x"E1", x"1E", x"D4", x"2B", x"47", x"B8");

  function master_byte (n : natural) return std_logic_vector;
  function slave_byte  (n : natural) return std_logic_vector;
  function hex (v : std_logic_vector) return string;

  -- Лічильник перевірок, спільний для всіх процесів тестбенча.
  type checker_t is protected
    procedure pass;
    procedure fail;
    impure function passed return natural;
    impure function failed return natural;
  end protected checker_t;

  -- Самоперевірка: рахує успіх або видає assert рівня error з повідомленням.
  procedure check (cond : boolean; msg : string);
  impure function checks_passed return natural;
  impure function checks_failed return natural;

end package tb_spi_pkg;

package body tb_spi_pkg is

  function master_byte (n : natural) return std_logic_vector is
  begin
    return MASTER_TABLE(n mod MASTER_TABLE'length);
  end function;

  function slave_byte (n : natural) return std_logic_vector is
  begin
    return SLAVE_TABLE(n mod SLAVE_TABLE'length);
  end function;

  function hex (v : std_logic_vector) return string is
    constant DIGITS : string(1 to 16) := "0123456789ABCDEF";
    constant N      : natural := (v'length + 3) / 4;
    variable padded : std_logic_vector(4*N-1 downto 0) := (others => '0');
    variable result : string(1 to N);
    variable nib    : std_logic_vector(3 downto 0);
  begin
    padded(v'length-1 downto 0) := v;
    for i in 0 to N-1 loop
      nib := padded(4*(N-i)-1 downto 4*(N-i)-4);
      if is_x(nib) then
        result(i + 1) := 'X';
      else
        result(i + 1) := DIGITS(to_integer(unsigned(nib)) + 1);
      end if;
    end loop;
    return result;
  end function;

  type checker_t is protected body
    variable n_pass : natural := 0;
    variable n_fail : natural := 0;
    procedure pass is begin n_pass := n_pass + 1; end procedure;
    procedure fail is begin n_fail := n_fail + 1; end procedure;
    impure function passed return natural is begin return n_pass; end function;
    impure function failed return natural is begin return n_fail; end function;
  end protected body checker_t;

  -- Один спільний лічильник на всю симуляцію (оголошено в тілі пакета,
  -- після тіла захищеного типу).
  shared variable checker : checker_t;

  impure function checks_passed return natural is
  begin
    return checker.passed;
  end function;

  impure function checks_failed return natural is
  begin
    return checker.failed;
  end function;

  procedure check (cond : boolean; msg : string) is
  begin
    if cond then
      checker.pass;
    else
      checker.fail;
      assert false report "CHECK FAILED: " & msg severity error;
    end if;
  end procedure;

end package body tb_spi_pkg;
