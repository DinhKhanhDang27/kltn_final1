# OpenTitan HMAC (+ prim_sha2): tóm tắt đặc tả (bản tham khảo)

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/lowRISC/opentitan (thư mục `hw/ip/hmac`, `hw/ip/prim/rtl/prim_sha2*`) |
| Tài liệu online | https://opentitan.org/book/hw/ip/hmac/index.html |
| Commit đã kéo về | `0e1c0c6a1a6fb596832d490788db218b1d04ee09` (2026-12-10), clone ngày 2026-12-11 (sparse: chỉ HMAC + prim_sha2) |
| Tổ chức | lowRISC CIC, dự án OpenTitan (Google và các đối tác) |
| License | Apache 2.0 (`LICENSE`) |
| Ngôn ngữ | SystemVerilog |
| Trạng thái | Đã tape-out trong chip **Earl Grey 1.0.0**. Phiên bản IP 2.1.0, đạt mức D2/V1 |
| Vai trò trong đồ án | **Hệ thống đối chứng gần nhất:** OpenTitan cũng dùng CPU **Ibex** + bộ tăng tốc HMAC-SHA-2. Chỉ để đối chiếu và trích dẫn |

Đặc tả gốc đầy đủ nằm ngay trong thư mục này:
- `hw/ip/hmac/README.md`: tổng quan, tính năng
- `hw/ip/hmac/doc/theory_of_operation.md`: kiến trúc, padding, HMAC
- `hw/ip/hmac/doc/registers.md`: bản đồ thanh ghi
- `hw/ip/hmac/doc/programmers_guide.md`: trình tự lập trình
- `hw/ip/hmac/doc/interfaces.md`: tín hiệu

## 1. Block diagram (của upstream)

**HMAC IP**, gồm register module, HMAC core và SHA-2 engine:

![HMAC block diagram](diagrams/hmac_block_diagram.png)

File gốc: `hw/ip/hmac/doc/hmac_block_diagram.svg`

**SHA-2 engine (`prim_sha2`)**, gồm message schedule `msg`, hàm `Compress`, thanh ghi `hash` và `digest` 8×64 bit:

![SHA-2 block diagram](diagrams/sha2_block_diagram.png)

File gốc: `hw/ip/hmac/doc/sha2_block_diagram.svg`. Ngoài ra còn có `hmac_dataflow.svg` và `message_padding.svg`.

## 2. Tính năng chính (theo README upstream)
- Hai chế độ: SHA-2 thuần, và HMAC dựa trên SHA-2.
- Digest SHA-2 256/384/512. Engine `prim_sha2` có tham số `MultimodeEn`, datapath 64 bit dùng chung. Đây chính là kiểu "lõi SHA-2 hợp nhất" mà đồ án đã cân nhắc rồi loại (D15).
- Khóa HMAC tối đa 1024 bit. Khóa có thể sideload từ key manager, phần mềm không đọc được.
- Lưu và khôi phục context để xen kẽ nhiều luồng message.
- FIFO message 32 × 32 bit, bus TL-UL.
- Padding bằng phần cứng, phần mềm không cần cung cấp độ dài message.
- Không chống tấn công kênh kề hay fault injection. Upstream ghi rõ: *"It is meant purely for hashing acceleration."*

## 3. Kiến trúc SHA-2 engine (đã kiểm trong `prim_sha2.sv`)
- **1 round/cycle**: bộ đếm `round_q` tăng 1 mỗi cycle. 64 round cho SHA-256, 80 round cho SHA-384/512.
- Với SHA-256 ở chế độ multimode, word 32 bit được độn thành 64 bit (nửa trên bằng 0), vì datapath luôn rộng 64 bit.
- Dữ liệu được nạp từng word từ FIFO. Trong lúc nén, engine không lấy thêm dữ liệu, còn phần mềm vẫn được đẩy tiếp tối đa 16 word vào FIFO.

## 4. So sánh với đồ án

