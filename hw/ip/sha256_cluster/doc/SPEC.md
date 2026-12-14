---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "sha256_cluster"
subtitle: "Cụm SHA-256: chia đoạn 4 KB, N engine song song, HMAC keyring, kết quả đúng thứ tự"
doc_id: "BLK-SHA256CL-001"
version: "0.1"
date: "2026-12-14"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "sha256_cluster (top, chưa hiện thực; hiện có sha256_cluster_reg_top, sha256_cluster_pkg)"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "hw/ip/sha256_cluster/sha256_cluster.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo hợp đồng thiết kế theo template BLK (D29): yêu cầu, giao tiếp, thanh ghi, lỗi; RTL và kiểm chứng làm ở P4, P5 (D39)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `sha256_cluster`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-CL*` test của bench `cluster` · `M*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

**Trạng thái tài liệu (v0.1):** đây là hợp đồng trước khi có RTL. Mọi mục về RTL, kiểm chứng và số đo đều ghi rõ "chưa hiện thực / chưa chạy"; không có kết quả PASS nào trong tài liệu này.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`sha256_cluster` là tầng hệ thống quanh IP `sha256` (engine). Nó nhận message từ luồng AXI4-Stream (MAC hoặc DMA) hoặc từ CPU, băm bằng `NumCores` engine chạy song song, và trả digest cho CPU qua FIFO kết quả và thanh ghi APB. Mục tiêu: băm video thời gian thực (720p/1080p, D27) và tính HMAC, trong khi khóa HMAC không bao giờ ra khỏi phần cứng.

Hành vi quan sát được:

- **Chế độ FILE:** digest là SHA-256 chuẩn của cả message (khớp `sha256sum`), hoặc HMAC-SHA-256 (RFC 4231) nếu message dùng HMAC.
- **Chế độ VIDEO:** message (frame) được chia thành các đoạn 4 KB; mỗi đoạn cho một leaf `SHA256("SVPL" ‖ chunk_idx ‖ đoạn)` (D32), các đoạn liên tiếp được phân cho các lane theo vòng tròn để chạy song song.
- Kết quả ra đúng thứ tự message và đúng thứ tự đoạn, bất kể lane nào xong trước.
- Keyring giữ 4 khóa HMAC dưới dạng trạng thái ipad/opad tính sẵn; khóa không đọc ngược được.

**Bao gồm:** dispatcher/ingress, `NumCores` lane (FIFO vào, engine, bước HMAC ngoài), keyring, thu kết quả và FIFO kết quả, khối thanh ghi APB, ngắt. **Không bao gồm:** MAC/UDP và DMA (nguồn của luồng AXIS, IP riêng); tầng 2 của cây Merkle (`root = SHA256("SVPN" ‖ frame_id ‖ n_chunks ‖ leaf…)`) và hash chain, do firmware thực hiện bằng đường CPU (D28 mục 5); chữ ký hoặc kiểm tra tag (firmware).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256 (FPGA DE2-115 và ASIC SKY130) |
| Công nghệ / thư viện | FPGA: EP4CE115F29C7 (D7), FIFO suy ra M9K; ASIC: SKY130 sky130_fd_sc_hd (D13), `NumCores = 2` |
| Chế độ hoạt động và tải | Frame video 720p30 (55 MB/s) đến 1080p30 (93 MB/s); 4 engine ở 50 MHz cho ≈ 197 MB/s (D27) |
| Bối cảnh bảo mật / đặc quyền | Khóa HMAC chỉ đi vào qua `KEY_DATA` (ghi một chiều) và không đọc lại được; bên viết firmware có đặc quyền M-mode |
| Phụ thuộc bên ngoài | IP `sha256` (engine, có chế độ RAW, D39), `prim_fifo_sync`, `apb_pkg`; nguồn AXIS và cầu AXI→APB ở bên ngoài |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Chế độ FILE: SHA-256 chuẩn của cả message | Bắt buộc | Luôn có | REQ-FUNC-001 |
| FEAT-002 | Chế độ VIDEO: chia đoạn 4 KB, leaf `SVPL ‖ chunk_idx` | Bắt buộc | Luôn có | REQ-FUNC-002 |
| FEAT-003 | Phân đoạn cho nhiều engine song song, kết quả đúng thứ tự | Bắt buộc | `NumCores ≥ 1` | REQ-FUNC-003, 004, REQ-PERF-001 |
| FEAT-004 | HMAC-SHA-256 với keyring 4 slot, bước ngoài tự động | Bắt buộc | Luôn có | REQ-FUNC-005, 006 |
| FEAT-005 | Hai nguồn message: AXIS và CPU | Bắt buộc | Luôn có | REQ-FUNC-001, REQ-IF-001, 002 |
| FEAT-006 | FIFO kết quả và thanh ghi `RES_*` | Bắt buộc | Luôn có | REQ-FUNC-007 |
| FEAT-007 | Ngắt mức `irq_o` | Bắt buộc | Luôn có | REQ-FUNC-008 |
| FEAT-008 | Hủy mềm `soft_rst` | Bắt buộc | Luôn có | REQ-FUNC-009 |
| FEAT-009 | Cờ lỗi và message lỗi vẫn có kết quả | Bắt buộc | Luôn có | REQ-ERR-001, 002 |
| FEAT-010 | Bộ đếm hiệu năng `PERF_*` | Tùy chọn | Luôn có | REQ-FUNC-010 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-002, 003 | Xác thực từng frame video theo thời gian thực qua UDP | Băm ≥ tốc độ mạng; chỉ ra vùng ảnh bị sửa | 4 KB/đoạn, 4 engine | Không kịp 720p/1080p; không khoanh được vùng bị sửa | REQ-FUNC-002, REQ-PERF-001 | D27, D32 |
| FEAT-001 | Băm file từ thẻ SD hoặc từ SDRAM (chế độ FILE, băm lại) | Khớp `sha256sum` | Mọi độ dài | Không so sánh được với công cụ chuẩn | REQ-FUNC-001 | D10, D37 |
| FEAT-004 | Chữ ký (tag) của luồng: `HMAC(K, C_n ‖ n)` | Khóa không lộ ra phần mềm | 4 khóa | Lộ khóa → giả mạo được video | REQ-FUNC-005, 006 | FIPS 198-1, D34, D39 |
| FEAT-003 | Firmware ghép Merkle tầng 2 theo thứ tự đoạn | Kết quả theo thứ tự | Không cần sắp xếp lại | Firmware phải có bộ đệm sắp xếp | REQ-FUNC-004 | D39 |
| FEAT-009 | Phát hiện nguồn gửi sai, khóa chưa nạp | Báo lỗi rõ ràng, không treo | Cờ `ERR_FLAGS` | Hệ thống treo hoặc kết quả sai không ai biết | REQ-ERR-001, 002 | D39 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | NIST FIPS 180-4, Secure Hash Standard; `docs/references/standards/NIST.FIPS.180-4.pdf` | §5.1.1 padding, §6.2 SHA-256 | Quy định digest chế độ FILE |
| REF-002 | NIST FIPS 198-1, The Keyed-Hash Message Authentication Code; `docs/references/standards/NIST.FIPS.198-1.pdf` | §4 thuật toán HMAC | Quy định HMAC |
| REF-003 | RFC 4231, test vector HMAC-SHA-256; `docs/references/standards/rfc4231.txt` | Test case 1, 2, 6 | Vector kiểm chứng HMAC |
| REF-004 | ARM IHI 0051 Issue B, AMBA AXI-Stream; `docs/references/specs/IHI0051B_amba_axi_stream_protocol_spec.pdf` | Bắt tay `TVALID`/`TREADY`, `TKEEP`, `TLAST`, `TUSER` | Quy định cổng `msg_*` |
| REF-005 | ARM IHI 0024 Issue E, AMBA APB (APB4); `docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf` | PSEL/PENABLE/PREADY/PSLVERR/PSTRB | Quy định cổng `apb_*` (khối thanh ghi do reggen sinh) |
| REF-006 | Tài liệu `sha256` (BLK-SHA256-001, v1.1) | REQ-FUNC-005 (chế độ RAW), REQ-FUNC-003 (`InitLoad`) | Engine là linh kiện của cluster |
| REF-007 | Tài liệu `prim_fifo_sync` (BLK-FIFOSYNC-001) | REQ-FUNC-001…005 | FIFO vào, FIFO kết quả, FIFO đường CPU |

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (đúng phiên bản đã khai báo) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`) quy định hành vi riêng của sản phẩm: D27, D32, D34, D35, D37, D39, D40.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `hw/ip/sha256_cluster/sha256_cluster.yml` (D24). Bảng trong tài liệu phải khớp manifest. Ngoại lệ tạm thời của v0.1: các tham số của cluster (xem mục Tham số).
5. Thanh ghi: nguồn duy nhất là `data/sha256_cluster_regs.yml` (D25). Không khai báo lại offset, trường, quyền truy cập hay giá trị reset trong tài liệu này; bảng trong mục Thanh ghi được sinh tự động.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`; không đoán, không nới lỏng yêu cầu. Spec SoC v0.2 §5.4 đã lỗi thời so với D27–D39 và sẽ được cập nhật theo tài liệu này ở v0.3.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA AXI4-Stream | IHI 0051 Issue B | Receiver (sink) | Dùng `TDATA`, `TKEEP`, `TLAST`, `TUSER`; không dùng `TID`, `TDEST`, `TSTRB`, `TWAKEUP` | `TKEEP` dồn trái, chỉ beat cuối được thiếu byte (quy ước của engine, REF-006); `TUSER` chỉ lấy ở beat đầu |
| AMBA APB | IHI 0024 Issue E (APB4) | Completer (subordinate) | `PSTRB` có hỗ trợ nhưng chỉ nhận ghi đủ 4 byte; `PPROT` bỏ qua | Ghi thiếu strobe hoặc địa chỉ không có thanh ghi trả `PSLVERR` (reggen, D33) |
| FIPS 180-4, FIPS 198-1 | – | Hiện thực | Chỉ SHA-256 (D15) | Không có SHA-224/384/512 |

