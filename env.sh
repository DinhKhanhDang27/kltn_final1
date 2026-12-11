# Nạp môi trường cho dự án: source env.sh
export MAMBA_ROOT_PREFIX=$HOME/tools/mamba
export PATH=$HOME/tools/mamba/envs/soc/bin:$HOME/tools/xpack-riscv-none-elf-gcc-15.2.0-1/bin:$HOME/altera/24.1std/quartus/bin:$HOME/altera/24.1std/questa_fse/bin:$PATH
export PDK_ROOT=$HOME/.ciel
export PDK=sky130A
# oss-cad-suite (yosys/sby/eqy) — đặt CUỐI PATH để không đè iverilog/verilator của env soc (cocotb)
export PATH=$PATH:$HOME/tools/oss-cad-suite/bin
