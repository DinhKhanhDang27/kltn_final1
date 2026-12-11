# Chạy: make            (Icarus, mặc định)
#       make SIM=verilator
#       make SIM=verilator MONTE=1   (thêm Monte Carlo NIST, ~13 triệu cycle)
SIM ?= icarus
TOPLEVEL_LANG = verilog
RTL = $(abspath ../../rtl/sha)
VERILOG_SOURCES = $(RTL)/sha256_pkg.sv $(RTL)/sha256_core.sv
ifeq ($(SIM),icarus)
COMPILE_ARGS += -g2012
endif
TOPLEVEL = sha256_core
COCOTB_TEST_MODULES = test_sha256_core
include $(shell cocotb-config --makefiles)/Makefile.sim