# Yêu cầu và truy vết

Các yêu cầu dưới đây là hợp đồng cho P4 (RTL) và P5 (kiểm chứng). "Chưa hiện thực" nghĩa là chưa có RTL.

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | Với `mode = ModeFile` và `hmac = 0`, cluster **PHẢI** trả đúng một phần tử kết quả có digest = SHA-256 chuẩn của toàn bộ message (độ dài tính theo byte, 0..vài MB), từ cả hai nguồn AXIS và CPU. | REF-001 | Mọi cấu hình | Mô phỏng: TEST-CL1 (độ dài 0..200 và lớn), so `hashlib` |
| REQ-FUNC-002 | Với `mode ≠ ModeFile`, cluster **PHẢI** chia message thành các đoạn dữ liệu 4096 byte (`ChunkWords` = 1024 word; đoạn cuối có thể ngắn hơn, không có đoạn rỗng thừa nếu độ dài chia hết) và với mỗi đoạn `i` (đếm từ 0) trả một phần tử có digest `SHA256("SVPL" ‖ i ‖ đoạn_i)`, trong đó `"SVPL"` = `0x5356504C` và `i` là số 32 bit big-endian. Message rỗng cho đúng một đoạn rỗng. Phần tử có `chunk_idx = i`, `last_chunk = 1` ở đoạn cuối và `len_bytes` = số byte dữ liệu của đoạn (không tính header). | D32 | Mọi cấu hình | Mô phỏng: TEST-CL2 (frame nhiều đoạn, đoạn cuối ngắn, chia hết, rỗng) |
| REQ-FUNC-003 | Các message và các đoạn **PHẢI** được giao cho các lane theo vòng tròn `0, 1, …, NumCores−1, 0, …` theo thứ tự chấp nhận, bắt đầu từ lane 0 sau reset hoặc `soft_rst`; mỗi message FILE chiếm một lượt. | D39 | `NumCores ≥ 1` | Mô phỏng: TEST-CL2, TEST-CL7; mutant (sai thứ tự vòng tròn) |
| REQ-FUNC-004 | Các phần tử kết quả **PHẢI** vào FIFO kết quả đúng theo thứ tự chấp nhận message/đoạn, độc lập với lane nào xong trước (thu theo cùng vòng tròn của REQ-FUNC-003). | D39 | Mọi cấu hình | Mô phỏng: TEST-CL2 (đoạn cuối ngắn xong sớm), TEST-CL5 (nghỉ ngẫu nhiên) |
| REQ-FUNC-005 | Với `hmac = 1`, `mode = ModeFile` và keyslot đã LOAD, phần tử kết quả **PHẢI** là HMAC-SHA-256 của message với key đã nạp, đúng REF-002 và REF-003. Bước băm ngoài **PHẢI** do phần cứng tự thực hiện trên đúng lane đó (D34); digest bước trong **PHẢI** không quan sát được từ thanh ghi. | REF-002, REF-003, D34 | Mọi cấu hình | Mô phỏng: TEST-CL3 (RFC 4231 case 1, 2, 6 qua keyring) |
| REQ-FUNC-006 | Keyring **PHẢI** hiện thực: (a) `KEY_CMD.load` tính trạng thái ipad và opad của key trong bộ đệm (byte từ `KEY_LEN` trở đi coi là 0) bằng chế độ RAW của engine (REF-006), ghi vào slot `KEY_SEL`, rồi **xóa bộ đệm key**; (b) `KEY_CMD.clear` xóa bộ đệm và vô hiệu slot `KEY_SEL`; (c) không có đường đọc ngược khóa hay trạng thái ipad/opad ra thanh ghi hoặc cổng nào; (d) khóa không đi ra khỏi phần cứng, không đi qua phần mềm. Một slot chỉ hợp lệ trong `KEY_STATUS.valid` sau khi cả ipad và opad đã xong. | FIPS 198-1 §4; D39 | Mọi cấu hình | Mô phỏng: TEST-CL3, TEST-CL6; kiểm tra mã; mutant (không xóa bộ đệm) |
| REQ-FUNC-007 | Đọc `RES_META` **PHẢI** trả phần tử đầu FIFO với `valid = 1` và lấy phần tử đó ra khỏi FIFO, đồng thời chốt toàn bộ phần tử vào `RES_FRAME_ID`, `RES_LEN`, `RES_CHUNK`, `RES_DIGEST0..7` (các thanh ghi này giữ nguyên cho tới lần đọc `RES_META` kế tiếp có `valid = 1`). Khi FIFO rỗng, đọc `RES_META` **PHẢI** trả `valid = 0` và **PHẢI không** thay đổi các thanh ghi chốt. Hai lần đọc `RES_META` liên tiếp **PHẢI** lấy ra hai phần tử khác nhau. | D39 | Mọi cấu hình | Mô phỏng: TEST-CL6 |
| REQ-FUNC-008 | `irq_o` **PHẢI** bằng `|(IRQ_STATUS & IRQ_EN)`; `IRQ_STATUS.res_avail` **PHẢI** được đặt khi một phần tử mới vào FIFO kết quả; `IRQ_STATUS.err` **PHẢI** được đặt khi một cờ trong `ERR_FLAGS` được đặt; sự kiện đặt trùng cycle với lệnh xóa **PHẢI** thắng (không mất sự kiện, quy ước w1c của reggen). | D33 | Mọi cấu hình | Mô phỏng: TEST-CL6, TEST-CL4 |
| REQ-FUNC-009 | Ghi `CTRL.soft_rst` **PHẢI** hủy mọi message và đoạn đang xử lý, xóa FIFO vào của mọi lane, FIFO đường CPU, FIFO kết quả, cờ lỗi, bộ đếm `PERF_*`, đưa con trỏ vòng tròn về lane 0, và **PHẢI không** xóa keyring hay cấu hình trong `CTRL`/`IRQ_EN`. Sau đó cluster **PHẢI** nhận message mới mà không cần reset. | D39 | Mọi cấu hình | Mô phỏng: TEST-CL8 |
| REQ-FUNC-010 | `PERF_CYCLES` **PHẢI** tăng 1 ở mỗi cycle có ít nhất một lane bận; `PERF_BLOCKS` **PHẢI** tăng 1 ở mỗi block được nén (kể cả block ipad/opad và bước HMAC ngoài). | D39 | Mọi cấu hình | Mô phỏng: TEST-CL9 |
| REQ-IF-001 | Cổng `msg_*` **PHẢI** tuân theo quy ước AXIS của engine (byte đầu ở `[31:24]`, `tkeep` dồn trái, chỉ beat cuối thiếu byte, message rỗng = một beat `tlast` với `tkeep = 0000`) và **PHẢI** lấy `msg_tuser_i` ở beat đầu của mỗi message. `msg_tready_o` **PHẢI** bằng 0 khi `CTRL.en = 0` hoặc `CTRL.src_sel = 1`. | REF-004, REF-006 | Mọi cấu hình | Mô phỏng: TEST-CL1, TEST-CL5 |
| REQ-IF-002 | Ở đường CPU (`CTRL.src_sel = 1`), mỗi lần ghi `CPU_DATA` **PHẢI** đẩy một word vào FIFO đường CPU cùng siêu dữ liệu từ `CPU_MSG_CTRL`/`CPU_MSG_ID`; message **PHẢI** có kết quả giống hệt khi nạp qua AXIS với cùng nội dung và siêu dữ liệu. Đổi nguồn (`src_sel`) **PHẢI** chỉ có hiệu lực ở ranh giới message. | D37, D39 | Mọi cấu hình | Mô phỏng: TEST-CL4 |
| REQ-ERR-001 | Message có vi phạm `tkeep` **PHẢI** đặt `ERR_FLAGS.proto`; `hmac = 1` với keyslot chưa `LOAD`, hoặc `KEY_LEN > 64` lúc `load`, **PHẢI** đặt `ERR_FLAGS.keyslot`; `hmac = 1` với `mode ≠ ModeFile` **PHẢI** đặt `ERR_FLAGS.mode`; ghi `CPU_DATA` khi FIFO đường CPU đầy **PHẢI** đặt `ERR_FLAGS.cpu_full` và bỏ word đó. | D39 | Mọi cấu hình | Mô phỏng: TEST-CL4 |
| REQ-ERR-002 | Message lỗi (proto, keyslot, mode) **PHẢI** vẫn được đọc hết khỏi nguồn (không treo luồng) và tạo đúng một phần tử kết quả với `err = 1` và digest = 0, đúng vị trí theo thứ tự chấp nhận. | D39 | Mọi cấu hình | Mô phỏng: TEST-CL4 |
| REQ-PERF-001 | Với `NumCores = 4`, nguồn AXIS cấp liên tục 1 word/cycle các frame VIDEO ≥ 16 đoạn và bên đọc kết quả đủ nhanh, thông lượng băm dữ liệu **PHẢI** ≥ 3,5 lần thông lượng của cùng cấu hình với `NumCores = 1`. | D27, D39 | `NumCores = 4` | Mô phỏng: TEST-CL7 (đo cycle) |
| REQ-PERF-002 | Khi mọi FIFO vào đầy, `msg_tready_o` **PHẢI** bằng 0 (backpressure) và **PHẢI không** mất hay đổi chỗ word nào. Khi FIFO kết quả đầy, lane **PHẢI** chờ (engine giữ kết quả) chứ không bỏ kết quả. | D39 | Mọi cấu hình | Mô phỏng: TEST-CL5 |
| REQ-CFG-001 | Các tham số `NumCores` (1..8), `InFifoDepth`, `ResFifoDepth`, `CpuFifoDepth` (lũy thừa của 2) **PHẢI** được kiểm tra lúc elaborate; giá trị sai dừng elaboration. `CFG` **PHẢI** phản ánh `NumCores`, log2 `ResFifoDepth`, log2 `InFifoDepth`. | D39 | Mọi cấu hình | Mô phỏng: TEST-CL6 (đọc `CFG`); kiểm tra elaboration |
| REQ-RST-001 | Sau `rst_ni` về 0, cluster **PHẢI** ở trạng thái rỗng: `CTRL.en = 0`, mọi FIFO rỗng, không slot nào hợp lệ, không cờ lỗi, `irq_o = 0`. | D22 | Mọi cấu hình | Mô phỏng: TEST-CL6 |
| REQ-PPA-001 | Cluster `NumCores = 4`, `InFifoDepth = 1024` trên FPGA **PHẢI** dùng ≤ 15% LE của EP4CE115 (≤ 17 172 LE), các FIFO vào **PHẢI** suy ra M9K, và Fmax ≥ 50 MHz (Slow 85C). | D27, D39 | FPGA, `NumCores = 4` | Tổng hợp Quartus: PPA-001, PPA-002 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-N4 | FEAT-001…010 | Không có | AXIS 32 bit + `tuser` 53 bit; APB; `NumCores = 4` | FPGA (mặc định, D27) | Mô phỏng, mutation, tổng hợp |
| CFG-N2 | FEAT-001…010 | Không có | Như trên; `NumCores = 2`, `InFifoDepth` nhỏ hơn (TBD-001) | ASIC (D27) | Mô phỏng, tổng hợp |
| CFG-N1 | FEAT-001…010 | Không có | Như trên; `NumCores = 1` | Đường chuẩn đo hiệu năng (REQ-PERF-001) | Mô phỏng |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

