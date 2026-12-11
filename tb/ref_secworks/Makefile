SIM ?= icarus
TOPLEVEL_LANG = verilog
S = $(abspath ../../docs/references/opensource/secworks_sha256/src/rtl)
VERILOG_SOURCES = $(S)/sha256_core.v $(S)/sha256_w_mem.v $(S)/sha256_k_constants.v
TOPLEVEL = sha256_core
COCOTB_TEST_MODULES = test_secworks
include $(shell cocotb-config --makefiles)/Makefile.sim
