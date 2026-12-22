---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "sha256"
subtitle: "Bộ tăng tốc SHA-256: AXI4-Stream vào, padding phần cứng, 1 round/cycle, hỗ trợ HMAC"
doc_id: "BLK-SHA256-001"
version: "1.4"
date: "2026-12-15"
status: "Đã review"
author:
  - "Phạm Chí Đạt"
ip_name: "sha256_engine (top) — sha256_padder, sha256_core, sha256_pkg"
ip_version: "0.4.0"
ip_status: "verified"
manifest: "rtl/sha256/sha256.yml"
landscape: true
revisions:
  - version: "1.0"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho IP gộp sha256 (D30)"
  - version: "1.1"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Thêm chế độ RAW (cổng msg_nopad_i, D39): REQ-FUNC-005, REQ-ERR-002, TEST-E8/E9, M17–M20; cập nhật kết quả mô phỏng, mutation 20/20 và tổng hợp Quartus"
  - version: "1.2"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "PPA-004: ngưỡng diện tích cluster nới từ 15% lên 25% chip (D45); không đổi RTL"
  - version: "1.3"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Vẽ lại sơ đồ khối bằng util/diagram (D82)"
  - version: "1.4"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Chuyển hình sang khổ ngang (D82)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `sha256`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-C*` test của bench core · `TEST-E*` test của bench engine · `M*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`sha256` là bộ tăng tốc băm SHA-256 của SoC. IP nhận một message dạng luồng byte qua AXI4-Stream 32 bit, tự padding theo FIPS 180-4, nén từng block 512 bit với tốc độ 1 round/cycle, và trả về digest 256 bit của mỗi message. Khi nạp sẵn trạng thái ipad/opad, IP tính được HMAC-SHA-256 mà không phải nén lại khối khóa.

Hành vi quan sát được:

- Digest của mỗi message đúng SHA-256 chuẩn, khớp `sha256sum` / `hashlib`, với mọi độ dài tính theo byte.
- Thông lượng khi dữ liệu liên tục: 65 cycle/block (`DoubleBuf = 1`) hoặc 81 cycle/block (`DoubleBuf = 0`).
- Mỗi message cho đúng một kết quả, giữ ở `res_valid_o` cho tới khi bên nhận đọc; tối đa một kết quả chờ đọc.
- Vi phạm quy ước `tkeep` được báo bằng xung `proto_err_o`.

**Bao gồm:** các khối `sha256_pkg`, `sha256_core`, `sha256_padder` và top `sha256_engine` (D30).

**Không bao gồm:**

- Chia frame thành đoạn 4 KB và phân phối cho nhiều engine: thuộc dispatcher/cluster (D27).
- Lưu khóa, tính trạng thái ipad/opad: thuộc HMAC keyring.
- Giao tiếp thanh ghi với CPU: thuộc wrapper bus.
- Hash chain và Merkle tầng 2: firmware điều khiển (D28).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V (Ibex `small`, D26) xác thực luồng video; nhiều instance trong cluster (`NumCores` = 4 trên FPGA, 2 trên ASIC, D27) |
| Công nghệ / thư viện | FPGA: Cyclone IV E EP4CE22F17C6 (D7); ASIC: SKY130 `sky130_fd_sc_hd` (D13) |
| Chế độ hoạt động và tải | Đoạn video 4 KB liên tục (65 block/đoạn), message HMAC ngắn, file bất kỳ (chế độ FILE, D10) |
| Bối cảnh bảo mật | Trạng thái ipad/opad là bí mật được nạp qua `msg_state_i`; IP chưa xóa bí mật sau khi dùng (TBD-002) |
| Phụ thuộc bên ngoài | Nguồn AXI4-Stream (MAC/DMA/dispatcher), bên nhận kết quả, keyring cung cấp trạng thái HMAC |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Băm SHA-256 message độ dài byte bất kỳ | Bắt buộc | Luôn có | REQ-FUNC-001, REQ-FUNC-002, REQ-FUNC-004 |
| FEAT-002 | Padding bằng phần cứng (FIPS 180-4 §5.1.1) | Bắt buộc | Luôn có | REQ-FUNC-002 |
| FEAT-003 | HMAC bằng trạng thái nạp sẵn (`InitLoad` + `msg_len_off_i`) | Bắt buộc | Luôn có | REQ-FUNC-003 |
| FEAT-004 | Double buffer: 65 cycle/block | Tùy chọn | `DoubleBuf = 1` | REQ-PERF-001 |
| FEAT-005 | Chế độ ít tài nguyên: 81 cycle/block, bớt 512 FF | Tùy chọn | `DoubleBuf = 0` | REQ-PERF-002 |
| FEAT-006 | Báo lỗi giao thức `tkeep` | Bắt buộc | Luôn có | REQ-ERR-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001, 002 | Băm đoạn 4 KB của frame video 720p/1080p (Merkle tầng 1) | Digest đúng chuẩn, theo kịp luồng | 4 KB/đoạn; 49 MB/s mỗi engine ở 50 MHz | PC tính ra digest khác → báo TAMPERED sai | REQ-FUNC-001, 002 | D10, D27 |
| FEAT-001 | Chế độ FILE: so với `sha256sum` | SHA-256 chuẩn của cả file | File bất kỳ | Không kiểm chứng được với công cụ chuẩn | REQ-FUNC-001 | D10 |
| FEAT-003 | Ký frame bằng HMAC-SHA-256 với khóa trong keyring | Không nén lại khối khóa cho mỗi message | Tiết kiệm 2 lần nén/message | Thông lượng HMAC giảm với message ngắn | REQ-FUNC-003 | FIPS 198-1; D15 |
| FEAT-004, 005 | Đánh đổi diện tích ↔ thông lượng (ablation trong báo cáo) | Chọn cấu hình theo ngân sách LE | 3000 so với 2455 LE | Không có số liệu ablation | REQ-PERF-001, 002 | D18 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú |
|---|---|---|---|
| REF-001 | NIST FIPS 180-4, Secure Hash Standard (`docs/references/standards/NIST.FIPS.180-4.pdf`) | §4.1.2, §4.2.2, §5.1.1, §5.3.3, §6.2.2 | Thẩm quyền thuật toán |
| REF-002 | NIST FIPS 198-1, HMAC; RFC 4231 | FIPS 198-1 §4; RFC 4231 §4 | HMAC và vector kiểm tra |
| REF-003 | AMBA AXI-Stream Protocol Specification, ARM IHI 0051B (`docs/references/specs/IHI0051B_amba_axi_stream_protocol_spec.pdf`, D31) | Handshake, byte qualifiers (TKEEP), packet boundaries (TLAST) | Chỉ dùng tập con, xem §2.3 |
| REF-004 | NIST CAVP SHA-256, HMAC; SHAVS (`docs/references/test_vectors/`) | ShortMsg, LongMsg, Monte Carlo, HMAC [L=32] | Vector kiểm chứng chính thức |
| REF-005 | Guide đặt tên và viết mã (`docs/guidelines/naming_and_coding.md`, D22) | Toàn bộ | Chuẩn RTL bắt buộc |

