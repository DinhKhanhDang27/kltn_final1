# Kế hoạch hạ tầng dự án chuẩn (brainstorm 2026-12-14)

**Mục tiêu:** trước khi viết thêm IP (HMAC keyring, cluster, AXI, DMA, MAC...), dựng một bộ khung chung để mọi IP đều:
1. đặt tên giống nhau;
2. có **một nguồn duy nhất** cho danh sách file, thanh ghi và memory map;
3. lint, mô phỏng, regression, mutation, tổng hợp FPGA/ASIC đều chạy bằng **một lệnh**;
4. mọi con số trong báo cáo đều truy được về commit, phiên bản tool và lệnh đã chạy.

Hiện có 1 IP (sha256), nên chuyển đổi bây giờ là rẻ nhất. Càng nhiều IP, chi phí sửa càng tăng tuyến tính.

---

## 1. Hiện trạng và lỗ hổng

| # | Hạng mục | Hiện trạng | Vấn đề |
|---|---|---|---|
| G1 | Đặt tên | `clk`, `rst_n`, `s_tvalid`, `S_IDLE`, `DOUBLE_BUF` | Không theo lowRISC (chuẩn mà Ibex và OpenTitan đang dùng); khi ghép với Ibex/pulp sẽ có hai kiểu tên lẫn nhau |
| G2 | Danh sách file nguồn | Liệt kê tay ở **3 chỗ**: `tb/sha/Makefile`, `synth_compare/run.sh`, `mutation.sh` | Thêm file mới phải nhớ sửa cả 3 chỗ; không có `.f` |
| G3 | Cấu trúc thư mục | `rtl/sha`, `tb/sha`, `fpga/de0-nano/synth_compare`, `sw/` | Một IP nằm rải ở nhiều nơi; không có chỗ cố định cho lint/doc/syn của từng IP |
| G4 | Lint / format | Lint chạy tay, không có file cấu hình, không có waiver | Không kiểm soát được cảnh báo; mỗi file định dạng một kiểu |
| G5 | Wrapper / top | Chưa có; sẽ phải viết tay hàng trăm dòng nối cổng | Dễ nối sai, khó bảo trì khi đổi cổng |
| G6 | Thanh ghi, memory map | Viết tay trong `docs/system/soc_spec.md` (trước đây `soc_spec.md`) | RTL, C header và tài liệu sẽ lệch nhau |
| G7 | Danh sách test, mutant | Nằm trong code Python và bash | Không có bảng "IP nào, test nào, trạng thái gì" |
| G8 | Phiên bản tool | `env.sh` chỉ đặt PATH | Không ghi lại, không kiểm tra phiên bản → khó tái tạo kết quả |
| G9 | Kết quả đo | Các file `results.csv` rời rạc | Không gắn với commit hay phiên bản tool |
| G10 | Git | Không có hook, `.editorconfig`, quy ước commit | File sinh tự động (PDF, `.f`) có thể lệch với nguồn mà không ai biết |

## 2. Cần dựng gì

### P0 — bắt buộc trước khi làm tiếp dự án

