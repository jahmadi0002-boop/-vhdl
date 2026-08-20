library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity zero_cross_debounce is
    generic (
        DEBOUNCE_MAX : natural := 8
    );
    port (
        clk_4mhz      : in  std_logic;
        reset_n       : in  std_logic;
        signal_in     : in  std_logic;
        debounced_out : out std_logic;
        zero_rise     : out std_logic;
        zero_fall     : out std_logic;
        timestamp     : out unsigned(15 downto 0)
    );
end entity;

architecture rtl of zero_cross_debounce is
    signal sync_ff1 : std_logic := '0';
    signal sync_ff2 : std_logic := '0';

    signal div4_cnt : unsigned(1 downto 0) := (others => '0');
    signal us_tick  : std_logic := '0';

    signal integ_cnt : unsigned(3 downto 0) := (others => '0');
    signal debounced : std_logic := '0';
    signal debounced_d : std_logic := '0';

    signal time_cnt      : unsigned(15 downto 0) := (others => '0');
    signal timestamp_reg : unsigned(15 downto 0) := (others => '0');
begin

    -- 4 MHz input clock: 4 x 250 ns = 1 us.
    -- us_tick is a clock-enable pulse, not a generated clock.
    process(clk_4mhz)
    begin
        if rising_edge(clk_4mhz) then
            if reset_n = '0' then
                div4_cnt <= (others => '0');
                us_tick  <= '0';
            else
                us_tick <= '0';
                if div4_cnt = "11" then
                    div4_cnt <= (others => '0');
                    us_tick  <= '1';
                else
                    div4_cnt <= div4_cnt + 1;
                end if;
            end if;
        end if;
    end process;

    -- Two-flop input synchronizer. The noisy input never becomes a clock.
    process(clk_4mhz)
    begin
        if rising_edge(clk_4mhz) then
            if reset_n = '0' then
                sync_ff1 <= '0';
                sync_ff2 <= '0';
            else
                sync_ff1 <= signal_in;
                sync_ff2 <= sync_ff1;
            end if;
        end if;
    end process;

    -- Integral debounce sampled every 1 us.
    -- The accumulator is saturated in the range 0..DEBOUNCE_MAX.
    process(clk_4mhz)
        variable next_cnt : unsigned(3 downto 0);
    begin
        if rising_edge(clk_4mhz) then
            if reset_n = '0' then
                integ_cnt <= (others => '0');
                debounced <= '0';
            elsif us_tick = '1' then
                next_cnt := integ_cnt;

                if sync_ff2 = '1' then
                    if integ_cnt < DEBOUNCE_MAX then
                        next_cnt := integ_cnt + 1;
                    end if;
                else
                    if integ_cnt > 0 then
                        next_cnt := integ_cnt - 1;
                    end if;
                end if;

                integ_cnt <= next_cnt;

                if next_cnt = to_unsigned(DEBOUNCE_MAX, next_cnt'length) then
                    debounced <= '1';
                elsif next_cnt = to_unsigned(0, next_cnt'length) then
                    debounced <= '0';
                end if;
            end if;
        end if;
    end process;

    -- 1 us free-running timestamp counter.
    process(clk_4mhz)
    begin
        if rising_edge(clk_4mhz) then
            if reset_n = '0' then
                time_cnt <= (others => '0');
            elsif us_tick = '1' then
                time_cnt <= time_cnt + 1;
            end if;
        end if;
    end process;

    -- Edge detector and event timestamp capture.
    process(clk_4mhz)
    begin
        if rising_edge(clk_4mhz) then
            if reset_n = '0' then
                debounced_d   <= '0';
                zero_rise     <= '0';
                zero_fall     <= '0';
                timestamp_reg <= (others => '0');
            else
                zero_rise <= '0';
                zero_fall <= '0';

                if debounced = '1' and debounced_d = '0' then
                    zero_rise      <= '1';
                    timestamp_reg <= time_cnt;
                elsif debounced = '0' and debounced_d = '1' then
                    zero_fall      <= '1';
                    timestamp_reg <= time_cnt;
                end if;

                debounced_d <= debounced;
            end if;
        end if;
    end process;

    debounced_out <= debounced;
    timestamp     <= timestamp_reg;

end architecture;