## Nguồn sự thật và xử lý mâu thuẫn

1. REF-001 quy định thuật toán; REF-003 quy định giao thức luồng.
2. Quyết định trong `notes/decisions.md` quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và REF-005.
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là `rtl/sha256/sha256.yml` (D24).
5. IP không có thanh ghi (§11), nên không có file `rtl/sha256/sha256_regs.yml`.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| SHA-256 | FIPS 180-4 | Băm message độ dài byte | Message tới 2^61 byte (`nbytes_q` 61 bit) | Không hỗ trợ message lẻ bit (chỉ theo byte) |
| AXI4-Stream | IHI 0051B, 32 bit | Receiver | TDATA, TKEEP, TLAST; kênh phụ `msg_init_i/msg_state_i/msg_len_off_i` lấy ở beat đầu | TKEEP chỉ chấp nhận dạng dồn trái; không có TSTRB, TID, TDEST, TUSER chuẩn |
| HMAC-SHA-256 | FIPS 198-1 | Băm trong và ngoài khi được nạp trạng thái ipad/opad | `msg_len_off_i = 64` | Tính trạng thái ipad/opad nằm ngoài IP |

# Yêu cầu và truy vết

| Mã | Yêu cầu | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | IP **PHẢI** trả về digest SHA-256 đúng REF-001 cho mọi message có độ dài nguyên byte, kể cả message rỗng. | REF-001 | Mọi cấu hình | Mô phỏng: TEST-E1, TEST-E2, TEST-E3 |
| REQ-FUNC-002 | Padder **PHẢI** chèn byte 0x80, các byte 0 và độ dài 64 bit (big-endian, tính bằng bit, cộng `msg_len_off_i`) đúng REF-001 §5.1.1, kể cả khi độ dài phải sang block mới. | REF-001 §5.1.1 | Mọi cấu hình | Mô phỏng: TEST-E2 (mọi độ dài 0..200 byte); mutant M8, M9, M12 |
| REQ-FUNC-003 | Với `msg_init_i = InitLoad`, IP **PHẢI** bắt đầu từ `msg_state_i` và tính độ dài cộng thêm `msg_len_off_i` byte, để cho ra HMAC đúng khi được nạp trạng thái ipad/opad. | REF-002; D15 | Mọi cấu hình | Mô phỏng: TEST-E4, TEST-C6, TEST-C7, TEST-C8; mutant M10 |
| REQ-FUNC-004 | Lõi **PHẢI** hiện thực hàm nén REF-001 §6.2.2 (64 round, hằng K, IV, Σ/σ/Ch/Maj). | REF-001 §6.2.2 | Mọi cấu hình | Mô phỏng: TEST-C1…TEST-C5 (gồm Monte Carlo); mutant M1–M6 |
| REQ-FUNC-005 | Với `msg_nopad_i = 1` ở beat đầu, IP **PHẢI** nén đúng một block gồm 16 word nhận được, không thêm byte 0x80 và độ dài, và trả trạng thái chuỗi sau block đó (cùng định dạng digest) so với IV (`InitIv`) hoặc `msg_state_i` (`InitLoad`). Cờ RAW **PHẢI** chỉ áp dụng cho message đó, không dính sang message sau. | REF-001 §6.2.2; D39 | Mọi cấu hình | Mô phỏng: TEST-E8; mutant M17, M18, M20 |
| REQ-IF-001 | Một beat **PHẢI** được nhận khi và chỉ khi `msg_tvalid_i = 1` và `msg_tready_o = 1`; byte đầu của beat nằm ở `msg_tdata_i[31:24]`. | REF-003 | Mọi cấu hình | Mô phỏng: TEST-E3 (tvalid nghỉ ngẫu nhiên) |
| REQ-IF-002 | Kết quả **PHẢI** giữ nguyên ở `res_valid_o`/`res_digest_o` cho tới khi `res_ready_i = 1`; IP **PHẢI** không làm mất hay ghi đè kết quả chưa đọc. | D18 | Mọi cấu hình | Mô phỏng: TEST-E3, TEST-E7; mutant M11, M16 |
| REQ-ERR-001 | Beat không phải cuối có `msg_tkeep_i != 4'b1111`, hoặc beat cuối có `tkeep` không dồn trái, **PHẢI** tạo xung `proto_err_o` đúng 1 cycle. | Spec §3.4 | Mọi cấu hình | Mô phỏng: TEST-E5 |
| REQ-ERR-002 | Message RAW có beat với `tkeep != 4'b1111`, hoặc `tlast` không nằm đúng ở word thứ 16 (sớm hoặc thiếu), **PHẢI** tạo xung `proto_err_o` cho mỗi beat sai; message RAW luôn dài đúng 16 word và kết quả vẫn được trả. | D39 | Mọi cấu hình | Mô phỏng: TEST-E9; mutant M19 |
| REQ-PERF-001 | Với `DoubleBuf = 1`, khi dữ liệu liên tục và bên nhận sẵn sàng, IP **PHẢI** xử lý 1 block mỗi 65 cycle. | D18 | CFG-DB1 | Mô phỏng: TEST-E6, TEST-C9; mutant M7 |
| REQ-PERF-002 | Với `DoubleBuf = 0`, IP **PHẢI** xử lý 1 block mỗi 81 cycle. | D18 | CFG-DB0 | Mô phỏng: TEST-E6 |
| REQ-CFG-001 | Hai cấu hình `DoubleBuf` **PHẢI** cho cùng digest với cùng message. | D18 | CFG-DB1, CFG-DB0 | Mô phỏng: toàn bộ TEST-E* ở cả hai cấu hình; mutant M13, M14 |
| REQ-RST-001 | Sau reset, IP **PHẢI** sẵn sàng nhận beat đầu của message mới, không có kết quả chờ đọc. | REF-005 | Mọi cấu hình | Mô phỏng: mọi test bắt đầu từ reset; kiểm tra mã |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-DB1 | FEAT-001, 002, 003, 004, 006 | FEAT-005 | AXIS 32 bit vào; kết quả 256 bit | Cluster trên FPGA (mặc định) | Mô phỏng Icarus + Verilator, mutation, tổng hợp |
| CFG-DB0 | FEAT-001, 002, 003, 005, 006 | FEAT-004 | Như trên | Ablation diện tích; cấu hình ASIC nếu cần tiết kiệm | Như trên |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `sha256_engine` (top) | Nối padder với lõi; chặn block cuối khi còn kết quả chờ; chốt digest của block cuối | Cổng của IP | CLK-SYS / RST-SYS | `cur_valid_q`, `cur_last_q`, `res_valid_o`, `res_digest_o` (256 bit) |
| `u_padder` (`sha256_padder`) | Nhận beat AXIS, sinh dòng word đã padding, đếm byte, lấy kênh phụ ở beat đầu, báo lỗi `tkeep` | `msg_*` → `blk_*`, `ld_*` | CLK-SYS / RST-SYS | FSM, `cnt_q`, `nbytes_q` (61 bit), `init_q`, `ld_state_q` (256 bit), `asm_q` (512 bit, chỉ khi DoubleBuf = 1) |
| `u_core` (`sha256_core`) | Hàm nén 1 round/cycle; khởi tạo IV/tiếp tục/LOAD | `blk_*`, `ld_*` → `digest_*` | CLK-SYS / RST-SYS | FSM, `round_q`, `wv_q` a..h (256), `w_q` (512), `chain_q` (256) |
| `sha256_pkg` | Hằng K, IV, hàm Σ0/Σ1/σ0/σ1/Ch/Maj, kiểu `init_e` | – | – | – |

