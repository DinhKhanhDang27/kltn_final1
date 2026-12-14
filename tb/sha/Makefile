# Chạy:  make                      → test sha256_core (Icarus)
#        make TB=engine            → test sha256_engine (padder + core)
#        make SIM=verilator MONTE=1 → thêm Monte Carlo NIST cho core
#        make TB=engine DOUBLE_BUF=0 → engine không có bộ đệm ghép (ablation D18)
SIM ?= icarus
TB  ?= core
DOUBLE_BUF ?= 1
export DOUBLE_BUF
TOPLEVEL_LANG = verilog
RTL = $(abspath ../../rtl/sha)
VERILOG_SOURCES = $(RTL)/sha256_pkg.sv $(RTL)/sha256_core.sv $(RTL)/sha256_padder.sv $(RTL)/sha256_engine.sv
ifeq ($(SIM),icarus)
COMPILE_ARGS += -g2012
endif
ifeq ($(TB),engine)
ifeq ($(SIM),icarus)
COMPILE_ARGS += -Psha256_engine.DOUBLE_BUF=$(DOUBLE_BUF)
else
EXTRA_ARGS += -GDOUBLE_BUF=$(DOUBLE_BUF)
endif
endif
TOPLEVEL = sha256_$(TB)
COCOTB_TEST_MODULES = test_sha256_$(TB)
SIM_BUILD ?= sim_build_$(SIM)_$(TB)_db$(DOUBLE_BUF)
include $(shell cocotb-config --makefiles)/Makefile.sim