| | OpenTitan HMAC | Đồ án |
|---|---|---|
| CPU | Ibex | Ibex |
| Bus | TL-UL | AXI4 / AXI4-Stream / APB |
| Đường dữ liệu | CPU ghi từng word vào FIFO qua thanh ghi | **AXI4-Stream từ MAC/DMA, băm on-the-fly**, CPU không chạm vào dữ liệu |
| Số lõi | 1 | `N_CORES` (FPGA 4, ASIC 2), song song theo frame |
| HMAC | Xử lý lại khối `K⊕ipad` / `K⊕opad` cho **mỗi** message (đã kiểm: FSM trong `rtl/hmac_core.sv` đi qua `StIPad` và `StOPad` ở mỗi message) | **Keyring tính sẵn trạng thái ipad/opad**, tiết kiệm 2 lần nén mỗi message (đáng kể khi message ngắn hoặc có nhiều frame) |
| Thuật toán | SHA-256/384/512 | Chỉ SHA-256 (D15) |
| Hash chain / xác thực luồng video | Không | Có |

Hai điểm khác biệt chính của đồ án là: **thông lượng ở cấp hệ thống** (stream + nhiều lõi), và **HMAC tính sẵn trạng thái** cho luồng nhiều message ngắn.

## 5. Số liệu đo được (tự tổng hợp và mô phỏng, 2026-12-11)

OpenTitan **không công bố** số LE/Fmax cho FPGA Cyclone, nên mình tự đo:

- **Tổng hợp:** Quartus Lite 24.1 không đọc được một số cú pháp SV của OpenTitan (toán tử streaming `{<<}`). Vì vậy cả 3 lõi đều được chuyển sang Verilog bằng `yosys -m slang` (chỉ chạy `proc; opt_clean`, không tối ưu logic), rồi tổng hợp bằng Quartus trên EP4CE115F29C7. Ràng buộc 100 MHz, đọc Fmax ở corner Slow 1200 mV 85°C. Project ở `fpga/de2-115/synth_opentitan_ref/`.
- **Số cycle/block:** đo bằng cocotb (`tb/ref_opentitan/`, `tb/ref_secworks/`), dữ liệu liên tục ở tốc độ tối đa. Mỗi lần chạy đều kiểm digest với `hashlib`.

| Lõi | Phạm vi | LE | Reg | Fmax | Cycle/block (đo) | Thông lượng | Mbit/s/kLE |
|---|---|---|---|---|---|---|---|
| **Đồ án `sha256_core`** | chỉ hàm nén | **2 257** | 1 289 | 82,8 MHz | **65** | **652 Mbit/s** | **289** |
| secworks `sha256_core` | chỉ hàm nén | 2 581 | 1 033 | 65,7 MHz | 66 | 510 Mbit/s | 198 |
| OpenTitan `prim_sha2` MultimodeEn=0 | hàm nén + **padding** + wipe | 2 873 | 1 115 | **85,5 MHz** | **81** | 540 Mbit/s | 188 |
| OpenTitan `prim_sha2` MultimodeEn=1 | SHA-256/384/512 | 6 686 | 2 203 | 68,3 MHz | (chưa đo, giả định 81) | ~432 Mbit/s | ~65 |

**Nhận xét:**
- OpenTitan cần 81 cycle/block = 16 cycle nạp 16 word từ FIFO (mỗi cycle 1 word) + 64 round + 1. Engine không nạp dữ liệu trong lúc nén, đúng như tài liệu upstream mô tả.
- Fmax của OpenTitan cao nhất, nhưng phải tốn 16 cycle nạp dữ liệu nên thông lượng thấp hơn.
- **So sánh chưa hoàn toàn ngang nhau:** `prim_sha2` có sẵn khối padding và logic xóa bí mật (wipe). Khi đồ án có `sha256_engine` (lõi + padder) sẽ so lại.
- Datapath hợp nhất SHA-2 (MultimodeEn=1) tốn khoảng 2,3 lần LE và giảm Fmax khoảng 20%. Đây là số liệu ủng hộ quyết định chỉ làm SHA-256 (D15).
- Cùng lõi của đồ án: nạp RTL trực tiếp vào Quartus đạt 86,6 MHz, đi qua yosys thì đạt 82,8 MHz. Bước chuyển đổi làm lệch Fmax khoảng 4%, nhưng áp dụng đều cho cả 3 lõi.