## Block diagram

![IP sha256 — top sha256_engine (từ rtl/sha256; nguồn docs/ip/sha256/sha256_engine_block.dgm.yml)](sha256_engine_block.svg){width=43%}

![Khối sha256_core (từ rtl/sha256/sha256_core.sv; nguồn docs/ip/sha256/sha256_core_block.dgm.yml)](sha256_core_block.svg){width=100%}

## Giao dịch và luồng dữ liệu

1. Beat đầu của message: padder lấy `msg_init_i`, `msg_state_i`, `msg_len_off_i`.
2. Mỗi beat được ghi thành một word. Beat cuối chèn 0x80, sau đó padder tự sinh các word 0 và hai word độ dài.
3. Đủ 16 word thì block sẵn sàng (`blk_valid`). Khi `DoubleBuf = 1`, block nằm trong `asm_q`; khi `DoubleBuf = 0`, các word đã được dịch thẳng vào cửa sổ `w_q` của lõi.
4. Lõi nhận block (ở `StIdle` hoặc `StFinal`), chạy 64 round, rồi ở `StFinal` tính `H + (a..h)`.
5. Nếu là block cuối của message, engine chốt digest vào `res_digest_o` và bật `res_valid_o`.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Lõi giữ tối đa một block; `cur_valid_q = 1` khi và chỉ khi lõi đang xử lý block đã nhận | Kiểm tra mã; gián tiếp qua TEST-E7 |
| INV-002 | Không có block cuối nào được đưa vào lõi khi `res_valid_o = 1` hoặc đang có block cuối trong lõi | Mutant M11 (bỏ điều kiện này → TEST-E3/E7 FAIL) |
| INV-003 | Mỗi message tạo đúng một lần `res_valid_o` lên | TEST-E2, TEST-E3 (số kết quả = số message) |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-MSG | AXI4-Stream 32 bit (IHI 0051B) + kênh phụ | Receiver | Vào | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-RES | valid/ready, 256 bit | Source | Ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-STS | Trạng thái và lỗi | Source | Ra | CLK-SYS | Bắt buộc | Mọi cấu hình |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/sha256/sha256_engine.sv`.

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock hệ thống | – | Clock | – | Cạnh lên | Mọi |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, tích cực mức thấp | – | Reset | – | Bất đồng bộ | Mọi |
| `msg_tvalid_i` | vào | 1 | Beat hợp lệ | CLK-SYS | Điều khiển | 0 | Cạnh lên | Mọi |
| `msg_tready_o` | ra | 1 | Sẵn sàng nhận beat | CLK-SYS | Điều khiển | 1 | Tổ hợp từ trạng thái | Mọi |
| `msg_tdata_i` | vào | 32 | 4 byte, byte đầu ở [31:24] | CLK-SYS | Dữ liệu | – | Khi nhận beat | Mọi |
| `msg_tkeep_i` | vào | 4 | Byte hợp lệ (dồn trái) | CLK-SYS | Dữ liệu | – | Khi nhận beat | Mọi |
| `msg_tlast_i` | vào | 1 | Beat cuối của message | CLK-SYS | Dữ liệu | – | Khi nhận beat | Mọi |
| `msg_init_i` | vào | 2 (`init_e`) | `InitIv` / `InitLoad` (`InitCont` dành cho lõi) | CLK-SYS | Kênh phụ | – | Beat đầu | Mọi |
| `msg_nopad_i` | vào | 1 | 1 = chế độ RAW: message đúng 16 word, không padding (D39) | CLK-SYS | Kênh phụ | – | Beat đầu | Mọi |
| `msg_state_i` | vào | 256 | Trạng thái nạp khi `InitLoad` (H0 ở [255:224]) | CLK-SYS | Kênh phụ, bí mật | – | Beat đầu | Mọi |
| `msg_len_off_i` | vào | 8 | Số byte đã nén trước (0, hoặc 64 với HMAC) | CLK-SYS | Kênh phụ | – | Beat đầu | Mọi |
| `res_valid_o` | ra | 1 | Có kết quả | CLK-SYS | Điều khiển | 0 | Thanh ghi | Mọi |
| `res_ready_i` | vào | 1 | Bên nhận đọc kết quả | CLK-SYS | Điều khiển | – | Cạnh lên | Mọi |
| `res_digest_o` | ra | 256 | Digest, H0 ở [255:224] | CLK-SYS | Dữ liệu | 0 | Thanh ghi | Mọi |
| `busy_o` | ra | 1 | Đang xử lý hoặc còn dữ liệu bên trong | CLK-SYS | Trạng thái | 0 | Tổ hợp | Mọi |
| `proto_err_o` | ra | 1 | Xung lỗi `tkeep` | CLK-SYS | Trạng thái | 0 | Thanh ghi, 1 cycle sau beat lỗi | Mọi |

## Hành vi giao thức

- Một message là chuỗi beat kết thúc bằng beat có `msg_tlast_i = 1`. Message rỗng là một beat có `tlast = 1` và `tkeep = 4'b0000`.
- Beat không phải cuối: `tkeep` phải là `4'b1111`. Beat cuối: `tkeep` ∈ {0000, 1000, 1100, 1110, 1111}.
- Kênh phụ `msg_init_i/msg_state_i/msg_len_off_i` chỉ được lấy mẫu ở beat đầu của mỗi message.
- `msg_tready_o` hạ khi bộ đệm block đầy (chờ lõi nhận), khi padder đang tự sinh word padding, hoặc khi `DoubleBuf = 0` và lõi đang nén.

