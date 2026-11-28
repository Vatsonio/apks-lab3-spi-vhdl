library ieee;
use ieee.std_logic_1164.all;

entity spi_master is
  generic (
    CLK_DIV : positive := 4;
    DATA_W  : positive := 8
  );
  port (
    clk      : in  std_logic;
    rst      : in  std_logic;
    cpol     : in  std_logic;
    cpha     : in  std_logic;
    tx_start : in  std_logic;
    tx_data  : in  std_logic_vector(DATA_W-1 downto 0);
    tx_last  : in  std_logic;
    ready    : out std_logic;
    done     : out std_logic;
    rx_data  : out std_logic_vector(DATA_W-1 downto 0);
    rx_valid : out std_logic;
    sck      : out std_logic;
    mosi     : out std_logic;
    miso     : in  std_logic;
    ss_n     : out std_logic
  );
end entity spi_master;

architecture rtl of spi_master is
  signal load   : std_logic;
  signal sample : std_logic;
begin

  u_tx : entity work.spi_master_tx
    generic map (CLK_DIV => CLK_DIV, DATA_W => DATA_W)
    port map (
      clk => clk, rst => rst, cpol => cpol, cpha => cpha,
      tx_start => tx_start, tx_data => tx_data, tx_last => tx_last,
      ready => ready, done => done, load => load, sample => sample,
      sck => sck, mosi => mosi, ss_n => ss_n
    );

  u_rx : entity work.spi_master_rx
    generic map (DATA_W => DATA_W)
    port map (
      clk => clk, rst => rst, load => load, sample => sample,
      miso => miso, rx_data => rx_data, rx_valid => rx_valid
    );

end architecture rtl;
