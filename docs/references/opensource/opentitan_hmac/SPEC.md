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