| # | Hạng mục | Nội dung | Kết quả |
|---|---|---|---|
| P0.1 | **Guide đặt tên và viết mã** | Dựa trên lowRISC (đã tải về và đối chiếu bản gốc) + quy ước riêng cho bus, wrapper, test, git | `docs/guidelines/naming_and_coding.md` (**bản nháp đã viết**, chờ duyệt) |
| P0.2 | **Cấu trúc thư mục theo IP** | Mỗi IP một thư mục chứa đủ mọi thứ (xem §3). Chuyển sha256 sang cấu trúc mới | `rtl/<ip>/`, `dv/<ip>/`, `docs/ip/<ip>/` (D105) |
| P0.3 | **Manifest IP + `.f`** (D24) | Mỗi IP có `<ip>.yml` tự định nghĩa: danh sách file, dependency, tham số, giao tiếp, clock/reset, phiên bản, trạng thái. Có JSON Schema để kiểm tra. Generator `util/ipgen/` sinh `<ip>.f` và danh sách nguồn cho Quartus, Yosys, OpenLane, cocotb; generator có test riêng. Vendor (Ibex, pulp) được tham chiếu qua mục `vendor`, danh sách file resolve một lần rồi lưu vào file khóa | `<ip>.yml`, `<ip>.f`, `util/ipgen/` |
| P0.4 | **Emacs verilog-mode** | `.dir-locals.el` (thư viện: mọi `rtl/<ip>` + vendor, regexp typedef, không tab, thụt lề 2). `util/vauto.sh`: chạy emacs batch AUTO rồi verible-format. **Đã chạy thử** trên `sha256_engine`: cổng enum được khai báo đúng, chạy 2 lần ra kết quả giống hệt | `.dir-locals.el`, `util/vauto.sh` |
| P0.5 | **Lint + format** | Verilator `-Wall` + Verible lint (bộ luật theo lowRISC). `.verible_format` cố định các tham số định dạng. Waiver đặt theo IP (`lint/<ip>.vlt`), mỗi waiver ghi lý do | `make lint` sạch |
| P0.6 | **Một điểm vào duy nhất** | `Makefile` ở gốc repo: `make help`, `lint`, `sim IP= SIM=`, `regress`, `mutate IP=`, `syn-fpga IP=`, `syn-asic IP=`, `docs`, `check` (kiểm mọi file sinh tự động còn khớp nguồn). Test và mutant khai báo trong `dv/tests.yml`, `dv/mutants.yml` | `make regress` chạy mọi IP |
| P0.7 | **Cố định phiên bản tool** | `tools/versions.yml` (Quartus, Verilator, Icarus, cocotb, sv2v, Verible, FuseSoC, GCC, OpenLane, PDK, pandoc, typst, emacs...). `util/check_tools.sh` báo lỗi nếu lệch phiên bản. Xuất `environment.yml` của env `soc` | Tái tạo được trên máy khác |
| P0.8 | **Kết quả truy vết được** | `results/<flow>/<ip>/summary.csv`: mỗi dòng có commit, phiên bản tool, lệnh, thời điểm. `util/collect_results.py` sinh bảng cho báo cáo | Mọi số trong báo cáo đều có nguồn |
| P0.9 | **Git** | Quy ước commit `[ip] ...`; `.editorconfig`, `.gitattributes`; pre-commit hook (lint file đã đổi, kiểm format, kiểm file sinh tự động còn khớp nguồn, chặn file nhị phân lớn) | `util/install_hooks.sh` |
| P0.10 | **Chuyển đổi sha256 + chứng minh không đổi** | Đổi tên theo P0.1, FSM thành 2 process. Chạy lại toàn bộ: NIST, Monte Carlo, 7 test engine × 2 cấu hình, mutation, tổng hợp Quartus. **Yêu cầu:** digest, số cycle (65/81) giống hệt; LE/Fmax ghi lại (có thể dao động nhẹ) | IP mẫu đầu tiên đúng chuẩn |

### P1 — trước giai đoạn bus và ngoại vi

| # | Hạng mục | Nội dung |
|---|---|---|
| P1.1 | **Thanh ghi từ một nguồn** (D25) | `rtl/<ip>/<ip>_regs.yml` → generator tự viết sinh `<ip>_reg_pkg.sv`, `<ip>_reg_top.sv` (APB), `<ip>_regs.h`, bảng trong SPEC. Generator phải có testbench riêng (RO/RW/W1C, giá trị reset, PSLVERR) và mutation test |
| P1.2 | **Cấu hình SoC từ một nguồn** | `rtl/top_fpga/top_fpga.yml`: memory map, IRQ, clock, danh sách instance → sinh `top_fpga_pkg.sv`, `soc_map.h`, phần MEMORY của linker script và bảng trong spec |
| P1.3 | **Package giao tiếp bus** | Vendor `pulp-platform/axi` (D19) + kiểu struct AXI/APB/AXIS dùng chung; quy tắc valid/ready |
| P1.4 | **Clock, reset, CDC** | Quy tắc: reset bất đồng bộ đặt, đồng bộ nhả; mọi tín hiệu qua miền clock khác phải đi qua cell đồng bộ trong `rtl/prim_*`; liệt kê mọi đường CDC |
| P1.5 | **Kế hoạch kiểm chứng** | `dv/vplan.yml`: tính năng → test → trạng thái; coverage của Verilator; báo cáo regression |

### P2 — làm sau

| # | Hạng mục |
|---|---|
| P2.1 | Sinh project Quartus (`.qsf`) từ manifest `.yml` thay cho viết tay |
| P2.2 | Cấu hình OpenLane cho từng block và cho top ASIC, sinh từ manifest `.yml` + `.sdc` |
| P2.3 | Hình vẽ có file nguồn: waveform bằng WaveDrom (JSON → SVG), block diagram SVG kèm file nguồn |
| P2.4 | CI (khi có remote GitHub): chạy `make check regress` mỗi lần push |

## 3. Cấu trúc thư mục đề xuất (P0.2)

