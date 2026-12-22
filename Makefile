# Điểm vào duy nhất của dự án (notes/infra_plan.md P0.6). Gõ `make help`.
# Mọi lệnh đọc manifest rtl/<ip>/<ip>.yml qua util/ipgen (D24) — không liệt kê file ở đây.
SHELL  := /bin/bash
ENV    := source env.sh >/dev/null &&
PY     := python3
IP     ?=
SUITE  ?= regress
SIM    ?=
CONFIG ?=
FIX    ?=

.DEFAULT_GOAL := help
.PHONY: help ips gen check lint sim regress mutate test-util mutate-reggen mutate-diagram diagrams tools syn-fpga docs hooks clean fw fw-gen fw-test fw-mutate

help:  ## In danh sách lệnh
	@echo "Dùng: make <lệnh> [IP=<ip>] [SUITE=smoke|regress|full] [SIM=icarus|verilator] [CONFIG=<cfg>]"
	@grep -hE '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | sed -E 's/:.*## /\t/' | awk -F'\t' '{printf "  %-11s %s\n", $$1, $$2}'

ips:  ## Liệt kê IP (tên, phiên bản, trạng thái)
	@$(ENV) $(PY) util/ipgen/ipgen.py list

gen:  ## Sinh lại mọi file từ manifest (.f, .dir-locals.el)
	@$(ENV) $(PY) util/ipgen/ipgen.py gen

check:  ## Kiểm manifest + mọi file sinh ra còn khớp nguồn + hình sơ đồ + phiên bản tool + test của util
	@$(ENV) $(PY) util/ipgen/ipgen.py validate && $(PY) util/ipgen/ipgen.py check && \
	  $(PY) util/diagram/dgm.py check --all && \
	  bash util/check_tools.sh && $(PY) -m pytest -q -p no:cacheprovider util

lint:  ## Lint RTL (Verilator -Wall + Verible lowRISC + format). FIX=1 để tự định dạng
	@$(ENV) $(PY) util/flow/lint.py $(IP) $(if $(FIX),--fix-format)

sim:  ## Mô phỏng một IP: make sim IP=sha256_engine [SUITE=..] [SIM=..] [CONFIG=..] [TEST="t1 t2"]
	@test -n "$(IP)" || { echo "cần IP=<ip>"; exit 2; }
	@$(ENV) $(PY) util/flow/simflow.py sim $(IP) --suite $(SUITE) $(if $(SIM),--sim $(SIM)) $(if $(CONFIG),--config $(CONFIG)) $(foreach t,$(TEST),--test $(t))

regress:  ## Chạy SUITE (mặc định regress) cho mọi IP có dv/<ip>/<ip>_tests.yml
	@$(ENV) $(PY) util/flow/simflow.py regress --suite $(SUITE)

mutate:  ## Mutation test: make mutate IP=sha256_engine [ID="M1 M2"] [NOFF=1: chạy hết test, không dừng sớm]
	@test -n "$(IP)" || { echo "cần IP=<ip>"; exit 2; }
	@$(ENV) $(PY) util/flow/simflow.py mutate $(IP) $(foreach i,$(ID),--id $(i)) $(if $(NOFF),--no-fail-fast)

mutate-reggen:  ## Mutation test cho generator thanh ghi (util/reggen/mutants.yml)
	@$(ENV) $(PY) util/reggen/mutate.py

diagrams:  ## Sinh lại mọi hình sơ đồ (.svg, .drawio, .png) từ *.dgm.yml (D82). Một hình: make diagrams F=đường/dẫn.dgm.yml
	@$(ENV) $(PY) util/diagram/dgm.py gen $(if $(F),$(F),--all)

mutate-diagram:  ## Mutation test cho bộ vẽ sơ đồ (util/diagram/mutants.yml)
	@$(ENV) $(PY) util/diagram/mutate.py

tools:  ## Kiểm phiên bản tool so với tools/versions.yml
	@bash util/check_tools.sh

syn-fpga:  ## Tổng hợp Quartus so sánh cùng điều kiện (fpga/de0-nano/synth_compare)
	@$(ENV) bash fpga/de0-nano/synth_compare/run.sh

fw-gen:  ## Sinh lại hằng số giao thức nạp UART (fw/common/boot_proto.h, sw/pc_app/boot_proto.py) từ boot_proto.yml
	@$(ENV) $(PY) util/bootprotogen.py gen

fw:  ## Dựng firmware (bootloader, selftest, rom_dev.hex, rom_demo.hex) vào build/fw; tham số: SYS_CLK_HZ= ROM_BYTES= ...
	@$(ENV) $(PY) util/bootprotogen.py check && $(MAKE) --no-print-directory -C fw

fw-test:  ## pytest của firmware: romgen, bootprotogen, boot_tool trên mô hình Python và bootloader C chạy trên máy chủ
	@$(ENV) $(PY) -m pytest -q -p no:cacheprovider util/test_romgen.py util/test_bootprotogen.py sw/pc_app

fw-mutate:  ## Mutation test cho bootloader (fw/boot/test/mutants.yml): make fw-mutate [ID="M1 M2"]
	@$(ENV) $(PY) util/fw_mutate.py $(foreach i,$(ID),--id $(i))

docs:  ## Sinh lại mọi *_spec.pdf từ *_spec.md
	@$(ENV) find docs vendor \( -name SPEC.md -o -name '*_spec.md' \) -not -path '*/vendor/*/*/*' -print0 | xargs -0 -r bash docs/templates/spec/build_pdf.sh

hooks:  ## Cài git pre-commit hook
	@bash util/install_hooks.sh

clean:  ## Xóa build/ (giữ results/)
	rm -rf build