## Ngắt và sự kiện

Không áp dụng: IP không có ngắt. `res_valid_o` và `proto_err_o` được wrapper bus của cluster chuyển thành ngắt nếu cần.

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Nguồn AXIS (Transmitter) | **PHẢI** tuân thủ REF-003: *"A Transmitter is not permitted to wait until TREADY is asserted before asserting TVALID. Once TVALID is asserted, it must remain asserted until the handshake occurs."*; dữ liệu giữ nguyên cho tới khi được nhận | Đã chốt |
| Kênh phụ | **PHẢI** hợp lệ ở beat đầu; với HMAC, keyring cấp trạng thái ipad/opad và `msg_len_off_i = 64` | Đã chốt |
| Bên nhận kết quả | **NÊN** đọc kết quả sớm: kết quả chưa đọc sẽ chặn block cuối của message kế tiếp | Đã chốt |
| Message tối đa | Độ dài < 2^61 byte | Đã chốt |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27); Fmax đo được 84,56–86,55 MHz trên EP4CE115 C7 trước D107, chưa đo lại trên EP4CE22 C6 (§13) | PLL0 của SoC | Một miền duy nhất | Không gating |

## Tín hiệu đi qua miền clock (CDC)

Không áp dụng: IP chỉ có một miền clock. Dữ liệu từ MAC (125 MHz) được đồng bộ trước khi vào IP (thuộc MAC/dispatcher).

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ đặt; SoC nhả đồng bộ với CLK-SYS | Toàn IP | Do reset controller của SoC | Mọi thanh ghi về 0, trừ `blk_first_q = 1`, `first_beat_q = 1`, `init_q = InitIv`; FSM về `StIdle`/`StData` |

## Power intent

Không áp dụng.

# Tham số và cấu hình elaboration

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng |
|---|---|---|---|---|---|---|
| `DoubleBuf` (top) | Có bộ đệm ghép 16 word hay không | 1 | 0, 1 | – | Đặt `LoadWords = !DoubleBuf` cho lõi | Thông lượng 65 ↔ 81 cycle/block; −512 FF; cả hai cấu hình đều được mô phỏng và mutation |
| `LoadWords` (lõi, nội bộ) | Cửa sổ `w` kiêm bộ đệm ghép | 0 | 0, 1 | – | Do top đặt, không phải tham số của IP | Thêm cổng nạp từng word `ld_*` |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn |
|---|---|---|---|---|
| Word message W[t] | 32 bit | Không dấu, big-endian (byte đầu ở bit cao) | – | – |
| Biến a..h, H | 32 bit mỗi biến | Không dấu | – | Cộng modulo 2^32 (REF-001 §3.2) |
| Số byte message `nbytes_q` | 61 bit | 0 … 2^61 − 1 | Độ dài bit = `{nbytes_q, 3'b000}` (64 bit) | Không xảy ra trong dải hỗ trợ |
| `msg_len_off_i` | 8 bit | 0 … 255 byte (dùng 0 hoặc 64) | Mở rộng 0 lên 61 bit | – |
| Digest / trạng thái | 256 bit | H0 ở [255:224] … H7 ở [31:0] | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