Các khối dưới đây sẽ được hiện thực ở P4. Mỗi module một file `.sv` (guide §2); top viết bằng Emacs AUTO.

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `sha256_cluster_ingress` | Chọn nguồn (AXIS / CPU / key job), lấy `tuser` ở beat đầu, chia đoạn 4 KB ở chế độ VIDEO (đếm `chunk_idx`), đẩy word dữ liệu vào FIFO vào của lane đến lượt, gán lane theo vòng tròn; ghi siêu dữ liệu của job (frame, chunk, độ dài, `tkeep` cuối) vào hàng đợi job của lane | AXIS, FIFO đường CPU, lệnh keyring → FIFO vào + hàng đợi job của từng lane | CLK-SYS / RST-SYS | Đếm word, `chunk_idx`, con trỏ lane |
| `sha256_cluster_lane` (× `NumCores`) | FIFO vào (`prim_fifo_sync`, `InFifoDepth` word dữ liệu), chèn header `SVPL ‖ chunk_idx` ở đầu ra FIFO, `sha256_engine`, tuần tự HMAC (bước trong → bước ngoài tự động, D34), hàng đợi siêu dữ liệu job | FIFO vào → engine → kết quả lane | CLK-SYS / RST-SYS | FIFO vào, hàng đợi job, FSM HMAC |
| `sha256_cluster_keyring` | Bộ đệm key 16 word, 4 slot × (ipad, opad) 2 × 256 bit, cờ hợp lệ; tạo job RAW cho `load`; xóa bộ đệm sau `load` | `KEY_*`, kết quả job khóa từ collect | CLK-SYS / RST-SYS | 4 × 512 bit trạng thái + 512 bit đệm; không có đường đọc |
| `sha256_cluster_collect` | Thu kết quả theo vòng tròn (cùng thứ tự dispatch), chuyển job khóa vào keyring, đẩy phần tử kết quả vào FIFO kết quả (`prim_fifo_sync`), chốt snapshot khi pop | Kết quả lane → FIFO kết quả, keyring | CLK-SYS / RST-SYS | FIFO kết quả, snapshot `RES_*` |
| `sha256_cluster_reg_top` | Khối thanh ghi APB4 (sinh bởi reggen) | `apb_req_i`, `reg2hw`, `hw2reg` | CLK-SYS / RST-SYS | Thanh ghi |
| `sha256_cluster` (top) | Nối các khối, ngắt `irq_o`, bộ đếm `PERF_*`, `soft_rst` | Mọi cổng | CLK-SYS / RST-SYS | Bộ đếm |

## Block diagram

![IP sha256_cluster — kiến trúc dự kiến (vẽ cho đồ án từ hợp đồng này, chưa có RTL)](sha256_cluster_block.svg){width=90%}

## Giao dịch và luồng dữ liệu

1. **Nhận (ingress):** ở beat đầu của message, ingress lấy `msg_tuser_i` (hoặc `CPU_MSG_CTRL`/`CPU_MSG_ID` ở đường CPU). Kiểm tra hợp lệ (`hmac` với slot, `hmac` với VIDEO); nếu sai thì đặt cờ lỗi và tạo job lỗi (REQ-ERR-002).
2. **Chia đoạn:** ở chế độ FILE, cả message là một job. Ở chế độ VIDEO, cứ 1024 word dữ liệu (hoặc hết message) là một job (leaf); `chunk_idx` tăng 1 mỗi job.
3. **Phân lane:** job được giao cho lane `k` (con trỏ vòng tròn, REQ-FUNC-003); các word dữ liệu vào FIFO vào của lane `k`; khi hết job, ingress ghi siêu dữ liệu vào hàng đợi job của lane `k`, tăng con trỏ lane và nhận job kế tiếp (không chờ lane `k` băm xong). FIFO vào chứa một đoạn dữ liệu (1024 word) nên ingress chuyển lane ngay sau khi đẩy hết đoạn.
4. **Băm (lane):** lane lấy job từ hàng đợi job; với leaf, lane gửi cho engine 2 word header `LeafMagic`, `chunk_idx` rồi các word từ FIFO vào (header **không** nằm trong FIFO vào); với HMAC, bước trong dùng `InitLoad` + trạng thái ipad + `len_off = 64`, rồi bước ngoài dùng `InitLoad` + trạng thái opad + `len_off = 64` với 32 byte digest trong (D34), lane không nhận job khác trong lúc đó.
5. **Thu (collect):** collect đọc kết quả của lane `k` đúng lượt vòng tròn; job khóa đi tới keyring, job còn lại tạo một `res_entry_t` vào FIFO kết quả.
6. **Lấy kết quả:** firmware đọc `RES_META` (pop), rồi đọc `RES_*`.

