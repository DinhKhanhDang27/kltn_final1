create_clock -name clk -period 20.000 [get_ports clk_i]
create_clock -name tck -period 100.000 [get_ports clk_tck_i]
set_clock_groups -asynchronous -group {clk} -group {tck}
derive_clock_uncertainty