**Padder** (`pad_state_e`):

| Trạng thái | Việc làm | Chuyển sang |
|---|---|---|
| `StData` | Nhận beat, ghi word dữ liệu; beat cuối chèn 0x80 vào word nếu còn chỗ | `StPad80` (beat cuối đủ 4 byte) · `StLenHi` (0x80 rơi vào W13) · `StPadZero` (còn lại) |
| `StPad80` | Ghi word `0x8000_0000` | `StLenHi` (nếu ở W13) · `StPadZero` |
| `StPadZero` | Ghi word 0 tới W13; nếu block đầy thì chờ lõi nhận rồi sang block mới | `StLenHi` |
| `StLenHi`, `StLenLo` | Ghi 32 bit cao, rồi 32 bit thấp của độ dài (bit) vào W14, W15; đánh dấu block cuối | `StData` |

**Lõi** (`state_e`):

| Trạng thái | Việc làm | Chuyển sang |
|---|---|---|
| `StIdle` | Chờ block (`blk_ready_o = 1`) | `StRound` khi nhận block |
| `StRound` | 64 round, mỗi cycle một round (`round_q` 0..63), `blk_ready_o = 0` | `StFinal` sau round 63 |
| `StFinal` | `digest_valid_o = 1`, `digest_o = H + (a..h)`; nhận được block kế tiếp cùng cycle | `StRound` nếu nhận block, ngược lại `StIdle` |

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Message, `msg_init_i = InitIv`, `msg_len_off_i = 0` | SHA-256(message) | `res_digest_o` = SHA-256 chuẩn | Theo thứ tự message; 65 (hoặc 81) cycle/block |
| OP-002 | Message, `msg_init_i = InitLoad`, `msg_state_i` = trạng thái sau K⊕ipad, `msg_len_off_i = 64` | Băm trong của HMAC | Digest trong | Như OP-001 |
| OP-003 | Digest trong (32 byte), `InitLoad`, trạng thái sau K⊕opad, `msg_len_off_i = 64` | Băm ngoài của HMAC | HMAC-SHA-256 | 1 block |

## Hành vi theo cycle

| Mã | Mô tả | Giá trị đo / kiểm tra |
|---|---|---|
| WF-001 | Dữ liệu liên tục, `DoubleBuf = 1`: lõi nhận block mới đúng ở cycle `StFinal` của block trước | 65 cycle/block (TEST-E6, TEST-C9) |
| WF-002 | Dữ liệu liên tục, `DoubleBuf = 0`: 16 cycle nạp word + 1 cycle nhận + 64 round; cycle `StFinal` nạp được word đầu | 81 cycle/block (TEST-E6) |
| WF-003 | `res_ready_i = 0` kéo dài: kết quả giữ nguyên, message sau chờ ở block cuối | TEST-E7 (500 cycle) |

Waveform dạng WaveDrom sẽ bổ sung ở `doc/wf/` (P2.3, TBD-003).

## Phân xử, đệm và thông lượng

- **Thông lượng lý thuyết:** 512 bit / 65 cycle = 7,88 bit/cycle (49,2 MB/s ở 50 MHz) với `DoubleBuf = 1`; 512 / 81 = 6,32 bit/cycle (39,5 MB/s) với `DoubleBuf = 0`.
- **Đệm:** `DoubleBuf = 1`: `asm_q` (1 block) + cửa sổ `w_q` của lõi tạo thành double buffer. `DoubleBuf = 0`: chỉ có `w_q`.
- **Giữa các message:** block cuối của message sau phải chờ kết quả của message trước được đọc, nên các message 1 block liên tiếp tốn hơn 65 cycle mỗi message (đo trong log của TEST-E6).

## Bộ nhớ và lưu trữ

Không áp dụng: không có SRAM. Mọi trạng thái nằm trong flip-flop (2137 thanh ghi với `DoubleBuf = 1`, §13).

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Không áp dụng: IP không có thanh ghi. IP được điều khiển hoàn toàn qua luồng AXIS và kênh phụ; giao tiếp thanh ghi với CPU nằm ở wrapper của cluster (P1.1, D25).

## Trình tự lập trình

Không áp dụng ở mức IP. Trình tự HMAC (do keyring/dispatcher thực hiện): OP-002 rồi OP-003.

## Kết nối thanh ghi với thiết kế

Không áp dụng.

## Hành vi truy cập bus

