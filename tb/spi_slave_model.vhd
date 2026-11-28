library ieee;
use ieee.std_logic_1164.all;
use work.tb_spi_pkg.all;

entity spi_slave_model is
  generic (
    T_V    : time := 3 ns;
    T_SCK  : time := 80 ns;
    T_SU   : time := 40 ns;
    T_H    : time := 40 ns;
    T_LEAD : time := 80 ns;
    T_LAG  : time := 40 ns
  );
  port (
    cpol        : in  std_logic;
    cpha        : in  std_logic;
    sck         : in  std_logic;
    mosi        : in  std_logic;
    ss_n        : in  std_logic;
    miso        : out std_logic := 'Z';
    rx_byte     : out std_logic_vector(7 downto 0) := (others => '0');
    rx_count    : out natural := 0;
    frame_count : out natural := 0
  );
end entity spi_slave_model;

architecture behav of spi_slave_model is
  signal t_sample : time := 0 ns;
begin

  p_slave : process (ss_n, sck)
    variable rx_sh       : std_logic_vector(7 downto 0) := (others => '0');
    variable tx_sh       : std_logic_vector(7 downto 0) := (others => '0');
    variable bit_in      : natural := 0;
    variable bit_out     : natural := 8;
    variable lead_cnt    : natural := 0;
    variable bytes_done  : natural := 0;
    variable frame_bits  : natural := 0;
    variable frames      : natural := 0;
    variable t_ss_fall   : time := 0 ns;
    variable t_last_edge : time := 0 ns;
    variable t_prev_lead : time := 0 ns;
    variable first_edge  : boolean := true;
    variable leading     : boolean;
    variable smp_edge    : boolean;
  begin
    if falling_edge(ss_n) then
      check(sck = cpol, "slave: SCK is not at CPOL level when SS falls");
      t_ss_fall  := now;
      first_edge := true;
      frame_bits := 0;
      bit_in     := 0;
      lead_cnt   := 0;
      tx_sh      := slave_byte(bytes_done);
      bit_out    := 0;
      if cpha = '0' then
        miso    <= tx_sh(7) after T_V;
        bit_out := 1;
      end if;

    elsif rising_edge(ss_n) then
      frames      := frames + 1;
      frame_count <= frames;
      check(frame_bits > 0 and frame_bits mod 8 = 0,
            "slave: frame length is not a whole number of bytes");
      check(sck = cpol, "slave: SCK is not idle when SS rises");
      check(now-t_last_edge >= T_LAG, "slave: SS released too early after last SCK edge");
      miso <= 'Z' after T_V;

    elsif sck'event and ss_n = '0' then
      if first_edge then
        check(now-t_ss_fall >= T_LEAD, "slave: first SCK edge too soon after SS fall");
        first_edge := false;
      end if;
      t_last_edge := now;
      leading  := (sck /= cpol);
      smp_edge := (leading = (cpha = '0'));

      if leading then
        if lead_cnt = 8 then
          lead_cnt := 0;
        end if;
        if lead_cnt > 0 then
          check(now-t_prev_lead = T_SCK, "slave: wrong SCK period");
        end if;
        t_prev_lead := now;
        lead_cnt    := lead_cnt + 1;
      end if;

      if smp_edge then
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
        if bit_out = 8 then
          tx_sh   := slave_byte(bytes_done);
          bit_out := 0;
        end if;
        miso    <= tx_sh(7-bit_out) after T_V;
        bit_out := bit_out + 1;
      end if;
    end if;
  end process p_slave;

  p_hold : process (mosi)
  begin
    if ss_n = '0' and t_sample > 0 ns then
      check(now-t_sample >= T_H, "slave: MOSI hold time violated");
    end if;
  end process p_hold;

end architecture behav;
