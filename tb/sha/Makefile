# Chạy:  make                      → test sha256_core (Icarus)
#        make TB=engine            → test sha256_engine (padder + core)
#        make SIM=verilator MONTE=1 → thêm Monte Carlo NIST cho core
SIM ?= icarus
TB  ?= core
TOPLEVEL_LANG = verilog
RTL = $(abspath ../../rtl/sha)
VERILOG_SOURCES = $(RTL)/sha256_pkg.sv $(RTL)/sha256_core.sv $(RTL)/sha256_padder.sv $(RTL)/sha256_engine.sv
ifeq ($(SIM),icarus)
COMPILE_ARGS += -g2012
endif
TOPLEVEL = sha256_$(TB)
COCOTB_TEST_MODULES = test_sha256_$(TB)
SIM_BUILD = sim_build_$(SIM)_$(TB)
include $(shell cocotb-config --makefiles)/Makefile.sim