Không áp dụng.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | Beat không phải cuối có `tkeep != 4'b1111` | `proto_err_o` = 1 trong 1 cycle; beat vẫn được tính đủ 4 byte | Không | Tự xóa; digest của message đó không đúng chuẩn | 0 |
| ERR-002 | Beat cuối có `tkeep` không dồn trái | `proto_err_o` = 1 trong 1 cycle; beat được tính là 4 byte | Không | Như trên | 0 |
| ERR-003 | `msg_init_i` mang giá trị không định nghĩa (2'd3) | Không phát hiện; lõi xử lý như `InitCont` | Không | Nguồn phải gửi giá trị hợp lệ (TBD-001) | – |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v 0.0.13 → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 100 MHz, virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/summary.csv`.

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Thông lượng, `DoubleBuf = 1` | 65 cycle/block | Dữ liệu liên tục | cocotb (TEST-E6) | 65 cycle/block | Cứng |
| PPA-002 | Thông lượng, `DoubleBuf = 0` | 81 cycle/block | Như trên | cocotb (TEST-E6) | 81 cycle/block | Cứng |
| PPA-003 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C | Quartus STA | DB1: 86,55 MHz · DB0: 84,56 MHz | Cứng |
| PPA-004 | Diện tích FPGA | Cluster 4 engine ≤ 25% chip (D45; ban đầu 15%) | FPGA | Quartus fit | DB1: 3000 LE / 2138 FF · DB0: 2455 LE / 1626 FF · riêng lõi: 2255 LE / 1033 FF (commit `24ee146-dirty`, sau D39; trước đó 2995 / 2465 LE) | Mục tiêu |
| PPA-005 | Hiệu suất | Không thấp hơn OpenTitan `prim_sha2` cùng điều kiện (160 Mbit/s/kLE) | FPGA | Tính từ PPA-001..004 | DB1: 682 Mbit/s, 227 Mbit/s/kLE · DB0: 535 Mbit/s, 218 Mbit/s/kLE | Mục tiêu |
| PPA-006 | Diện tích / tần số ASIC | TBD | SKY130, OpenLane2 | OpenLane2 | Chưa đo (P2.2) | – |

So sánh với mã tham khảo cùng điều kiện: `docs/references/opensource/*/SPEC.pdf` (REF-SECWORKS-001, REF-OTHMAC-001).

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide REF-005 (D22, dựa trên lowRISC). `make lint IP=sha256` phải sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng Verible. Nối instance trong `sha256_engine` được sinh bằng Emacs AUTO (`util/vauto.sh`); không sửa tay vùng automatics.

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `sha256_engine` | Top | – | CLK-SYS / RST-SYS | IF-MSG, IF-RES, IF-STS |
| `sha256_padder` | Padding, bộ đệm ghép | `sha256_engine.u_padder` | CLK-SYS / RST-SYS | `msg_*` → `blk_*`, `ld_*` |
| `sha256_core` | Hàm nén | `sha256_engine.u_core` | CLK-SYS / RST-SYS | `blk_*`, `ld_*` → `digest_*` |
| `sha256_pkg` | Hằng số, hàm, kiểu | Import bởi cả ba | – | – |

## Giả định tổng hợp

Không latch; reset bất đồng bộ tích cực mức thấp; không dùng primitive riêng của vendor; Quartus Lite đọc file sau sv2v (do một số cú pháp SystemVerilog); hằng K tổng hợp thành logic tổ hợp (không dùng ROM).

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Chạy: `make sim IP=sha256 SUITE=regress|full`. Bench `core` chạy `sha256_core` đứng riêng; bench `engine` chạy top ở cả `CFG-DB1` và `CFG-DB0`.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-C1 | REQ-FUNC-004 | `test_nist_example_abc`: "abc" và ví dụ 2 block của NIST | Khớp giá trị NIST | Có định hướng | core |
| TEST-C2 | REQ-FUNC-004 | `test_nist_cavp_shortmsg`: 65 vector, 0..512 bit | Khớp CAVP | Vector chính thức | core |
| TEST-C3 | REQ-FUNC-004 | `test_nist_cavp_longmsg`: 64 vector, tới 51 200 bit | Khớp CAVP | Vector chính thức | core |
| TEST-C4 | REQ-FUNC-004 | `test_nist_cavp_monte`: 100 checkpoint × 1000 vòng (suite full) | Khớp CAVP | Vector chính thức | core |
| TEST-C5 | REQ-FUNC-004 | `test_random_vs_hashlib`: 300 message ngẫu nhiên, có khoảng nghỉ | Khớp `hashlib` | Ngẫu nhiên | core |
| TEST-C6 | REQ-FUNC-003 | `test_init_load_matches_model`: trạng thái khởi tạo tùy ý | Khớp mô hình từng block | Ngẫu nhiên | core |
| TEST-C7 | REQ-FUNC-003 | `test_hmac_rfc4231`: case 1, 2, 6 | Khớp RFC 4231 | Vector chính thức | core |
| TEST-C8 | REQ-FUNC-003 | `test_hmac_nist_cavp`: 30 vector [L=32] | Khớp CAVP | Vector chính thức | core |
| TEST-C9 | REQ-PERF-001 | `test_throughput_back_to_back`: khoảng cách giữa hai lần nhận block | Đúng 65 cycle | Hiệu năng | core |
| TEST-E1 | REQ-FUNC-001 | `test_nist_cavp_short_long`: 129 vector, padding hoàn toàn bằng phần cứng | Khớp CAVP | Vector chính thức | DB1, DB0 |
| TEST-E2 | REQ-FUNC-001, 002 | `test_all_lengths_0_200`: mọi độ dài 0..200 byte | Khớp `hashlib` | Biên | DB1, DB0 |
| TEST-E3 | REQ-FUNC-001, REQ-IF-001, 002 | `test_random_gaps_backpressure`: 400 message, tvalid nghỉ 30%, res_ready 40% | Khớp `hashlib`, không mất kết quả | Ngẫu nhiên | DB1, DB0 |
| TEST-E4 | REQ-FUNC-003 | `test_hmac_rfc4231_and_cavp`: RFC 4231 + 75 vector CAVP [L=32] | Khớp | Vector chính thức | DB1, DB0 |
| TEST-E5 | REQ-ERR-001 | `test_proto_err`: beat giữa có tkeep sai | Đúng 1 xung `proto_err_o` | Lỗi | DB1, DB0 |
| TEST-E6 | REQ-PERF-001, 002 | `test_throughput`: (T(20 block) − T(4 block)) / 16 | 65 (DB1) / 81 (DB0) | Hiệu năng | DB1, DB0 |
| TEST-E8 | REQ-FUNC-005 | `test_raw_block`: 8 block ngẫu nhiên từ IV, 1 block từ `InitLoad`, xen kẽ RAW/message thường, và ipad/opad do chính engine tính rồi dùng cho HMAC (RFC 4231 case 2, 6); có tvalid nghỉ và res_ready ngẫu nhiên | Khớp mô hình nén 1 block, `hashlib`, `hmac` | Ngẫu nhiên, vector chính thức | DB1, DB0 |
| TEST-E9 | REQ-ERR-002 | `test_raw_proto_err`: `tlast` ở word 8 và thiếu ở word 15 | Đúng 2 xung `proto_err_o`, kết quả đúng, message thường sau đó đúng | Lỗi | DB1, DB0 |
| TEST-E7 | REQ-IF-002 | `test_result_stall`: `res_ready_i = 0` trong 500 cycle | Không nhận kết quả khi chưa đọc; đủ và đúng sau đó | Biên | DB1, DB0 |

## Mô hình tham chiếu và vector chính thức

Mô hình Python `dv/common/sha256_model.py` (độc lập với RTL); đọc vector bằng `dv/common/nist_vectors.py` từ REF-004; đối chiếu thêm với `hashlib`/`hmac` của Python.

## Assertion và coverage

Chưa có SVA và coverage chức năng (TBD-004). Phủ hiện tại dựa vào vector chính thức, quét mọi độ dài 0..200 byte, kích thích ngẫu nhiên và mutation.

## Mutation test

Nguồn: `dv/sha256/sha256_mutants.yml`; chạy `make mutate IP=sha256`.

| Mã | Lỗi cài vào | Bench |
|---|---|---|
| M1–M3 | Sai hằng K[37]; sai số bit xoay Σ1; σ0 dùng xoay thay dịch | core |
| M4–M6 | 63 round; không cộng chaining value; chain không lấy trạng thái khởi tạo | core |
| M7 | Không nhận block ở `StFinal` (66 cycle/block) | core |
| M8–M10 | Sai byte 0x80 (beat 2 byte); độ dài ×4 thay ×8; bỏ `msg_len_off_i` | engine |
| M11 | Bỏ chặn block cuối khi còn kết quả chờ | engine |
| M12 | Độ dài đặt ở W13 thay vì W14 | engine |
| M13–M14 | Dịch bộ đệm ghép ngược (DB1); nạp `w` ngược (DB0) | engine |
| M15–M16 | Không đánh dấu block đầu message; ghi kết quả ở mọi block | engine |
| M17–M18 | RAW không đánh dấu block cuối; cờ RAW dính sang message sau | engine |
| M19–M20 | RAW không báo `proto_err_o`; RAW kết thúc sớm 1 word (15 thay vì 16) | engine |

## Kết quả

Chạy ngày 2026-12-14. Các dòng `regress` và `mutation` sau khi thêm chế độ RAW (D39) chạy trên cây làm việc chưa commit dựa trên `24ee146` (ghi là `24ee146-dirty`; RTL RAW và test mới chưa nằm trong commit). Các dòng `full` là kết quả cũ trên `93ed274`, **chưa chạy lại** sau D39. Nguồn: `results/sim/sha256/summary.csv`.

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| regress | core | Icarus 13.0 | default | 8 | 0 |
| regress | engine | Icarus 13.0 | DB1 / DB0 | 9 / 9 | 0 / 0 |
| full (cũ, `93ed274`, trước D39) | core (có Monte Carlo) | Verilator 5.054 | default | 9 | 0 |
| full (cũ, `93ed274`, trước D39) | engine (7 test) | Icarus 13.0 / Verilator 5.054 | DB1 / DB0 | 7 / 7 | 0 / 0 |
| mutation | core + engine | Icarus 13.0 | – | 20/20 mutant bị bắt | 0 lọt |

Lint (`make lint IP=sha256`, sau D39): sạch ở cả 4 bước. Thông lượng đo được khớp REQ-PERF-001/002 (65 và 81 cycle/block).

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | TBD-005: chèn scan ở mức chip (OpenLane2) nếu làm; IP không có cổng DFT riêng |
| Clock / reset khi test | `rst_ni` phải điều khiển được trực tiếp ở chế độ test |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz) trong SoC; 10 ns khi đo Fmax riêng IP | `derive_clock_uncertainty` (Quartus) | Một nhóm | SDC do `fpga/de0-nano/synth_compare/run.sh` sinh; `syn/sha256.sdc` sẽ thêm (TBD-006) |

