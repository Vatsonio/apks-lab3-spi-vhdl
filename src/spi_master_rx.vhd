library ieee;
use ieee.std_logic_1164.all;

entity spi_master_rx is
  generic (
    DATA_W : positive := 8
  );
  port (
    clk      : in  std_logic;
    rst      : in  std_logic;
    load     : in  std_logic;
    sample   : in  std_logic;
    miso     : in  std_logic;
    rx_data  : out std_logic_vector(DATA_W-1 downto 0);
    rx_valid : out std_logic
  );
end entity spi_master_rx;

architecture rtl of spi_master_rx is
  signal sh_reg  : std_logic_vector(DATA_W-1 downto 0) := (others => '0');
  signal bit_cnt : natural range 0 to DATA_W-1 := 0;
  signal data_r  : std_logic_vector(DATA_W-1 downto 0) := (others => '0');
  signal valid_r : std_logic := '0';
begin

  p_rx : process (clk)
    variable next_sh : std_logic_vector(DATA_W-1 downto 0);
  begin
    if rising_edge(clk) then
      valid_r <= '0';
      if rst = '1' then
        sh_reg  <= (others => '0');
        bit_cnt <= 0;
        data_r  <= (others => '0');
      elsif load = '1' then
        bit_cnt <= 0;
      elsif sample = '1' then
        next_sh := sh_reg(DATA_W-2 downto 0) & miso;
        sh_reg  <= next_sh;
        if bit_cnt = DATA_W-1 then
          data_r  <= next_sh;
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
