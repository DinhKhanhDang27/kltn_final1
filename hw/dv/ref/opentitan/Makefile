# Icarus treo (vòng lặp delta) với file sv2v của OpenTitan → dùng Verilator
SIM ?= verilator
EXTRA_ARGS += -Wno-fatal -Wno-lint -Wno-style
TOPLEVEL_LANG = verilog
MM ?= 0
VERILOG_SOURCES = $(abspath ../../../../fpga/de2-115/synth_compare/conv/ot_sha2_mm$(MM).v)
ifeq ($(MM),1)
EXTRA_ARGS += -GMultimodeEn=1
endif
SIM_BUILD = sim_build_mm$(MM)
TOPLEVEL = prim_sha2
COCOTB_TEST_MODULES = test_ot_prim_sha2
include $(shell cocotb-config --makefiles)/Makefile.sim