## Ngân sách timing giao tiếp

`res_*`, `proto_err_o` là đầu ra thanh ghi. `msg_tready_o` và `busy_o` là tổ hợp từ trạng thái bên trong (không phụ thuộc tổ hợp vào đầu vào cùng cycle). Đường dài nhất (Quartus STA, Slow 1200 mV 85°C, ràng buộc 10 ns): `u_core.round_q` → giải mã hằng `K[t]` → bộ cộng T1 → thanh ghi `e` (`wv_q[127:96]`), slack −1,822 ns (Fmax 84,59 MHz; đo trước D39, chưa đo lại đường dài nhất sau khi thêm chế độ RAW; Fmax mới 84,56–86,55 MHz, dao động do place & route). Đây là chỗ biến thể lõi "tính trước W+K" (D28 mục 7) nhắm tới.

## Danh mục timing exception

Không có.

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Đạt 50 MHz với dư > 60% (84,56–86,55 MHz đo riêng IP); 4 instance (D27) cần kiểm lại khi ghép cluster |
| ASIC | SKY130, OpenLane2; chưa chạy (PPA-006) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng |
|---|---|---|
| Bí mật trong IP | `msg_state_i` (trạng thái ipad/opad) được giữ trong `ld_state_q` và `chain_q` sau khi dùng | TBD-002: xóa bằng giá trị ngẫu nhiên sau mỗi message HMAC (học từ `wipe_secret` của OpenTitan) |
| Kênh kề, fault injection | Không chống (giống OpenTitan HMAC, phạm vi đồ án) | Không áp dụng |
| Độ tin cậy dữ liệu | Không có parity/ECC; dựa vào CRC Ethernet và HMAC ở mức hệ thống | Không áp dụng |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / mutant | Phương pháp | Cấu hình | Trạng thái |
|---|---|---|---|---|---|
| REQ-FUNC-001 | engine (toàn IP) | TEST-E1, E2, E3 | Mô phỏng | DB1, DB0 | PASS (`93ed274`) |
| REQ-FUNC-002 | `sha256_padder` | TEST-E2; M8, M9, M12 | Mô phỏng, mutation | DB1, DB0 | PASS (`93ed274`) |
| REQ-FUNC-003 | padder (`nbytes_base`), core (`init_state`) | TEST-E4, C6, C7, C8; M10 | Mô phỏng, mutation | core, DB1, DB0 | PASS (`93ed274`) |
| REQ-FUNC-004 | `sha256_core`, `sha256_pkg` | TEST-C1…C5; M1–M6 | Mô phỏng, mutation | core | PASS (`93ed274`) |
| REQ-IF-001 | `sha256_padder` | TEST-E3 | Mô phỏng | DB1, DB0 | PASS (`93ed274`) |
| REQ-IF-002 | `sha256_engine` | TEST-E3, E7; M11, M16 | Mô phỏng, mutation | DB1, DB0 | PASS (`93ed274`) |
| REQ-ERR-001 | `sha256_padder` | TEST-E5 | Mô phỏng | DB1, DB0 | PASS (`93ed274`) |
| REQ-FUNC-005 | `sha256_padder` (`raw_now`, `nopad_q`) | TEST-E8; M17, M18, M20 | Mô phỏng, mutation | DB1, DB0 | PASS (`24ee146-dirty`) |
| REQ-ERR-002 | `sha256_padder` | TEST-E9; M19 | Mô phỏng, mutation | DB1, DB0 | PASS (`24ee146-dirty`) |
| REQ-PERF-001 | core + padder (`asm_q`) | TEST-E6, C9; M7 | Mô phỏng, mutation | core, DB1 | PASS (`93ed274`) |
| REQ-PERF-002 | core (`LoadWords`) + padder | TEST-E6 | Mô phỏng | DB0 | PASS (`93ed274`) |
| REQ-CFG-001 | toàn IP | Mọi TEST-E*; M13, M14 | Mô phỏng, mutation | DB1, DB0 | PASS (`93ed274`) |
| REQ-RST-001 | mọi module | Mọi test (bắt đầu từ reset) | Mô phỏng, kiểm tra mã | Mọi | PASS (`93ed274`) |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Nguồn AXIS tuân thủ quy ước `tkeep` (§6.3) | Vi phạm → digest sai, có `proto_err_o` | Mở |
| ASM-002 | Giả định | Bên nhận đọc kết quả trong vòng vài chục cycle | Nếu chậm, message sau bị chặn ở block cuối | Mở |
| DEP-001 | Phụ thuộc | Keyring cung cấp trạng thái ipad/opad; tự tính bằng chế độ RAW của IP này (D39) | Cần cho HMAC | Đang làm (sha256_cluster) |
| D15 | Quyết định | Chỉ SHA-256 | Không có SHA-224/384/512 | Đã chốt |
| D18 | Quyết định | Bỏ thanh ghi trùng; tham số `DoubleBuf` | Hai cấu hình | Đã chốt |
| D22 | Quyết định | Đặt tên theo lowRISC | Tên cổng/tín hiệu | Đã chốt |
| D27 | Quyết định | Băm theo đoạn 4 KB, cluster `NumCores` | IP là một engine của cluster | Đã chốt |
| D30 | Quyết định | Gộp core, padder, engine thành một IP | Một manifest, một SPEC | Đã chốt |
| D39 | Quyết định | Thêm chế độ RAW (`msg_nopad_i`) để keyring tự tính ipad/opad | REQ-FUNC-005, REQ-ERR-002 | Đã chốt |
| TBD-001 | Chưa quyết | Phát hiện `msg_init_i` không hợp lệ (2'd3) | ERR-003 | Cần quyết khi ghép cluster |
| TBD-002 | Chưa quyết | Xóa bí mật sau mỗi message HMAC | Bảo mật | Cần quyết khi làm keyring |
| TBD-003 | Chưa quyết | Waveform WaveDrom cho WF-001…003 | Tài liệu | P2.3 |
| TBD-004 | Chưa quyết | SVA và coverage chức năng | Kiểm chứng | Trước khi tích hợp SoC |
| TBD-005 | Chưa quyết | Chiến lược scan | ASIC | P2 |
| TBD-006 | Chưa quyết | `syn/sha256.sdc` riêng của IP | Timing | Khi làm ASIC (P2.2) |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| Block | 512 bit (16 word 32 bit) dữ liệu đã padding |
| Chaining value (H) | Trạng thái 256 bit giữa các block của một message |
| ipad / opad | Khóa XOR 0x36 / 0x5c, trạng thái sau khi nén các khối này được tính sẵn cho HMAC |
| Beat | Một lần truyền AXIS 32 bit |
| Double buffer | Bộ đệm ghép `asm_q` cộng cửa sổ `w_q`: ghép block sau trong lúc nén block trước |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã (D22).
