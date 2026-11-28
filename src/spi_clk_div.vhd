library ieee;
use ieee.std_logic_1164.all;

entity spi_clk_div is
  generic (
    DIV : positive := 4
  );
  port (
    clk  : in  std_logic;
    rst  : in  std_logic;
    clr  : in  std_logic;
    tick : out std_logic
  );
end entity spi_clk_div;

architecture rtl of spi_clk_div is
  signal cnt : natural range 0 to DIV-1 := 0;
begin

  p_count : process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or clr = '1' then
        cnt <= 0;
      elsif cnt = DIV-1 then
        cnt <= 0;
      else
        cnt <= cnt + 1;
      end if;
    end if;
  end process p_count;

  tick <= '1' when (cnt = DIV-1 and clr = '0') else '0';

end architecture rtl;
