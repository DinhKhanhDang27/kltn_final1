# Câu hỏi đang mở

_Đã chốt (2026-12-14): Q11 mới → D19, Q12 mới → D18, hạ tầng Q-A..Q-D → D22–D25, template SPEC + guide + Ibex small → D26._

_Q15 → D27, Q16 → D28 (2026-12-14)._
_Đã chốt: Q1–Q6 → D1–D6 · Q12 → D7 · Q7, Q8 → D8, D9 · Q9 → D10 · Q11 → D11 · Q13 → D12 · Q14 → D13 · Q15 → đã tải và đối chiếu manual board._


10. **Hạn nộp và template báo cáo** — người dùng sẽ trả lời sau.

## Việc cần làm (không phải câu hỏi)
- [x] Test RTL của reggen đã sửa (2026-12-14, phiên 03): lỗi testbench (ghi tín hiệu trong pha ReadOnly), `apb()` nay gọi `NextTimeStep()` trước. `make check` PASS, pytest 36/36.
- [x] reggen nối vào `ipgen gen/check` + mutation 13/13 (D38, phiên 03).
- [x] P1 sha256_cluster: chế độ raw cho engine (D39), SPEC v1.1.
- [ ] Chạy lại `make regress SUITE=full` cho sha256 (Verilator) và STA đường dài nhất sau D39.
- [x] P2 `prim_fifo_sync` (BLK-FIFOSYNC-001).
- [ ] TBD của prim_fifo_sync: TBD-001 bộ nhớ ASIC (FF hay OpenRAM), TBD-002 WaveDrom, TBD-003 SVA/coverage, TBD-004 scan, TBD-005 sdc, TBD-006 xóa nội dung bộ nhớ.
- [ ] Tải PDF gốc UG-20175 (hoặc bản Quartus 24.1) từ intel.com thay cho bản sao Hamburg 18.1.
- [x] P3 hợp đồng sha256_cluster (D40).
- [x] Duyệt kế hoạch P4 và chốt 5 rủi ro (D41, phiên 04); kế hoạch đã duyệt: `notes/p4_cluster_rtl_plan.md`; SPEC BLK-SHA256CL-001 v0.2; TBD-004 đóng.
- [x] P4 cài RTL (phiên 04): ingress, lane, keyring, collect, top (AUTOINST), manifest 0.2.0, lint sạch (waiver có lý do trong `lint/`), bench thăm dò 7 test PASS trên Icarus (n4, n1, n2s) và Verilator (n4, n1); SPEC v0.3 (FSM, TBD-002 đóng), D42.
- [x] P5 (phiên 04): TEST-CL1…CL9 đầy đủ, 22 test × 8 tổ hợp (Icarus, Verilator × n1/n2/n4/n2s) PASS, mutation 28/28, thông lượng n4 3,806× (D42); thêm `hw_clr` cho reggen để `soft_rst` xóa `ERR_FLAGS`/`IRQ_STATUS` (reggen mutation 15/15).
- [x] P6 (phiên 04): tổng hợp Quartus 4 cấu hình (`results/syn_fpga/cluster_summary.csv`), spec SoC v0.3, SPEC cluster v0.4. n4 = 27 086 LE, 29 M9K, 70,6 MHz.
- [x] FIFO vào 1024×36 = 4 M9K mỗi lane (đã kiểm khi tổng hợp, D41).
- [ ] **Ưu tiên tiếp:** P4–P6 cluster (kế hoạch `/home/chidat/.claude/plans/keen-swinging-hinton.md`); commit khi người dùng cho phép.
- [ ] Spec v0.3: memory map (thanh ghi cluster sau cầu AXI→APB, D33), dispatcher theo đoạn (D27/D32), hai đường vào (D37).
- [ ] Spec v0.3: cập nhật theo D26–D28 (Merkle 4 KB, NumCores, msg_tuser, cổng lệnh Ibex nối thẳng SRAM, OpenRAM, UDP checksum = 0).
- [x] Viết lại 3 SPEC (secworks, opentitan_hmac, vendor/ibex) theo template + sinh PDF.
- [x] P0 hạ tầng P0.2–P0.10 (2026-12-14).
- [ ] Cài hook (`make hooks`) sau khi commit P0.
- [x] syn-fpga chạy lại trên ef5a61c / 93ed274: số giống hệt.
- [ ] Quét seed Quartus cho engine trước/sau đổi tên (Fmax 88,7 → 84,6 MHz, logic tương đương).
- [x] SPEC BLK cho IP sha256 (D30).
- [ ] TBD trong SPEC sha256: TBD-001 (init_e không hợp lệ), TBD-002 (xóa bí mật), TBD-003 (WaveDrom), TBD-004 (SVA/coverage), TBD-005 (scan), TBD-006 (sdc).
- [x] Đề xuất v3: sửa RGMII/GMII, thêm D10–D13.
- [x] Bộ tool OpenLane2 qua Nix: smoke test PASS.
- [x] Quartus Prime Lite 24.1 đã cài (2026-12-11), compile blink test OK (lúc đó cho EP4CE115; nay phải compile lại cho EP4CE22F17C6, D107), hết lỗi "evaluation expired".
- [ ] Cài udev rule cho USB-Blaster (cần sudo) + nạp thử blink_test khi có board. DE0-Nano không có UART: nạp và quan sát qua JTAG (D107).
- [x] Spec v0.2: đã cập nhật theo D14–D17 (2026-12-11).
- [ ] Review spec v0.2, chốt các mục [TBD] trong mục 13 (frame_id trong AXIS, SRAM ASIC, outstanding OBI→AXI, UDP checksum, Zbb, tốc độ gửi UDP của Python).
- [x] `sha256_padder` + `sha256_engine` (AXIS), testbench + mutation 5/5, so sánh với OpenTitan (2026-12-11).
- [x] Tối ưu diện tích engine (D18, session 02).
- [ ] (Phụ) secworks `sha256_core_with_final_padding`: chưa điều khiển đúng được → chưa có số cycle.
- [x] SHA-256 phần mềm trên Ibex + hello world (D20, session 02).
- [x] Cấu hình Ibex cho SoC: `small` (D26).
- [ ] Spike: không có trong PATH, chỉ có mã nguồn `~/tools/riscv-isa-sim-ibex_cosim` (chưa build). Build khi cần cosim.
- [ ] HMAC keyring, dispatcher, cluster N_CORES.
- [ ] Đo công suất PC bằng RAPL (cần sudo, lệnh đã đưa cho người dùng) để thay cho ước lượng theo TDP.
- [ ] Đo sớm tốc độ gửi UDP của Python (~40k gói/s) cho chế độ 720p/webcam.
- [ ] Đề xuất v4 (docx): cập nhật D14–D17, khi người dùng yêu cầu.
- [x] REQ-PPA-001: người dùng chọn nới ngưỡng lên ≤ 25% LE (D45, 2026-12-14); không tối ưu RTL lúc này.
- [ ] Tối ưu diện tích cluster khi tổng LE của SoC vượt ngân sách (D45): ipad/opad của keyring vào M9K, bỏ mux 8:1 × 256 bit mỗi lane, hàng đợi job sâu 2, che digest lỗi bằng enable, `DoubleBuf = 0` (chậm ≈ 20%). Ước tính xuống ≈ 18% nếu không giảm thông lượng. (Opus — plan mode)
- [x] Bỏ hoãn lệnh key (D46, 2026-12-14): đã bỏ trong ingress/collect, test và mutant M29 thay thế mutant tương đương.
- [ ] Thêm `util/vauto.sh --check` vào `make check` (đề xuất trong phiên 04; chờ người dùng xác nhận).
- [ ] Wrapper cho IP vendor (Ibex, pulp axi) viết bằng AUTOINST khi tích hợp SoC; chốt mức bọc ở plan mode.
- [ ] REQ-CFG-001: chưa kiểm bằng mô phỏng việc từ chối tham số sai lúc elaborate.
- [ ] TBD còn lại của sha256_cluster: TBD-001 (OpenRAM), TBD-005 (SVA/coverage), TBD-006/007 (scan, sdc), TBD-008 (xóa bí mật); các mục ASIC hoãn sang PD (D44).
- [ ] Thứ tự IP tiếp theo (D44): vendor `pulp-platform/axi` → DMA → SDRAM controller → ghép SoC → MAC+UDP → VGA/SD → nạp board.
- [ ] SYSDBG (D47): vendor `pulp-platform/riscv-dbg`, chốt giao diện virtual JTAG ↔ DTM, bridge OpenOCD, thêm master vào crossbar và memory map debug trong spec SoC. (Opus — plan mode)
- [ ] Làm song song UART, GPIO, Timer, SYSCTRL (APB slave dùng reggen): plan mode chốt bản đồ thanh ghi, IRQ, địa chỉ, dải số quyết định; sau đó 4 subagent Sonnet trong worktree riêng. (Opus — plan mode, rồi Sonnet)
- [x] **Hai spec** (2026-12-15, D81): `docs/system/soc_spec.md` (BLK-SOC-001 v0.5, 40 trang) và `docs/system/boot_spec.md` (BLK-BOOT-001 v0.1, 29 trang), có PDF. Chưa có RTL SoC nên mọi mục kết quả ghi "Chưa có".
- [x] (đã xong 2026-12-15) Gỡ `hw_re` giả của TIMER (`WDT_BADPET`) và SYSCTRL (`ID`) + waiver lint; chạy lại regress (quy tắc 6).
- [ ] Sau gộp chưa chạy: `make sim SUITE=full`, `make mutate` cho UART/GPIO/TIMER/SYSCTRL/SYSDBG; tổng hợp Quartus (LE/Fmax) cho 5 IP; chốt `status` trong manifest (TIMER ghi `verified`, SYSDBG `draft`).
- [ ] SYSDBG theo D80: thiết kế `dmi → AXI`, TAP thật cho ASIC, giữ CPU ở reset để nạp qua JTAG, công cụ Python phía PC, thử qua `sld_virtual_jtag` trên board; quyết định số phận mã vendor riscv-dbg và bench DM (hiện giữ làm tùy chọn); hạ tầng `util/ipgen`, `lint`, `simflow` cho file vendor và file chỉ-FPGA nếu còn dùng.
- [ ] Kiểm tích hợp khi ghép SoC: SYSCTRL phải reset cả TIMER sau watchdog bite (`wdt_rst_o` là mức giữ tới reset); `wdt_pause_i` đồng bộ với `clk_i`; `wdt_rst_i` và `ndmreset_i` phải tự hạ khi nguồn bị reset (ASM-003 của SYSCTRL); `rst_por_ni` nhả đồng bộ do chip top bảo đảm.
- [ ] Đề xuất chờ người dùng: cổng kiểm tra Yosys "sẵn sàng cho ASIC" (D59), không làm P&R.
- [ ] Kế hoạch ghép SoC tối thiểu (plan mode): vendor `pulp-platform/axi` (D57), `axi_interconnect_wrapper`, `ibex_wrapper`, `apb_interconnect_wrapper`, BootROM + SRAM, bootloader UART, CLINT/PLIC (đánh giá vendor), `top_fpga`, `chip_de0nano`.
- [ ] TBD của UART/GPIO/TIMER/SYSCTRL/SYSDBG: số LE/Fmax, SVA/coverage, waveform WaveDrom, driver C (UART), khóa ghi theo cờ cho TIMER `lock` (reggen chưa hỗ trợ), GPIO `DATA_OUT` gộp một thanh ghi (TBD-006 của GPIO, cần reggen).
- [ ] Cập nhật README tham khảo: thêm `opentitan_uart`, `opentitan_gpio`, `opentitan_aon_timer`, `opentitan_rstmgr`, `riscv_dbg` vào `docs/references/opensource/README.md`; thêm RISC-V Debug Spec 0.13.2 vào `docs/references/README.md` (dòng đề xuất nằm trong báo cáo từng agent; mỗi IP có `SPEC.md` trong thư mục của nó).
- [ ] Khác: Q10 hạn nộp/template báo cáo; module USB-UART ngoài (tùy chọn, GPIO_0); udev USB-Blaster; đo tốc độ gửi UDP của Python.
- [ ] **SYSCTRL cần sửa (TBD-BOOT-001, TBD-SOC-011):** thêm thanh ghi giữ CPU ở reset và đầu ra `rst_cpu_no` cho đường nạp JTAG; viết lại mục 8.2 theo cầu JTAG → AXI (D80) và quyết định cầu có phát yêu cầu reset không (TBD-SOC-010).
- [ ] Việc còn mở của hai spec: TBD-SOC-001…015 (BLK-SOC-001) và TBD-BOOT-001…010 (BLK-BOOT-001), trong đó cần sớm: tải RISC-V ISA vào `docs/references/` (SOC-001), manifest `top_*.yml` để sinh bản đồ địa chỉ (SOC-002), ngân sách LE/M9K toàn SoC (SOC-003), kiểm khởi tạo M9K bằng `$readmemh` và cập nhật không tổng hợp lại ở Quartus 24.1 (BOOT-009), đo tốc độ gửi UDP của Python (SOC-012).
- [ ] Mục mới cần hiện thực khi viết firmware: `fw/` (crt0, linker script, bootloader, thư viện), `util/romgen.py`, `sw/pc_app/boot_tool.py`, `boot_proto` sinh từ một nguồn (TBD-BOOT-005).
- [x] util/diagram: 33/33 mutant bị bắt, `make check lint` sạch (2026-12-15). Còn: kiểm `.drawio` bằng draw.io thật, xem từng trang PDF mới, thêm mutant riêng cho `DGM-PIN` (trùng đoạn mã với `DGM-LABEL`). (Sonnet)
- [x] Đã commit phần 4 thành 6 nhóm (2026-12-15).
- [ ] Dùng phong cách Sapphire cho mọi hình mới: một hình gộp, khối ngoài nằm ngoài khung SoC, thanh bus dài (người dùng yêu cầu 2026-12-15).
- [ ] D83: `apb_interconnect_wrapper` chỉ gồm cầu AXI→APB và bộ giải mã; spec SoC mục 11 vẫn ghi khối này chứa ngoại vi và gom ngắt, cần tách (ngoại vi và gom ngắt đặt ở `top_*`) khi viết kế hoạch ghép SoC. (Opus — plan mode)
- [ ] Đường dữ liệu vào cluster cho SoC tối thiểu: adapter AXI→AXIS do CPU đẩy dữ liệu hay làm DMA sớm hơn D44. (Opus — plan mode)
- [x] Sửa spec SoC theo D84–D91 (2026-12-15): BLK-SOC-001 v0.8, PDF 48 trang, 3 hình sinh lại.
- [ ] IP mới: `intmap` (bộ file đầy đủ, reggen, nối `irq_fast_i`, D86/D90); crossbar tự viết cấu hình hóa bằng tham số (D85/D90, TEST-SOC-012, formal SBY); DMA làm trước lần chạy board (D89, TBD-SOC-018); cầu OBI→AXI tự viết (D84). (Opus — plan mode cho từng khối, rồi Sonnet)
- [ ] Sửa IP: TIMER thêm chế độ 64 bit ghép TIMER0+TIMER1 và cổng `irq_timer_o` (D91, TBD-SOC-016; chạy lại `full` + mutation); SYSCTRL thêm giữ CPU ở reset và `rst_cpu_no` (D87, TBD-SOC-011); cầu JTAG→AXI có bit yêu cầu reset nối `ndmreset_i` (D88, REQ-DBG-003). (Opus — plan mode, rồi Sonnet)
- [ ] Còn mở cho plan mode: bộ phân xử, DECERR nội bộ và tổ hợp DV của crossbar; phạm vi DMA (kênh, scatter-gather, `MEM2STREAM` trước); ngân sách LE/M9K toàn SoC (TBD-SOC-019); bit reset của cầu JTAG là xung hay mức giữ. Chưa tối ưu cluster (D45, D89).
- [x] (2026-12-15) Chốt D92–D96 (reset JTAG xung tự xóa, crossbar round-robin + một slave mỗi hướng, DMA tối giản, thanh ghi DMA S4 qua reggen, BFM `cocotbext-axi` 0.1.28 đã cài và thử PASS); spec SoC v0.9.
- [ ] **D97: làm FPGA trước.** Mọi việc ASIC tạm hoãn, danh sách ở `notes/asic_deferred.md` (đọc lại khi tạo project ASIC). Các mục cũ trong file này nói về ASIC (TBD OpenRAM/scan, cổng Yosys, udev…) coi như thuộc danh sách đó.
- [ ] Tiếp theo theo plan `/home/chidat/.claude/plans/ch-t-b-ph-n-x-pure-dewdrop.md`: `simflow` hỗ trợ `expect: elab_fail` (Sonnet) → `prim_arb_rr` (Sonnet) → `axi_xbar` (Sonnet; review Opus) → so sánh `verilog-axi` (Sonnet) → `axi_apb_bridge` + DMA (Opus duyệt SPEC, rồi Sonnet).
- [ ] (phiên 07) Tổng hợp Quartus cho `ibex_wrapper`: `sv2v` lỗi trên mã vendor Ibex (TBD-007 của SPEC).
- [ ] (phiên 07) `fpga/de0-nano/synth_ip/` có file build (kể cả `.sof`) bị commit nhầm từ trước; cân nhắc `git rm --cached`.
- [ ] (phiên 07) Cập nhật spec SoC theo thực tế RTL mới (intmap, TIMER 64 bit, SYSCTRL `CPU_CTRL`, xbar, DMA).
- [ ] **Giao cuối (người dùng yêu cầu 2026-12-19):** tài liệu hướng dẫn nạp FPGA và sử dụng (docx + pdf, chi tiết): cách nạp `.sof` bằng Quartus Programmer/USB-Blaster, giao diện (LED, SW, KEY, UART console, menu bộ nạp, ứng dụng PC), cách dùng từng chế độ (nạp qua UART / chạy ứng dụng nhúng / selftest / băm video), kết quả mong đợi. Phần chưa chạy trên board phải ghi rõ là "dự kiến (expected)", không ghi như đã kiểm chứng; tác giả Phạm Chí Đạt. Viết sau khi firmware và test mức SoC xong. (Sonnet)
- [ ] (phiên 08) Mâu thuẫn còn lại trong spec: `docs/system/soc_arch.dgm.yml` ghi DMA "scatter-gather" và "4 master × 6 slave"; bảng CFG-FPGA trong `soc_spec` ghi "DMA 4 kênh" (D94 là một kênh); `boot_spec` ghi `nco = 2416` ở 50 MHz trong khi bitstream chạy 40 MHz (D106). (Sonnet)
- [ ] (phiên 08) Chưa có test mức SoC cho: ngắt UART/GPIO, `gpio_in`, watchdog, truy cập S2/slot 3–5 (DECERR/pslverr); `axi_null_slave`, `apb_interconnect_wrapper`, `chip_de0nano` chưa có testbench riêng. (Sonnet)
- [ ] (phiên 08) Log UART của selftest chưa lưu vào `results/sim/top_fpga/`; các dòng mô phỏng/Quartus trong `results/` ghi commit `96d02b4-dirty`. Chạy lại một lần trên commit sạch khi cần số liệu đưa vào báo cáo. (Sonnet)
- [ ] (phiên 08) Thử tối ưu Ibex để đạt 50 MHz (seed Quartus, PHYSICAL_SYNTHESIS) hoặc chấp nhận 40 MHz (D106); tổng hợp `soc_50_dev` để có số thật. (Opus — plan mode)
- [ ] (phiên 08) Nạp board thật: udev USB-Blaster, cáp UART; sau đó giai đoạn 2: SDRAM, MAC+UDP, VGA, SD, ứng dụng video.

