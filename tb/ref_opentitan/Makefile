SIM ?= icarus
TOPLEVEL_LANG = verilog
VERILOG_SOURCES = $(abspath ../../fpga/de2-115/synth_opentitan_ref/prim_sha2_mm0_conv.v)
TOPLEVEL = prim_sha2
COCOTB_TEST_MODULES = test_ot_prim_sha2
include $(shell cocotb-config --makefiles)/Makefile.sim