```text
project_sha256_soc/
├── Makefile                 # điểm vào duy nhất: make help
├── .dir-locals.el           # cấu hình Emacs verilog-mode cho cả repo
├── .editorconfig  .gitattributes  .gitignore
├── tools/versions.yml       # phiên bản tool được cố định
├── environment.yml          # env Python/conda 'soc'
├── rtl/<ip>/                # RTL của một IP (mọi loại: ip/prim/top, trường `kind` trong manifest, D105)
│   ├── <ip>.yml             # manifest: NGUỒN DUY NHẤT (file, dependency, tham số, giao tiếp, phiên bản)
│   ├── <ip>.f               # sinh từ <ip>.yml (commit vào git, make check kiểm)
│   ├── <ip>_regs.yml        # thanh ghi (nếu có) → sinh <ip>_reg_pkg.sv, <ip>_reg_top.sv, sw/include/<ip>_regs.h
│   └── *.sv                 # RTL phẳng
├── dv/<ip>/                 # <ip>_tests.yml, <ip>_mutants.yml, test_*.py, testbench, mô hình; dv/common, dv/ref
├── lint/                    # <ip>.vlt (waiver Verilator), <ip>.vbw (Verible)
├── docs/ip/<ip>/            # <ip>_spec.md + <ip>_spec.pdf (BLK-*), hình (<ip>_*.dgm.yml + svg/drawio/png sinh)
├── docs/system/             # soc_spec, boot_spec và hình
├── vendor/                  # ibex, riscv_dbg
├── sw/                      # bare-metal: lib, app, bench
├── fpga/de0-nano/             # flow Quartus (sinh từ manifest .yml), bảng chân
├── asic/                    # flow OpenLane
├── results/<flow>/<ip>/     # kết quả có commit + phiên bản tool
├── util/                    # ipgen/ (manifest + reg generator), vauto.sh, check_tools.sh, collect_results.py
└── docs/  notes/
```

## 4. Quyết định (đã chốt 2026-12-14: Q-A → D22, Q-B → D23, Q-C → D24 dùng `.yml` tự định nghĩa, Q-D → D25 generator tự viết)

| Q | Câu hỏi | Đề xuất ban đầu (xem cột chốt) |
|---|---|---|
| Q-A | Theo lowRISC hoàn toàn (`_i/_o`, `rst_ni`, `UpperCamelCase` cho tham số, FSM 2 process) và sửa sha256 ngay? | **Có.** Ibex và pulp đều theo kiểu này; sửa bây giờ chỉ đụng 4 file |
| Q-B | Cấu trúc theo IP như §3 (từ D105: `rtl/<ip>/`, `dv/<ip>/`, `docs/ip/<ip>/`)? | **Có**, giống OpenTitan, dễ trình bày trong báo cáo |
| Q-C | Nguồn duy nhất của danh sách file: FuseSoC `.core` (sinh ra `.f`) hay `.yml` tự định nghĩa? | **FuseSoC `.core`**: chuẩn của Ibex, OpenTitan, pulp; đã dùng để build Ibex; edalize sinh được project cho Verilator, Icarus, Quartus, Yosys. **Chốt: `.yml` tự định nghĩa (D24)** |
| Q-D | Công cụ sinh thanh ghi (P1.1)? | **SystemRDL + PeakRDL**: chuẩn Accellera, có công cụ sinh SV, C và tài liệu. Loại: reggen của OpenTitan (gắn với TL-UL), tự viết (tốn công). **Chốt: generator tự viết từ `.yml` (D25)** |

## 5. Ước lượng
- **P0:** khoảng 2–2,5 ngày làm việc (tăng khoảng 0,5 ngày do tự viết ipgen, D24). Việc tốn nhất là P0.10 (sửa sha256 rồi chạy lại toàn bộ kiểm chứng và tổng hợp).
- **P1:** làm dần khi vào giai đoạn bus (P1.1 và P1.2 khoảng 1 ngày).
- Trả lại: mỗi IP sau này tốn ít công hơn (wrapper tự sinh, test và tổng hợp chạy bằng một lệnh), và số liệu báo cáo có nguồn rõ ràng.

## 6. Bằng chứng đã kiểm trong buổi brainstorm
- lowRISC style guide được tải về (`docs/references/style_guides/lowrisc/`, commit `854db0b`). Các quy tắc trong guide nháp đều trích từ bản gốc, có ghi tên mục.
- Emacs 30.2 + verilog-mode `2024-03-01` chạy batch được. Pipeline AUTO + Verible ổn định: chạy 2 lần cho kết quả giống hệt. Phát hiện: đặt `verilog-typedef-regexp` trong "Local Variables" bị escape sai → phải dùng `.dir-locals.el`.
- Ibex dùng tiền tố instance `u_` (21/21) và generate `g_` (185) / `gen_` (165) → đồ án chọn `u_`, `g_`.
- Phiên bản tool có sẵn: Verible v0.0-4298, FuseSoC 2.4.3 + edalize 0.6.8. PeakRDL chưa cài.