- [ ] (phiên 09, D107) Sau khi đổi sang DE0-Nano: chạy `make gen check lint` và regress trên máy đủ toolchain; sinh lại `.f`, header thanh ghi, hình `.svg/.png` (`chip_de0nano_block`, `top_fpga_irq_rst`, `boot_flow`) và PDF (`make diagrams docs`); sửa `fw/Makefile`, linker script, `host_board.py` cho SRAM 16 KB; tổng hợp Quartus cho EP4CE22 (NumCores = 1); sửa `env.sh` nếu Quartus 24.1 ở đường khác. (Sonnet)
- [ ] (phiên 09, D107) Thiết kế và cài cầu `dmi_axi` (D108) + `sw/pc_app/jtag_tool.py` + console qua JTAG (kế hoạch ở `~/.claude/plans/`); soc_spec, boot_spec còn nhắc Ethernet/VGA/SD (không có trên DE0-Nano) cần rà lại phạm vi. (Opus — plan mode)
- [x] (phiên 10) Mutate, regress/full, sơ đồ, PDF, mục JTAG trong mã hướng dẫn, D111 — đã xong 2026-12-22.
- [ ] (phiên 10) FPGA còn 2 % LE (21 807/22 320): quyết định cách thêm IP mới (bỏ bớt, giảm cấu hình). `dmi_rst_no`, timeout bus của `dmi_axi` còn mở (TBD-001, TBD-005). (Opus — plan mode)
- [ ] (phiên 10) Dựng lại DOCX/PDF `docs/guides` (cần python-docx + LibreOffice). (Sonnet)
- [ ] (phiên 10, D113) Chốt: còn cần HMAC không; chế độ VIDEO giữ hay bỏ; có cần SDRAM không; sửa phạm vi trong CLAUDE.md, 00_overview, soc_spec; xác nhận với giảng viên. (Opus — plan mode)

- [ ] (phiên 11, D115) Cập nhật chương kiểm chứng và ma trận truy vết của 17 SPEC, `CLAUDE.md` mục 4 và 7, chú thích trong `rtl/sysdbg/sysdbg.sv` và `rtl/sysctrl/sysctrl.yml` theo UVM; sinh lại PDF. (Sonnet)
- [ ] (phiên 11) Chạy hết mutant còn lại dưới UVM (`make mutate IP=<ip>`), đóng lỗ hổng nếu có mutant lọt. (Haiku — flow-runner; phân tích mutant lọt: Opus — plan mode)
- [ ] (phiên 11) `util/dvgen/axi_tb_wrap.py` không còn nơi dùng: giữ hay bỏ. (Sonnet)