Hệ quả của thứ tự cố định: một message FILE dài trên lane `k` làm các kết quả của message sau (đã xong trên lane khác) phải chờ trong lane; chấp nhận được vì mục tiêu là thứ tự và dùng chính cho đoạn video có kích thước bằng nhau.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Thứ tự phần tử trong FIFO kết quả = thứ tự chấp nhận job (REQ-FUNC-004) | TEST-CL2, TEST-CL5 |
| INV-002 | Bộ đệm key bằng 0 sau mỗi `KEY_CMD.load` hoặc `clear`, và sau reset | TEST-CL6; kiểm tra mã |
| INV-003 | Không có đường tổ hợp hay thanh ghi nào từ keyring tới `reg2hw`/`hw2reg`/cổng ra ngoài trừ qua engine | Kiểm tra mã (review RTL, P4) |
| INV-004 | Mỗi job chấp nhận tạo đúng một phần tử kết quả (hoặc một cập nhật slot với job khóa) | TEST-CL1…CL4 (số kết quả = số job) |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-MSG | AXI4-Stream 32 bit (IHI 0051B) + `TUSER` | Receiver | Vào | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-APB | APB4 (IHI 0024E) | Completer | Vào / ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-IRQ | Ngắt mức | Source | Ra | CLK-SYS | Bắt buộc | Mọi cấu hình |

## Danh sách cổng đầy đủ

Khớp manifest; top `sha256_cluster` sẽ có đúng các cổng này khi hiện thực ở P4.

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock hệ thống | – | Clock | – | Cạnh lên | Mọi |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, tích cực mức thấp | – | Reset | – | Bất đồng bộ | Mọi |
| `msg_tvalid_i` | vào | 1 | Beat hợp lệ | CLK-SYS | Điều khiển | 0 | Cạnh lên | Mọi |
| `msg_tready_o` | ra | 1 | Sẵn sàng nhận beat | CLK-SYS | Điều khiển | 0 | Tổ hợp từ trạng thái FIFO và `CTRL` | Mọi |
| `msg_tdata_i` | vào | 32 | 4 byte, byte đầu ở [31:24] | CLK-SYS | Dữ liệu | – | Khi nhận beat | Mọi |
| `msg_tkeep_i` | vào | 4 | Byte hợp lệ (dồn trái) | CLK-SYS | Dữ liệu | – | Khi nhận beat | Mọi |
| `msg_tlast_i` | vào | 1 | Beat cuối của message | CLK-SYS | Dữ liệu | – | Khi nhận beat | Mọi |
| `msg_tuser_i` | vào | 53 (`msg_user_t`) | `{frame_id[31:0], stream_id[15:0], mode[1:0], hmac, keyslot[1:0]}` | CLK-SYS | Kênh phụ | – | Beat đầu | Mọi |
| `apb_req_i` | vào | `apb_pkg::apb_req_t` | Yêu cầu APB4 | CLK-SYS | Bus | 0 | Theo APB | Mọi |
| `apb_rsp_o` | ra | `apb_pkg::apb_rsp_t` | Đáp ứng APB4 (`PREADY` luôn 1) | CLK-SYS | Bus | – | Theo APB | Mọi |
| `irq_o` | ra | 1 | Ngắt mức `|(IRQ_STATUS & IRQ_EN)` | CLK-SYS | Ngắt | 0 | Thanh ghi | Mọi |

## Hành vi giao thức

