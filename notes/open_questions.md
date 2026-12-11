# Câu hỏi đang mở

_Đã chốt: Q1–Q6 → D1–D6 · Q12 → D7 · Q7, Q8 → D8, D9 · Q9 → D10 · Q11 → D11 · Q13 → D12 · Q14 → D13 · Q15 → đã tải và đối chiếu manual DE2-115 v2.3._

10. **Hạn nộp và template báo cáo** — người dùng sẽ trả lời sau.

## Việc cần làm (không phải câu hỏi)
- [x] Đề xuất v3: sửa RGMII/GMII, thêm D10–D13.
- [x] Bộ tool OpenLane2 qua Nix: smoke test PASS.
- [x] Quartus Prime Lite 24.1 đã cài (2026-12-11), compile blink test cho EP4CE115F29C7 OK, hết lỗi "evaluation expired".
- [ ] Cài udev rule cho USB-Blaster (cần sudo) + nạp thử blink_test khi có board. Cần cáp USB–RS232 cho UART.
- [x] Spec v0.2: đã cập nhật theo D14–D17 (2026-12-11).
- [ ] Review spec v0.2, chốt các mục [TBD] trong mục 13 (frame_id trong AXIS, SRAM ASIC, outstanding OBI→AXI, UDP checksum, Zbb, tốc độ gửi UDP của Python).
- [ ] **Kế tiếp:** `sha256_padder` (AXIS + tkeep → block đã padding) + `sha256_engine`, kèm testbench cocotb.
- [ ] SHA-256 phần mềm (C) trên Ibex làm baseline + Ibex hello world trên Verilator.
- [ ] HMAC keyring, dispatcher, cluster N_CORES.
- [ ] Đo công suất PC bằng RAPL (cần sudo, lệnh đã đưa cho người dùng) để thay cho ước lượng theo TDP.
- [ ] Đo sớm tốc độ gửi UDP của Python (~40k gói/s) cho chế độ 720p/webcam.
- [ ] Đề xuất v4 (docx): cập nhật D14–D17, khi người dùng yêu cầu.
