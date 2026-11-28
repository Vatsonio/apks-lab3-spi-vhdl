library ieee;
use ieee.std_logic_1164.all;

entity spi_master_tx is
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
    load     : out std_logic;
    sample   : out std_logic;
    sck      : out std_logic;
    mosi     : out std_logic;
    ss_n     : out std_logic
  );
end entity spi_master_tx;

architecture rtl of spi_master_tx is

  type state_t is (S_IDLE, S_LEAD, S_XFER, S_TRAIL, S_HOLD, S_GAP);
  signal state : state_t;

  signal state_no : natural range 0 to 5;

  signal sh_reg   : std_logic_vector(DATA_W-1 downto 0) := (others => '0');
  signal edge_cnt : natural range 0 to 2*DATA_W-1 := 0;
  signal sck_r    : std_logic := '0';
  signal ss_n_r   : std_logic := '1';
  signal cpha_r   : std_logic := '0';
  signal last_r   : std_logic := '1';
  signal done_r   : std_logic := '0';

  signal div_clr    : std_logic;
  signal tick       : std_logic;
  signal accept     : std_logic;
  signal edge_odd   : std_logic;
  signal is_sample  : boolean;
  signal is_shift   : boolean;

begin

  div_clr <= '1' when (state = S_IDLE or state = S_HOLD) else '0';

  u_div : entity work.spi_clk_div
    generic map (DIV => CLK_DIV)
    port map (clk => clk, rst => rst, clr => div_clr, tick => tick);

  edge_odd  <= '1' when (edge_cnt mod 2 = 1) else '0';
  is_sample <= (edge_odd = cpha_r);
  is_shift  <= (edge_odd /= cpha_r) and edge_cnt /= 0 and edge_cnt /= 2*DATA_W-1;

  accept <= tx_start when (state = S_IDLE or state = S_HOLD) else '0';

  p_fsm : process (clk)
  begin
    if rising_edge(clk) then
      done_r <= '0';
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
            sck_r  <= cpol;
            ss_n_r <= '1';
            if accept = '1' then
              sh_reg   <= tx_data;
              cpha_r   <= cpha;
              last_r   <= tx_last;
              edge_cnt <= 0;
              ss_n_r   <= '0';
              state    <= S_LEAD;
            end if;

          when S_LEAD =>
            if tick = '1' then
              state <= S_XFER;
            end if;

          when S_XFER =>
            if tick = '1' then
              sck_r <= not sck_r;
              if is_shift then
                sh_reg <= sh_reg(DATA_W-2 downto 0) & '0';
              end if;
              if edge_cnt = 2*DATA_W-1 then
                edge_cnt <= 0;
                state    <= S_TRAIL;
              else
                edge_cnt <= edge_cnt + 1;
              end if;
            end if;

          when S_TRAIL =>
            if tick = '1' then
              done_r <= '1';
              if last_r = '1' then
                ss_n_r <= '1';
                state  <= S_GAP;
              else
                state  <= S_HOLD;
              end if;
            end if;

          when S_HOLD =>
            if accept = '1' then
              sh_reg   <= tx_data;
              last_r   <= tx_last;
              edge_cnt <= 0;
              state    <= S_LEAD;
            end if;

          when S_GAP =>
            if tick = '1' then
              state <= S_IDLE;
            end if;

        end case;
      end if;
    end if;
  end process p_fsm;

  state_no <= state_t'pos(state);

  sck    <= sck_r;
  mosi   <= sh_reg(DATA_W-1);
  ss_n   <= ss_n_r;
  ready  <= '1' when (state = S_IDLE or state = S_HOLD) else '0';
  done   <= done_r;
  load   <= accept;
  sample <= '1' when (state = S_XFER and tick = '1' and is_sample) else '0';

end architecture rtl;
