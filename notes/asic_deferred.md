# Các việc ASIC tạm hoãn (D97)

**Ngày:** 2026-12-15 · **Người quyết định:** Phạm Chí Đạt
**Bối cảnh:** dự án làm FPGA (DE0-Nano) trước cho tới khi SoC chạy trên board. Project ASIC (SKY130, OpenLane2) sẽ tạo sau. File này gom mọi thứ liên quan ASIC đã tạm loại khỏi phạm vi, để khi tạo project ASIC thì lấy lại đủ, không phải dò lại từ đầu.

**Nguyên tắc khi mở lại:** đọc file này, các quyết định được nhắc ở đây, và các mục TBD trong spec; tạo project ASIC (`top_asic`, `chip_sky130`) như một cấu hình đích của cùng lõi RTL (D59 vẫn là hướng dài hạn).

## 1. Vẫn giữ trong lúc làm FPGA (chi phí thấp, tránh làm lại)
| Mục | Lý do giữ |
|---|---|
| Quy tắc viết RTL ASIC-friendly (REQ-CFG-002): một clock lõi, không primitive Intel trong lõi, không latch, không tri-state, CDC qua module đánh dấu | Lint đã kiểm; bỏ đi thì sau phải sửa lại toàn bộ RTL |
| Bộ nhớ qua module bao `prim_rom` / `prim_ram` / `prim_fifo_sync` (suy ra M9K) | Đổi sang macro ASIC chỉ phải thay module bao |
| Tham số hóa IP (`NumCores`, tham số crossbar D90, `DmaMaxBurst`…) | Cấu hình ASIC chỉ là bộ giá trị tham số khác |
| Trường `SYSCTRL.TARGET` (đã có trong RTL) | Có sẵn, không tốn công |
| Tool OpenLane2, PDK SKY130, Nix trong `tools/versions.yml` | Đã cài, không ảnh hưởng luồng FPGA |

## 2. Tạm loại khỏi phạm vi (làm khi tạo project ASIC)

### 2.1 Top và cấu hình
- `top_asic`, `chip_sky130` (pad, chân clock, reset); cấu hình `CFG-ASIC` của spec SoC; tham số `SocTarget = 1`.
- Giá trị tham số ASIC: `NumCores = 2` (D27), ROM 2 KB, SRAM 8 KB, `DmaChannels = 2`, `HasSpi = 1`, `HasMac/HasSdram/HasVga/HasSd = 0`.
- `TEST-SOC-009` (elaborate cả hai top, cùng firmware, cùng bản đồ địa chỉ), REQ-CFG-001 phần "hai top dùng chung lõi", REQ-VER-001 phần `top_asic`.
- Config DV `asic` của crossbar `axi_xbar` (4 master × 4 slave): bỏ khỏi `tests.yml` lúc này; thêm lại khi làm ASIC.

### 2.2 Debug và bảo mật
- TAP JTAG thật 5 chân (`TCK`, `TMS`, `TDI`, `TDO`, `TRSTn`), adapter `dmi_jtag_tap` hoặc TAP tự viết (D79, D80 phần ASIC); trên FPGA chỉ dùng `sld_virtual_jtag` qua USB-Blaster.
- Bench OpenOCD `remote_bitbang` cho TAP thật.
- REQ-SEC-001: khóa cổng JTAG → AXI sau bring-up (cầu chì, thanh ghi khóa); TBD tương ứng.

### 2.3 Khởi động
- Khởi động ASIC từ SPI flash hoặc UART, ROM 2 KB, lớp `boot_read` (BLK-BOOT-001 phần ASIC).
- IP `spi_host` (SPI0) cho flash ASIC (mức B; trên FPGA không cần).

### 2.4 Bộ nhớ
- Macro SRAM ASIC (OpenRAM hoặc DFFRAM), ROM tổng hợp; BIST cho macro SRAM.
- TBD-001 của `prim_fifo_sync` (bộ nhớ ASIC: FF hay OpenRAM), TBD-001 của `sha256_cluster` (OpenRAM).

### 2.5 Physical design và kiểm tra
- Cổng kiểm tra Yosys "sẵn sàng cho ASIC" (đề xuất trong D59, D78).
- Flow OpenLane2: tổng hợp, P&R, STA nhiều corner, DRC/LVS, antenna, GDSII (D44); PPA-008 (diện tích µm², công suất).
- SDC cho ASIC, danh mục timing exception (TBD-SOC-015 phần ASIC).
- Scan/DFT: TBD scan của `sha256`, `sha256_cluster`, `prim_fifo_sync`, SYSCTRL (`rst_por_ni` ghi đè khi quét).
- Power intent (mục Power intent của spec SoC).

### 2.6 Ngân sách ASIC
- Diện tích debug (DTM, cầu) tính vào ngân sách ASIC (D79).
- Tối ưu diện tích cluster cho ASIC (ngoài phần FPGA đã có ở D45).

## 3. Nguồn tham chiếu khi mở lại
- Quyết định: D13 (SKY130), D27 (`NumCores` ASIC = 2), D28 (SRAM ASIC), D44 (FPGA trước, PD sau), D59 (một SoC hai đích), D79, D80 (JTAG ASIC), D97 (file này).
- Spec: `docs/system/soc_spec.md` (CFG-ASIC, mục Power intent, Giả định vật lý, các dòng "ASIC"), `docs/system/boot_spec.md` (phần ASIC).
- Đánh dấu trong spec: các mục ASIC ghi "hoãn (D97)", không xóa.