- Một message AXIS là chuỗi beat kết thúc bằng beat `msg_tlast_i = 1`. `msg_tuser_i` chỉ được lấy ở beat đầu; bên nguồn **NÊN** giữ nó ổn định suốt message.
- Quy ước `tkeep` như engine (REF-006); vi phạm đặt `ERR_FLAGS.proto` (REQ-ERR-001).
- Ở đường CPU, firmware đặt `CPU_MSG_CTRL.sof` rồi ghi word đầu vào `CPU_DATA`; đặt `last` (và `last_keep`) trước khi ghi word cuối. Mỗi lần ghi `CPU_DATA` đẩy một word; `CPU_MSG_CTRL.sof` và `last` tự mang ý nghĩa cho word kế tiếp. Chi tiết trình tự: mục Trình tự lập trình.
- APB: truy cập thanh ghi không có wait state (`PREADY = 1`).

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `irq_o` (`IRQ_STATUS.res_avail`) | Mức cao | Một phần tử mới vào FIFO kết quả | Ghi 1 vào `IRQ_STATUS.res_avail` | `IRQ_EN.res_avail` | Không (một miền) | 0 |
| `irq_o` (`IRQ_STATUS.err`) | Mức cao | Một cờ trong `ERR_FLAGS` được đặt | Ghi 1 vào `IRQ_STATUS.err` (và xóa cờ ở `ERR_FLAGS`) | `IRQ_EN.err` | Không | 0 |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Nguồn AXIS | Bên nguồn **PHẢI** tuân quy ước `tkeep` và chỉ đổi `msg_tuser_i` ở ranh giới message. | Đã chốt |
| Địa chỉ | Khối thanh ghi (cửa sổ 512 byte, `addr_width = 9`) nằm sau cầu AXI→APB ở `0x5000_0000` (spec §4, D33); cầu và memory map thuộc bên tích hợp. | Đã chốt |
| Ngắt | `irq_o` nối vào nguồn 6 của PLIC (spec §4.1). | Đã chốt |
| Firmware | Firmware **PHẢI** lấy kết quả bằng `RES_META` trước khi đọc `RES_*`; **PHẢI** tự băm key dài hơn 64 byte trước khi nạp. | Đã chốt |
| Hai nguồn | Bên tích hợp **PHẢI** chỉ cho một nguồn có hiệu lực mỗi lúc qua `CTRL.src_sel`; MAC trực tiếp và DMA dùng chung cổng AXIS qua bộ chọn nguồn đặt trước cluster (D37). | Đã chốt |
| Độ sâu cho ASIC | `InFifoDepth` và việc dùng macro OpenRAM cho FIFO vào trên ASIC. | TBD-001 |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 của SoC | Một miền duy nhất | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| Không áp dụng: một miền clock (D27) | | | | |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ đặt, đồng bộ nhả (ở mức SoC) | Toàn IP, kể cả keyring | Đồng bộ với CLK-SYS | Trạng thái rỗng (REQ-RST-001) |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Tên tham số `UpperCamelCase` (D22). **Tạm thời (đến P4)** bảng này là nguồn của các tham số vì manifest chưa khai báo chúng (top hiện là `sha256_cluster_reg_top`, chưa có top `sha256_cluster`); khi làm P4 manifest khai báo lại và trở thành nguồn duy nhất (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `NumCores` | Số lane song song | 4 | 1..8 | lane | – | Thông lượng, LE; `CFG.num_cores`, `STATUS.busy` |
| `InFifoDepth` | Độ sâu FIFO vào của mỗi lane | 1024 | Lũy thừa của 2; ≥ 1024 để một đoạn nằm gọn | word 32 bit | – | M9K (4 cho 1024); thông lượng khi nhỏ hơn một đoạn |
| `ResFifoDepth` | Độ sâu FIFO kết quả | 16 | Lũy thừa của 2 | phần tử (`ResEntryWidth` bit) | – | `CFG.res_log2`; độ trễ chịu được của firmware |
| `CpuFifoDepth` | Độ sâu FIFO đường CPU | 16 | Lũy thừa của 2, ≤ 255 | word | – | `CPU_FIFO_LVL` |
| `DoubleBuf` | Cấu hình engine (D18) | 1 | 0, 1 | – | – | 65 hoặc 81 cycle/block; LE |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `msg_tdata_i` | 32 bit | Byte đầu ở [31:24] (big-endian) | – | – |
| `msg_user_t` | 53 bit | `{frame_id[31:0], stream_id[15:0], mode[1:0], hmac, keyslot[1:0]}` (`sha256_cluster_pkg`) | – | – |
| `chunk_idx`, `frame_id`, `n_chunks` (trong header) | 32 bit | Không dấu, big-endian trong header (D32) | `chunk_idx` ở `RES_CHUNK` rộng 16 bit | `chunk_idx` quay vòng sau 65 536 đoạn: một frame không được vượt 65 536 đoạn (256 MB) |
| `res_entry_t` | 357 bit | `frame_id`, `stream_id`, `mode`, `hmac`, `err`, `chunk_idx`, `last_chunk`, `len_bytes`, `digest` | – | – |
| `digest` | 256 bit | H0 ở [255:224] | – | – |
| Header leaf | 8 byte | `"SVPL"` (`0x5356504C`) ‖ `chunk_idx` (32 bit) | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Chế độ của một message là `mode` lấy ở beat đầu:

| `mode` | Tên | Hành vi |
|---|---|---|
| 0 | `ModeFile` | Một job cho cả message; digest SHA-256 chuẩn hoặc HMAC |
| 1 | `ModeVideo720` | Chia đoạn 4 KB, leaf `SVPL` |
| 2 | `ModeVideo1080` | Như 1 (khác ở phía ứng dụng) |
| 3 | Dự trữ | Coi như message lỗi `ERR_FLAGS.mode` (REQ-ERR-001) |

Chi tiết FSM của ingress, lane và collect sẽ được mô tả ở P4 khi có RTL (TBD-002).

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Băm message FILE | `CTRL.en = 1`, message qua AXIS hoặc CPU | Một job trên lane đến lượt | Một phần tử kết quả | ≈ 65 cycle/block + chờ lượt |
| OP-002 Băm frame VIDEO | Như trên, `mode ≠ 0` | N job (đoạn) trên các lane theo vòng tròn | N phần tử, đúng thứ tự | ≈ 65 × 65 cycle/đoạn/lane (đoạn 4104 byte = 65 block) |
| OP-003 HMAC | Keyslot đã LOAD, `hmac = 1`, FILE | Bước trong rồi bước ngoài trên cùng lane | Một phần tử HMAC | Thêm 2 block (opad) so với băm thường |
| OP-004 Nạp key | `KEY_DATA` × n, `KEY_LEN`, `KEY_SEL`, `KEY_CMD.load` | Hai job RAW (ipad, opad); xóa bộ đệm | `KEY_STATUS.valid[slot] = 1` | 2 block + chờ lượt |
| OP-005 Lấy kết quả | FIFO kết quả không rỗng | Đọc `RES_META`, rồi `RES_*` | Một phần tử ra khỏi FIFO | 2 cycle APB mỗi thanh ghi |
| OP-006 Hủy mềm | Ghi `CTRL.soft_rst` | Xóa trạng thái (REQ-FUNC-009) | Cluster rỗng, keyring giữ nguyên | Vài cycle |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản (thành công / lỗi / biên) | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-005 Lấy kết quả | Pop: `RES_META` đọc → xung `_re` → chốt snapshot | `psel`, `penable`, `res_meta_re`, `res_*` | TBD-003 (chưa vẽ; P4) |

## Phân xử, đệm và thông lượng

- **Thông lượng lý thuyết một lane:** 65 cycle/block (DoubleBuf = 1) ≈ 49,2 MB/s ở 50 MHz; đoạn 4 KB (+ header 8 byte) là 65 block ≈ 4225 cycle.
- **N lane:** cứ một đoạn đến sau 1024 cycle (nguồn 1 word/cycle) và N lane nhận N đoạn trong ≈ 4225 cycle, nên N = 4 gần cân bằng (≈ 4225/4 = 1056 cycle/đoạn), thông lượng ≈ 3,9× một lane (REQ-PERF-001 đặt ngưỡng 3,5×).
- **Backpressure:** `msg_tready_o = 0` khi FIFO vào của lane đến lượt đầy; lane chờ khi FIFO kết quả đầy (REQ-PERF-002).
- **Đường CPU:** CPU chậm hơn nhiều (một word mỗi lần ghi APB); dùng cho message nhỏ (tầng 2 Merkle, hash chain, HMAC của tag).

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| MEM-001 | FIFO vào mỗi lane (`prim_fifo_sync`) | `InFifoDepth` × 32 | Ghi ingress, đọc lane | FWFT, 2 cycle ghi → đọc | Không | Rỗng sau reset/`soft_rst` | Không | FPGA: 4 M9K cho 1024 × 32 (REF-007) |
| MEM-002 | FIFO kết quả (`prim_fifo_sync`) | `ResFifoDepth` × 357 | Ghi collect, đọc reg_top | FWFT | Không | Rỗng | Không | FPGA: M9K hoặc flip-flop tùy độ sâu |
| MEM-003 | FIFO đường CPU (`prim_fifo_sync`) | `CpuFifoDepth` × 32 | Ghi reg_top (`CPU_DATA`), đọc ingress | FWFT | Không | Rỗng | Không | Flip-flop/M9K tùy độ sâu |
| MEM-004 | Keyring | 4 slot × 2 × 256 bit | Ghi từ collect, đọc bởi lane (nạp vào engine) | – | Không | Không hợp lệ sau reset | Không | Flip-flop; không có đường đọc ra thanh ghi |
| MEM-005 | Bộ đệm key | 16 × 32 bit | Ghi `KEY_DATA`, đọc ingress (tạo job RAW) | – | Không | Xóa sau `load`/`clear`/reset | Không | Flip-flop; không có đường đọc |

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Nguồn duy nhất: `hw/ip/sha256_cluster/data/sha256_cluster_regs.yml` (D25), sinh `rtl/sha256_cluster_reg_pkg.sv`, `rtl/sha256_cluster_reg_top.sv` (APB4 Completer), `sw/sha256_cluster_regs.h` và bảng dưới đây bằng `util/reggen`. Base `0x5000_0000`, cửa sổ 512 byte.

<!-- BEGIN GENERATED: regs -->
*Bảng sinh tự động từ `data/sha256_cluster_regs.yml` bởi `util/reggen/reggen.py` — không sửa tay.*

| Offset | Thanh ghi | Mô tả |
|---|---|---|
| `0x000` | `ID` | Mã nhận dạng 0x5348_4132 ("SHA2") |
| `0x004` | `CFG` | Cấu hình đã elaborate (NumCores, độ sâu FIFO) |
| `0x008` | `CTRL` | Điều khiển chung |
| `0x00c` | `STATUS` | Trạng thái |
| `0x010` | `IRQ_EN` | Cho phép ngắt |
| `0x014` | `IRQ_STATUS` | Trạng thái ngắt (w1c); irq_o = |(IRQ_STATUS & IRQ_EN) |
| `0x018` | `ERR_FLAGS` | Cờ lỗi dính (w1c); message lỗi vẫn tạo một phần tử kết quả có cờ err |
| `0x020` | `PERF_CYCLES` | Số cycle có ít nhất một lane bận (đo hiệu năng) |
| `0x024` | `PERF_BLOCKS` | Tổng số block đã nén |
| `0x040` | `CPU_MSG_CTRL` | Siêu dữ liệu của message do CPU nạp (đường CPU) |
| `0x044` | `CPU_MSG_ID` | frame_id của message do CPU nạp |
| `0x048` | `CPU_DATA` | Ghi một word dữ liệu vào FIFO đường CPU (byte đầu ở bit 31:24) |
| `0x04c` | `CPU_FIFO_LVL` | Chỗ trống trong FIFO đường CPU |
| `0x080` | `KEY_SEL` | Chọn keyslot cho KEY_CMD |
| `0x084` | `KEY_LEN` | Độ dài key (byte) |
| `0x088` | `KEY_DATA` | Ghi key tuần tự 16 word vào bộ đệm key; không đọc ngược được |
| `0x08c` | `KEY_CMD` | Lệnh keyring |
| `0x090` | `KEY_STATUS` | Trạng thái keyring |
| `0x100` | `RES_META` | Phần tử đầu FIFO kết quả. Đọc thanh ghi này lấy phần tử đầu ra khỏi FIFO và chốt nó vào RES_FRAME_ID, RES_LEN, RES_CHUNK, RES_DIGEST* (đọc tạo xung `_re`) |
| `0x104` | `RES_FRAME_ID` | frame_id của phần tử vừa lấy |
| `0x108` | `RES_LEN` | Độ dài dữ liệu của phần tử vừa lấy |
| `0x10c` | `RES_CHUNK` | Số thứ tự đoạn của phần tử vừa lấy (chế độ VIDEO) |
| `0x120` | `RES_DIGEST0` | Digest word 0 (H0) |
| `0x124` | `RES_DIGEST1` | Digest word 1 |
| `0x128` | `RES_DIGEST2` | Digest word 2 |
| `0x12c` | `RES_DIGEST3` | Digest word 3 |
| `0x130` | `RES_DIGEST4` | Digest word 4 |
| `0x134` | `RES_DIGEST5` | Digest word 5 |
| `0x138` | `RES_DIGEST6` | Digest word 6 |
| `0x13c` | `RES_DIGEST7` | Digest word 7 |

| Thanh ghi | Field | Bit | Quyền | Reset | Mô tả |
|---|---|---|---|---|---|
| `ID` | `id` | 31:0 | RO | `0x0` | hằng số do phần cứng cấp |
| `CFG` | `in_log2` | 27:24 | RO | `0x0` | log2 độ sâu FIFO vào của mỗi lane (word) |
| `CFG` | `has_chunking` | 17 | RO | `0x0` | có chế độ VIDEO chia đoạn 4 KB (luôn 1) |
| `CFG` | `has_hmac` | 16 | RO | `0x0` | có HMAC và keyring (luôn 1) |
| `CFG` | `res_log2` | 15:8 | RO | `0x0` | log2 độ sâu FIFO kết quả |
| `CFG` | `num_cores` | 7:0 | RO | `0x0` | NumCores (1..8) |
| `CTRL` | `soft_rst` | 2 | W1P | `0x0` | ghi 1: hủy mọi message đang xử lý, xóa FIFO vào, FIFO kết quả và cờ lỗi (giữ keyring) |
| `CTRL` | `src_sel` | 1 | RW | `0x0` | nguồn message: 0 = AXIS, 1 = CPU (đổi ở ranh giới message) |
| `CTRL` | `en` | 0 | RW | `0x0` | 1 = nhận message mới; 0 = msg_tready_o = 0 và đường CPU bị chặn |
| `STATUS` | `key_busy` | 18 | RO | `0x0` | đang tính trạng thái ipad/opad (sau KEY_CMD.load) |
| `STATUS` | `res_full` | 17 | RO | `0x0` | FIFO kết quả đầy (lane chờ, message sau bị chặn) |
| `STATUS` | `res_empty` | 16 | RO | `0x0` | FIFO kết quả rỗng |
| `STATUS` | `busy` | 7:0 | RO | `0x0` | bit i = 1: lane i đang xử lý hoặc còn dữ liệu |
| `IRQ_EN` | `err` | 1 | RW | `0x0` | ngắt khi có lỗi |
| `IRQ_EN` | `res_avail` | 0 | RW | `0x0` | ngắt khi có kết quả |
| `IRQ_STATUS` | `err` | 1 | W1C | `0x0` | có cờ lỗi mới trong ERR_FLAGS |
| `IRQ_STATUS` | `res_avail` | 0 | W1C | `0x0` | có ít nhất một kết quả mới kể từ lần xóa |
| `ERR_FLAGS` | `mode` | 3 | W1C | `0x0` | hmac = 1 với chế độ VIDEO (HMAC chỉ áp dụng cho message không chia đoạn) |
| `ERR_FLAGS` | `cpu_full` | 2 | W1C | `0x0` | ghi CPU_DATA khi FIFO đường CPU đầy (word bị bỏ) |
| `ERR_FLAGS` | `keyslot` | 1 | W1C | `0x0` | HMAC với keyslot chưa LOAD, hoặc KEY_LEN > 64 |
| `ERR_FLAGS` | `proto` | 0 | W1C | `0x0` | tkeep sai quy ước ở message AXIS/CPU (proto_err của engine) |
| `PERF_CYCLES` | `cycles` | 31:0 | RO | `0x0` | bộ đếm; xóa khi soft_rst hoặc reset |
| `PERF_BLOCKS` | `blocks` | 31:0 | RO | `0x0` | bộ đếm; xóa khi soft_rst hoặc reset |
| `CPU_MSG_CTRL` | `stream_id` | 31:16 | RW | `0x0` | stream_id đưa vào kết quả |
| `CPU_MSG_CTRL` | `last_keep` | 15:8 | RW | `0x4` | số byte hợp lệ (1..4) của word cuối; 0 = message rỗng |
| `CPU_MSG_CTRL` | `mode` | 7:6 | RW | `0x0` | 0 = FILE, 1 = VIDEO_720P, 2 = VIDEO_1080P |
| `CPU_MSG_CTRL` | `keyslot` | 5:4 | RW | `0x0` | chọn keyslot 0..3 |
| `CPU_MSG_CTRL` | `hmac` | 2 | RW | `0x0` | message dùng HMAC (key trong keyslot) |
| `CPU_MSG_CTRL` | `last` | 1 | RW | `0x0` | word kế tiếp là word cuối của message |
| `CPU_MSG_CTRL` | `sof` | 0 | RW | `0x0` | word kế tiếp ghi vào CPU_DATA là word đầu của message mới |
| `CPU_MSG_ID` | `frame_id` | 31:0 | RW | `0x0` | frame_id |
| `CPU_DATA` | `word` | 31:0 | WO | `0x0` | word dữ liệu; mỗi lần ghi là một lần đẩy |
| `CPU_FIFO_LVL` | `free` | 7:0 | RO | `0x0` | số word còn ghi được |
| `KEY_SEL` | `slot` | 1:0 | RW | `0x0` | keyslot 0..3 |
| `KEY_LEN` | `len` | 6:0 | RW | `0x0` | độ dài key tính theo byte, 0..64 (key dài hơn phải được firmware băm trước) |
| `KEY_DATA` | `word` | 31:0 | WO | `0x0` | word key; word thứ 16 là word cuối, ghi thêm sẽ quay vòng |
| `KEY_CMD` | `clear` | 1 | W1P | `0x0` | xóa bộ đệm key và vô hiệu keyslot KEY_SEL |
| `KEY_CMD` | `load` | 0 | W1P | `0x0` | tính trạng thái ipad/opad của key trong bộ đệm cho keyslot KEY_SEL, rồi xóa bộ đệm |
| `KEY_STATUS` | `busy` | 8 | RO | `0x0` | đang tính ipad/opad |
| `KEY_STATUS` | `valid` | 3:0 | RO | `0x0` | bit i = 1: keyslot i đã LOAD |
| `RES_META` | `valid` | 31 | RO | `0x0` | 1 = có phần tử (đã được lấy ra); 0 = FIFO rỗng và các RES_* không đổi |
| `RES_META` | `err` | 19 | RO | `0x0` | message lỗi (xem ERR_FLAGS); digest = 0 |
| `RES_META` | `hmac` | 18 | RO | `0x0` | kết quả là HMAC |
| `RES_META` | `mode` | 17:16 | RO | `0x0` | chế độ của message |
| `RES_META` | `stream_id` | 15:0 | RO | `0x0` | stream_id của message |
| `RES_FRAME_ID` | `frame_id` | 31:0 | RO | `0x0` | frame_id |
| `RES_LEN` | `len` | 31:0 | RO | `0x0` | số byte dữ liệu (không tính header SVPL của đoạn) |
| `RES_CHUNK` | `last_chunk` | 16 | RO | `0x0` | đoạn cuối của frame (luôn 1 với FILE) |
| `RES_CHUNK` | `chunk_idx` | 15:0 | RO | `0x0` | chỉ số đoạn trong frame (0 với FILE) |
| `RES_DIGEST0` | `word` | 31:0 | RO | `0x0` | digest[255:224] |
| `RES_DIGEST1` | `word` | 31:0 | RO | `0x0` | digest[223:192] |
| `RES_DIGEST2` | `word` | 31:0 | RO | `0x0` | digest[191:160] |
| `RES_DIGEST3` | `word` | 31:0 | RO | `0x0` | digest[159:128] |
| `RES_DIGEST4` | `word` | 31:0 | RO | `0x0` | digest[127:96] |
| `RES_DIGEST5` | `word` | 31:0 | RO | `0x0` | digest[95:64] |
| `RES_DIGEST6` | `word` | 31:0 | RO | `0x0` | digest[63:32] |
| `RES_DIGEST7` | `word` | 31:0 | RO | `0x0` | digest[31:0] |
<!-- END GENERATED: regs -->

## Trình tự lập trình

**Khởi tạo:** ghi `CTRL.en = 1`; đặt `IRQ_EN`; chọn `CTRL.src_sel` (0 = AXIS, 1 = CPU).

**Nạp key (một lần cho mỗi key):**

1. Ghi `KEY_SEL.slot`, `KEY_LEN.len` (≤ 64).
2. Ghi 16 word vào `KEY_DATA` (word thứ nhất là 4 byte đầu của key; byte từ `KEY_LEN` trở đi bị coi là 0 dù ghi gì).
3. Ghi `KEY_CMD.load`; chờ `KEY_STATUS.busy = 0` và `KEY_STATUS.valid[slot] = 1`.

**Băm message qua CPU (`src_sel = 1`):** với mỗi message: ghi `CPU_MSG_ID`; ghi `CPU_MSG_CTRL` với `sof = 1`, `hmac`, `keyslot`, `mode`, `stream_id`; ghi các word vào `CPU_DATA` (kiểm `CPU_FIFO_LVL`); trước word cuối, đặt `CPU_MSG_CTRL.last = 1` và `last_keep`. Message rỗng: `last = 1`, `last_keep = 0`, không ghi word nào và ghi một lần `CPU_DATA` bất kỳ làm "kích hoạt" (TBD-004: cách kết thúc message rỗng đường CPU).

**Băm qua AXIS (`src_sel = 0`):** bên nguồn gửi message kèm `msg_tuser_i`.

**Lấy kết quả (ngắt hoặc thăm dò):** khi `IRQ_STATUS.res_avail` hoặc `STATUS.res_empty = 0`: đọc `RES_META`; nếu `valid = 1` thì đọc `RES_FRAME_ID`, `RES_LEN`, `RES_CHUNK`, `RES_DIGEST0..7`; lặp tới khi `valid = 0`; xóa `IRQ_STATUS.res_avail`.

**Kiểm tra lỗi:** đọc `ERR_FLAGS`; xóa bằng cách ghi 1.

## Kết nối thanh ghi với thiết kế

| Trường | Điều khiển / quan sát |
|---|---|
| `CTRL.en`, `CTRL.src_sel` | Cho phép ingress, chọn nguồn |
| `CTRL.soft_rst` (xung) | Hủy mềm toàn cụm (REQ-FUNC-009) |
| `STATUS.*` | `busy` của từng lane, cờ đầy/rỗng của FIFO kết quả, `key_busy` |
| `CPU_DATA` (`_qe`) | Xung đẩy một word vào FIFO đường CPU |
| `KEY_DATA` (`_qe`) | Xung ghi một word vào bộ đệm key |
| `KEY_CMD.load`, `.clear` (xung) | Lệnh keyring |
| `RES_META` (`_re`) | Xung pop FIFO kết quả và chốt snapshot |
| `RES_*` | Phản ánh snapshot đã chốt |
| `IRQ_STATUS.*`, `ERR_FLAGS.*` (w1c) | Phần cứng đặt, firmware xóa |

## Hành vi truy cập bus

Do reggen sinh (D33): không wait state; ghi hoặc đọc vào địa chỉ không có thanh ghi, ghi thiếu strobe (không đủ 4 byte) trả `PSLVERR = 1`, giao dịch lỗi không đổi trạng thái và đọc trả 0; `PPROT` bỏ qua. Ghi vào thanh ghi chỉ đọc không đổi trạng thái. Đọc `RES_META` có tác dụng phụ (pop): chỉ đọc một lần cho mỗi phần tử.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | `tkeep` sai quy ước ở message AXIS/CPU | `ERR_FLAGS.proto`; message có kết quả với `err = 1` | `IRQ_STATUS.err` | Ghi 1 vào cờ | 0 |
| ERR-002 | `hmac = 1` với keyslot chưa LOAD, hoặc `KEY_LEN > 64` lúc `load` | `ERR_FLAGS.keyslot`; message có kết quả `err = 1`; `load` bị bỏ | `IRQ_STATUS.err` | Nạp key đúng, ghi 1 vào cờ | 0 |
| ERR-003 | `hmac = 1` với `mode ≠ ModeFile`, hoặc `mode = 3` | `ERR_FLAGS.mode`; message có kết quả `err = 1` | `IRQ_STATUS.err` | Ghi 1 vào cờ | 0 |
| ERR-004 | Ghi `CPU_DATA` khi FIFO đường CPU đầy | `ERR_FLAGS.cpu_full`; word bị bỏ (message có thể sai độ dài) | `IRQ_STATUS.err` | Hủy mềm hoặc nạp lại message | 0 |
| ERR-005 | `soft_rst` trong lúc đang có message | Message dở bị hủy; không có kết quả cho message đó | Không | Gửi lại | Không áp dụng |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA (khi có RTL): sv2v 0.0.13 → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7, ràng buộc 100 MHz, virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/summary.csv`.

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Diện tích FPGA | ≤ 15% LE (≤ 17 172) | `NumCores = 4`, `InFifoDepth = 1024` | Quartus fit | Chưa đo (chưa có RTL) | Cứng (REQ-PPA-001) |
| PPA-002 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C | Quartus STA | Chưa đo | Cứng |
| PPA-003 | Thông lượng | ≥ 3,5× so với `NumCores = 1` | 4 lane, nguồn 1 word/cycle | cocotb (TEST-CL7) | Chưa đo | Cứng (REQ-PERF-001) |
| PPA-004 | Khối nhớ M9K | 4 × 4 (FIFO vào) + FIFO kết quả | `NumCores = 4` | Quartus fit | Chưa đo; số của `prim_fifo_sync` 32 × 1024 = 4 M9K (BLK-FIFOSYNC-001) | Mục tiêu |
| PPA-005 | Diện tích / tần số ASIC | TBD | SKY130, OpenLane2 | OpenLane2 | Chưa đo | – |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng. Top và các wrapper viết bằng Emacs AUTO (`util/vauto.sh`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `sha256_cluster` | Top | – | CLK-SYS / RST-SYS | IF-MSG, IF-APB, IF-IRQ |
| `sha256_cluster_reg_top` | Khối thanh ghi (sinh tự động) | `u_reg` | CLK-SYS / RST-SYS | IF-APB, `reg2hw`/`hw2reg` |
| `sha256_cluster_ingress` | Chọn nguồn, chia đoạn, phân lane | `u_ingress` | CLK-SYS / RST-SYS | IF-MSG, FIFO đường CPU, lane |
| `sha256_cluster_lane` | FIFO vào + header + engine + HMAC | `g_lane[i].u_lane` | CLK-SYS / RST-SYS | Ingress → collect |
| `sha256_engine` | Nén SHA-256 (IP `sha256`) | `u_engine` trong lane | CLK-SYS / RST-SYS | AXIS nội bộ, kết quả |
| `prim_fifo_sync` | FIFO | `u_in_fifo`, `u_res_fifo`, `u_cpu_fifo` | CLK-SYS | valid/ready |
| `sha256_cluster_keyring` | Khóa HMAC | `u_keyring` | CLK-SYS / RST-SYS | Reg, lane |
| `sha256_cluster_collect` | Thu theo vòng tròn, FIFO kết quả | `u_collect` | CLK-SYS / RST-SYS | Lane, reg |

Hiện có: `sha256_cluster_pkg` (kiểu, hằng số), `sha256_cluster_reg_pkg`, `sha256_cluster_reg_top` (sinh tự động).

## Giả định tổng hợp

Không latch; reset bất đồng bộ; không dùng primitive riêng của vendor; bộ nhớ lớn qua `prim_fifo_sync` (suy ra M9K).

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Bench `cluster` (`hw/ip/sha256_cluster/dv/`, viết ở P5) so DUT với mô hình Python (`hashlib`, `hmac`, mô hình leaf/header D32) cho mọi độ dài và mọi cấu hình `NumCores` ∈ {1, 2, 4}. **Chưa hiện thực.**

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-CL1 | REQ-FUNC-001, REQ-IF-001 | FILE: độ dài 0..200 byte và message lớn, AXIS | Khớp `hashlib` | Biên, ngẫu nhiên | N1, N2, N4 |
| TEST-CL2 | REQ-FUNC-002, 003, 004 | VIDEO: frame nhiều đoạn, đoạn cuối ngắn, chia hết 4096, rỗng; số đoạn không chia hết cho `NumCores` | Mọi leaf khớp D32 theo đúng thứ tự | Có định hướng | N1, N2, N4 |
| TEST-CL3 | REQ-FUNC-005, 006 | Nạp key qua keyring, HMAC: RFC 4231 case 1, 2, 6 và CAVP HMAC [L=32] | Khớp RFC 4231, CAVP | Vector chính thức | N1, N4 |
| TEST-CL4 | REQ-IF-002, REQ-ERR-001, 002, REQ-FUNC-008 | Đường CPU (kết quả giống AXIS), tầng 2 Merkle `SVPN`; mọi mã lỗi và message lỗi có kết quả `err` | Khớp mô hình; cờ đúng; không treo | Có định hướng | N1, N4 |
| TEST-CL5 | REQ-FUNC-004, REQ-PERF-002 | Khoảng nghỉ `tvalid` và backpressure đọc kết quả ngẫu nhiên, FIFO kết quả đầy | Đúng thứ tự, không mất | Ngẫu nhiên | N1, N2, N4 |
| TEST-CL6 | REQ-FUNC-006, 007, 008, REQ-CFG-001, REQ-RST-001 | Thanh ghi: reset, `CFG`, pop `RES_META`, hai lần đọc liên tiếp, IRQ w1c, key không đọc ngược được, bộ đệm key xóa sau `load` | Đúng đặc tả | Có định hướng | N4 |
| TEST-CL7 | REQ-PERF-001, REQ-FUNC-003 | 16 đoạn liên tục, đo cycle `NumCores` = 4 so với 1 | Tỷ số ≥ 3,5 | Hiệu năng | N1, N4 |
| TEST-CL8 | REQ-FUNC-009 | `soft_rst` giữa chừng, rồi gửi message mới | Sạch, keyring giữ nguyên | Biên | N4 |
| TEST-CL9 | REQ-FUNC-010 | Bộ đếm `PERF_*` | Khớp số block/cycle | Có định hướng | N4 |

## Mô hình tham chiếu và vector chính thức

`hw/dv/common/sha256_model.py`, `hashlib`, `hmac`; mô hình leaf/node theo D32 (viết ở P5); vector: RFC 4231, NIST CAVP HMAC.rsp (đã có trong `docs/references/test_vectors/`).

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA và coverage chức năng (TBD-005) | – |

## Mutation test

Nguồn (P5): `dv/mutants.yml`; chạy `make mutate IP=sha256_cluster`. Mục tiêu ≥ 10 mutant, 100% bị bắt: sai header `SVPL`, sai thứ tự vòng tròn dispatch/thu, `ipad` ↔ `opad`, không chặn lane khi chạy bước ngoài, không xóa bộ đệm key, sai `chunk_idx`, mất cờ lỗi, đoạn cuối tính sai độ dài. **Chưa hiện thực.**

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| Chưa có (P5) | | |

## Kết quả

Chưa có RTL nên chưa có kết quả mô phỏng. Trạng thái các bước khác: unit test của `reggen` (13/13) và mutation của `reggen` (13/13) đã chạy cho generator, không phải cho IP này.

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | TBD-006: chèn scan ở mức chip (OpenLane2) nếu làm; IP không có cổng DFT riêng |
| Clock / reset khi test | `rst_ni` phải điều khiển được trực tiếp ở chế độ test |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz, D27) | `derive_clock_uncertainty` | Một nhóm | `syn/sha256_cluster.sdc`: TBD-007 |

## Ngân sách timing giao tiếp

Chưa có RTL. Dự kiến: `msg_tready_o` là tổ hợp từ trạng thái FIFO vào của lane đến lượt (không phụ thuộc đầu vào cùng cycle); `irq_o` là tổ hợp từ hai thanh ghi; đường APB không có wait state.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| Không có | | | | | | | |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Dư > 60% so với 50 MHz (từng engine đo riêng 84–87 MHz, BLK-SHA256-001); cần đo lại khi ghép 4 lane |
| ASIC (SKY130, OpenLane2) | `NumCores = 2`; FIFO vào có thể dùng OpenRAM (TBD-001) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Khóa HMAC vào qua `KEY_DATA` rồi chỉ tồn tại dưới dạng trạng thái ipad/opad trong keyring; không có đường đọc ra; phần mềm không thấy khóa sau khi nạp (REQ-FUNC-006) | Kiểm tra mã (INV-003); TEST-CL6 |
| Xóa bí mật | Bộ đệm key xóa sau `load`; trạng thái slot xóa bởi `KEY_CMD.clear` và reset. **Không** xóa FIFO vào của engine sau HMAC: FIFO chứa dữ liệu message, không chứa khóa. Trạng thái ipad/opad còn trong `chain_q`/`ld_state_q` của engine sau mỗi message HMAC (TBD-002 của BLK-SHA256-001) | TBD-008: xóa bí mật trong lane/engine |
| Cách ly kênh kề | Không chống tấn công kênh kề hay lỗi (như OpenTitan HMAC, ngoài phạm vi đồ án) | Không áp dụng |
| Độ tin cậy dữ liệu | Không có parity/ECC; dựa vào CRC Ethernet và HMAC ở mức hệ thống | Không áp dụng |

# Ma trận truy vết yêu cầu → kiểm chứng

Mọi trạng thái đều "chưa chạy" vì chưa có RTL (v0.1).

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | ingress, lane | TEST-CL1 | Mô phỏng | N1, N2, N4 | Chưa chạy |
| REQ-FUNC-002 | ingress, lane | TEST-CL2 | Mô phỏng | N1, N2, N4 | Chưa chạy |
| REQ-FUNC-003 | ingress | TEST-CL2, CL7; mutant | Mô phỏng, mutation | N2, N4 | Chưa chạy |
| REQ-FUNC-004 | collect | TEST-CL2, CL5 | Mô phỏng | N1, N2, N4 | Chưa chạy |
| REQ-FUNC-005 | lane | TEST-CL3 | Mô phỏng | N1, N4 | Chưa chạy |
| REQ-FUNC-006 | keyring, ingress, collect | TEST-CL3, CL6; mutant | Mô phỏng, mutation, kiểm tra mã | N4 | Chưa chạy |
| REQ-FUNC-007 | collect, reg_top | TEST-CL6 | Mô phỏng | N4 | Chưa chạy |
| REQ-FUNC-008 | top | TEST-CL4, CL6 | Mô phỏng | N4 | Chưa chạy |
| REQ-FUNC-009 | top | TEST-CL8 | Mô phỏng | N4 | Chưa chạy |
| REQ-FUNC-010 | top | TEST-CL9 | Mô phỏng | N4 | Chưa chạy |
| REQ-IF-001 | ingress | TEST-CL1, CL5 | Mô phỏng | N1, N2, N4 | Chưa chạy |
| REQ-IF-002 | ingress, reg_top | TEST-CL4 | Mô phỏng | N1, N4 | Chưa chạy |
| REQ-ERR-001 | ingress, keyring | TEST-CL4 | Mô phỏng | N1, N4 | Chưa chạy |
| REQ-ERR-002 | ingress, collect | TEST-CL4 | Mô phỏng | N1, N4 | Chưa chạy |
| REQ-PERF-001 | toàn IP | TEST-CL7 | Mô phỏng | N4 | Chưa chạy |
| REQ-PERF-002 | ingress, lane | TEST-CL5 | Mô phỏng | N1, N2, N4 | Chưa chạy |
| REQ-CFG-001 | top | TEST-CL6; kiểm tra elaboration | Mô phỏng | Mọi | Chưa chạy |
| REQ-RST-001 | mọi module | TEST-CL6 | Mô phỏng | N4 | Chưa chạy |
| REQ-PPA-001 | toàn IP | PPA-001, PPA-002 | Tổng hợp Quartus | N4 | Chưa chạy |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Nguồn AXIS tuân thủ quy ước `tkeep` và giữ `msg_tuser_i` ổn định trong message | Vi phạm → `ERR_FLAGS.proto` | Mở |
| ASM-002 | Giả định | Firmware đọc kết quả đủ nhanh (FIFO kết quả 16 phần tử) | Nếu chậm, lane chờ và nguồn bị chặn | Mở |
| ASM-003 | Giả định | Frame không quá 65 536 đoạn (256 MB) | `chunk_idx` 16 bit ở `RES_CHUNK` | Đã xác nhận (1080p ≈ 3 MB/frame) |
| DEP-001 | Phụ thuộc | IP `sha256` với chế độ RAW (BLK-SHA256-001 v1.1) | Tính ipad/opad | Đã có |
| DEP-002 | Phụ thuộc | `prim_fifo_sync` (BLK-FIFOSYNC-001) | FIFO vào, kết quả, CPU | Đã có |
| DEP-003 | Phụ thuộc | `apb_pkg`, `reggen` | Khối thanh ghi | Đã có |
| D27 | Quyết định | Băm theo đoạn 4 KB, `NumCores` 4/2, 50 MHz | Chia đoạn, số lane | Đã chốt |
| D32 | Quyết định | Header `SVPL ‖ chunk_idx`, `SVPN ‖ frame_id ‖ n ‖ leaf…` | Digest leaf | Đã chốt |
| D34 | Quyết định | Bước HMAC ngoài do phần cứng làm | Lane | Đã chốt |
| D35 | Quyết định | Cluster là IP riêng | Cấu trúc thư mục | Đã chốt |
| D37 | Quyết định | Hai đường vào (MAC/DMA qua AXIS, CPU) | Cổng AXIS + đường CPU | Đã chốt |
| D39 | Quyết định | FIFO vào 4 KB, chế độ RAW, kết quả đúng thứ tự | Kiến trúc | Đã chốt |
| D40 | Quyết định | Chi tiết hợp đồng (cờ lỗi dạng bit, header chèn ở đầu ra FIFO, pop bằng đọc `RES_META`) | Thanh ghi, lane | Đã chốt |
| TBD-001 | Chưa quyết | `InFifoDepth` và OpenRAM cho ASIC | PPA ASIC | Cần quyết khi làm ASIC (P2) |
| TBD-002 | Chưa quyết | FSM chi tiết của ingress, lane, collect | Tài liệu | P4 |
| TBD-003 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | P4 |
| TBD-004 | Chưa quyết | Kết thúc message rỗng ở đường CPU | Firmware | Quyết khi viết P4 |
| TBD-005 | Chưa quyết | SVA và coverage chức năng | Kiểm chứng | Trước khi tích hợp SoC |
| TBD-006 | Chưa quyết | Chiến lược scan | ASIC | P2 |
| TBD-007 | Chưa quyết | `syn/sha256_cluster.sdc` riêng của IP | Timing | Khi làm ASIC |
| TBD-008 | Chưa quyết | Xóa bí mật trong lane/engine sau HMAC | Bảo mật | Cùng TBD-002 của BLK-SHA256-001 |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| Lane | Một bộ gồm FIFO vào, engine SHA-256 và tuần tự HMAC |
| Đoạn (chunk) | 4096 byte dữ liệu của một frame; mỗi đoạn là một leaf |
| Leaf | `SHA256("SVPL" ‖ chunk_idx ‖ đoạn)` (D32) |
| Node / gốc | `SHA256("SVPN" ‖ frame_id ‖ n_chunks ‖ leaf…)`, do firmware tính (tầng 2) |
| ipad / opad | Trạng thái SHA-256 sau khi nén `K⊕0x36…` / `K⊕0x5C…` (một block) |
| Job | Một đơn vị công việc của lane: một message FILE, một đoạn VIDEO hoặc một job khóa |
| Job khóa | Message RAW 64 byte (`K⊕ipad` hoặc `K⊕opad`) để tính trạng thái keyring |
| FWFT | First-word-fall-through (FIFO trả phần tử đầu ngay ở đầu ra) |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide (`docs/references/style_guides/lowrisc/`, commit `854db0b`).
3. Quyết định về manifest IP (D24) và mô tả thanh ghi (D25) trong `notes/decisions.md`.
