# Nạp môi trường cho dự án: source env.sh
export MAMBA_ROOT_PREFIX=$HOME/tools/mamba
# Python env 'soc': cocotb, openlane (python), ciel, iverilog, verilator
export PATH=$HOME/tools/mamba/envs/soc/bin:$HOME/tools/xpack-riscv-none-elf-gcc-15.2.0-1/bin:$PATH
# Nix (OpenLane2: nix run github:efabless/openlane2/2.3.10 -- ...)
export PATH=/nix/var/nix/profiles/default/bin:$PATH
# Quartus Prime Lite 24.1 (CHƯA CÀI — sửa đường dẫn sau khi cài, mặc định ~/altera_lite/24.1std)
QL=$HOME/altera_lite/24.1std
[ -d "$QL" ] && export PATH=$QL/quartus/bin:$QL/questa_fse/bin:$PATH
export SALT_LICENSE_SERVER="$HOME/.altera.quartus/questa_lic.dat"
# PDK
export PDK_ROOT=$HOME/.ciel
export PDK=sky130A
# oss-cad-suite (yosys/sby/eqy) — đặt CUỐI PATH để không đè iverilog/verilator của env soc
export PATH=$PATH:$HOME/tools/oss-cad-suite/bin
export PATH=$PATH:$HOME/tools/sv2v/sv2v-Linux
# Node.js (bộ vẽ sơ đồ util/diagram dùng elkjs; cài bằng nvm) — lấy bản mới nhất có sẵn
NODE_BIN=$(ls -d "$HOME"/.nvm/versions/node/*/bin 2>/dev/null | sort -V | tail -1)
[ -n "$NODE_BIN" ] && export PATH=$PATH:$NODE_BIN
# Verible (tools/versions.yml): lint và định dạng
VB=$(ls -d "$HOME"/tools/verible-*/bin 2>/dev/null | head -1)
[ -n "$VB" ] && export PATH=$PATH:$VB
# Vivado 2023.2 (xsim + UVM 1.2 cho dv/<ip>, D115) — cuối PATH để không đè tool khác
VIVADO_BIN=$HOME/Applications/xilinx/Vivado/2023.2/bin
[ -d "$VIVADO_BIN" ] && export PATH=$PATH:$VIVADO_BIN
