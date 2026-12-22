# Phân tích để chốt Q15 (clock + chia việc cho cụm SHA) và Q16 (các mục [TBD] trong spec §13)

Ngày 2026-12-14. Mọi số liệu dưới đây là số đo thật trong repo hoặc tính trực tiếp từ đặc tả; mỗi số có ghi nguồn.

## Q15 — Cụm SHA chạy clock nào, chia việc ra sao, bao nhiêu engine

### Dữ kiện
| Dữ kiện | Giá trị | Nguồn |
|---|---|---|
| Một engine | 64 B / 65 cycle = 0,985 B/cycle | Đo bằng cocotb (DB=1) |
| → ở 50 MHz | **49,2 MB/s** | tính |
| Fmax của engine (đứng riêng) | 88,7 MHz (Slow 85C) → **không đạt 100 MHz** | `results.csv` |
| 720p30 RGB565 | 1280×720×2×30 = **55,3 MB/s** | D10 |
| 1080p30 YUV420 | 1920×1080×1,5×30 = **93,3 MB/s** | D10 |
| GbE, tốc độ tức thời trong một gói | 125 MB/s | IEEE 802.3 |
| SDRAM hiệu dụng | ~260 MB/s, đã dùng ~203 MB/s (ghi frame + VGA) | spec §2.1 |
| Python gửi UDP (loopback, i5-6300HQ) | 165 k gói/s (170 MB/s với gói 1024 B) | đo hôm nay |

### Ràng buộc gốc
**SHA-256 xử lý tuần tự trong một message:** block k+1 cần kết quả của block k. Nếu băm cả frame thành **một** message thì frame đó chỉ chạy được trên **một** engine, dù cluster có bao nhiêu lõi. Nhiều lõi chỉ giúp khi có nhiều message độc lập.

Ngoài ra, D8 chọn "hash-on-the-fly": dữ liệu từ MAC đi thẳng vào SHA, không lưu tạm. UDP không có cơ chế báo nghẽn ngược về PC, nên **SHA phải theo kịp tốc độ dữ liệu đến**.

### Các phương án

| | A. Mỗi frame một message, 50 MHz | B. Băm frame thành nhiều đoạn (Merkle 2 tầng), 50 MHz | C. Miền clock riêng cho SHA (~85 MHz), mỗi frame một message |
|---|---|---|---|
| Cách làm | Frame k giao cho engine (k mod N) | Chia frame thành đoạn 4 KB, mỗi đoạn là một message riêng, giao cho engine đang rảnh. Digest của frame = SHA-256(nối các digest của từng đoạn) | Cluster chạy ở clock riêng, qua CDC bằng async FIFO |
| 720p (55 MB/s) | ❌ Mỗi frame chỉ có 49 MB/s → tồn đọng khoảng 200 KB mỗi frame. Phải lưu frame vào SDRAM rồi mới băm, mất zero-copy, SDRAM gần quá tải (203 + 55 ≈ 258/260) | ✅ N engine × 49 MB/s chia nhau | ⚠️ 84 MB/s/engine: đủ cho 720p |
| 1080p (93 MB/s) | ❌ SDRAM quá tải (~300/260) | ✅ N ≥ 3 | ❌ Mỗi frame vẫn bị giới hạn ở 84 MB/s < 93 |
| Theo kịp GbE (125 MB/s) | ❌ | ✅ N = 3 → 147 MB/s; N = 4 → 197 MB/s | ❌ |
| Rủi ro timing | Thấp (một miền clock) | Thấp (một miền clock) | **Cao**: engine chỉ đạt 88,7 MHz khi đứng riêng, trong SoC còn thấp hơn; phải pipeline lại lõi |
| Thêm phần cứng | DMA đọc SDRAM | Bộ điều phối (dispatcher) theo đoạn + FIFO một gói cho mỗi engine | Async FIFO, hai bộ đồng bộ reset |
| Digest | SHA-256 chuẩn của frame | SHA-256 của danh sách digest các đoạn (PC tính lại dễ bằng Python) | SHA-256 chuẩn |
| Lợi ích thêm | – | **Chỉ ra được vùng bị sửa** (đoạn nào sai) → demo hiện "TAMPERED tại dòng y…y+1"; một gói UDP mất chỉ làm hỏng một đoạn | Ít engine hơn |

Chế độ FILE (phải khớp `sha256sum`) vẫn là SHA-256 chuẩn trên một engine. PC gửi giãn ra khoảng ≤ 45 MB/s (chỉ là test kiểm đúng, không cần nhanh).

### Gợi ý: **B, một miền clock 50 MHz, tham số `NumCores` = 4 trên FPGA**
- Là phương án duy nhất đáp ứng được cả 720p, 1080p, tốc độ GbE và vẫn giữ zero-copy, mà không mạo hiểm timing.
- Diện tích: 4 × 2987 ≈ 12 k LE (10,4% chip EP4CE115, số tính trước D107; trên EP4CE22 là ≈ 54%). Nếu cần tiết kiệm, dùng DB=0: 4 × 2462 ≈ 9,8 k LE (≈ 165 MB/s, vẫn > 125).
- ASIC: `NumCores` = 2 (không có MAC, chỉ để đo diện tích và tốc độ).
- Khả năng chỉ ra vùng bị sửa là điểm cộng lớn cho demo và phần "đóng góp" trong báo cáo.
- Phương án C để làm hướng nghiên cứu sau (gắn với biến thể lõi tối ưu, mục [TBD] 7).

**Quyết định con nếu chọn B: kích thước đoạn**
| Kích thước | Block padding thêm | Ưu | Nhược |
|---|---|---|---|
| 1 gói UDP (1024 B) | +1/16 = 6,3% | Mỗi gói độc lập, mất gói chỉ hỏng 1 đoạn, logic đơn giản nhất | Tốn 6% thông lượng; cần 450 digest/frame 720p × 4 = 1800 digest |
| **4 KB (4 gói × 1024 B)** | +1/64 = 1,6% | Tốn ít, 450 digest/frame 720p | Engine phải giữ trạng thái qua 4 gói liên tiếp |
| 1 dòng ảnh 720p (2560 B) | +1/40 = 2,5% | Chỉ đúng tới từng dòng ảnh | Không chia hết cho kích thước gói |

Gợi ý: **4 KB**.

## Q16 — Các mục [TBD] trong spec §13

| # | Mục | Phương án | Gợi ý và lý do |
|---|---|---|---|
| 1 | `frame_id` đi kèm luồng AXIS thế nào | (a) Kênh phụ `msg_tuser` lấy ở beat đầu; (b) chèn header nội bộ vào luồng dữ liệu | **(a) kênh phụ**: dữ liệu vào SHA chỉ là payload, không phải tách header ra trước khi băm; padder đã lấy kênh phụ `s_init/s_state` ở beat đầu theo đúng cách này. Kênh phụ mang `{frame_id, chunk_idx, last_chunk}` |
| 2 | SRAM của bản ASIC | (a) Macro OpenRAM dựng sẵn trong PDK: `sky130_sram_1kbyte_1rw1r_32x256_8`, `sky130_sram_2kbyte_1rw1r_32x512_8` (**đã có trong `~/.ciel`**); (b) DFFRAM (dựng từ cell chuẩn); (c) dùng flip-flop | **(a) 4 × macro 2 KB = 8 KB**: có sẵn, đã dùng trong các chip Caravel. DFFRAM/flip-flop tốn diện tích hơn nhiều (sẽ đo nếu cần so sánh). Rủi ro: chèn macro trong OpenLane2 cần cấu hình tay (vị trí, PDN) → thử sớm ở P2 |
| 3 | Bridge OBI→AXI: số yêu cầu chờ | Ibex: prefetch có `NUM_REQS = 2` (đã xem `ibex_prefetch_buffer.sv`); LSU xử lý từng yêu cầu một (FSM `IDLE/WAIT_GNT/WAIT_RVALID…`) | **Cổng lệnh không đi qua AXI:** nối thẳng ROM/SRAM bằng mux cục bộ, 1 cycle (firmware chạy từ SRAM on-chip). **Cổng dữ liệu → AXI, 1 yêu cầu chờ.** Bridge đơn giản nhất, CPU không bị chậm khi fetch lệnh. Spec §4 sửa theo |
| 4 | Kiểm UDP checksum | (a) Bỏ qua; (b) kiểm bằng phần cứng | **(a)**: RFC 768 (đã tải, `standards/rfc768.txt`): *"An all zero transmitted checksum value means that the transmitter generated no checksum"* → PC gửi checksum = 0. Mỗi frame Ethernet đã có CRC32 (FCS) do MAC kiểm. Kiểm checksum bằng phần cứng phải đợi hết gói mới biết đúng sai, tức phải lưu cả gói trước khi chuyển đi, mâu thuẫn với hash-on-the-fly. **An toàn không bị ảnh hưởng**: chống giả mạo là việc của HMAC, không phải của checksum |
| 5 | Hash chain, Merkle bằng phần cứng | | Nếu Q15 chọn B: tầng 1 của Merkle (băm từng đoạn) **là phần cứng ngay ở v1**. Tầng 2 (băm danh sách digest) và hash chain/HMAC của frame do firmware điều khiển, nhưng vẫn chạy trên engine (dữ liệu nhỏ: 14 KB/frame) |
| 6 | SD 4-bit | v1 SPI / v2 4-bit | **Chỉ làm SPI**; SD thuộc nhóm B (D14). 4-bit đưa vào mục "hướng phát triển" |
| 7 | Biến thể lõi tối ưu (tính trước W+K, CSA, unroll ×2) | | **Làm sau khi demo chạy**, như một thí nghiệm nghiên cứu (ablation thứ hai), và là điều kiện để làm phương án C của Q15 |
| 8 | Zbb | | **Đã chốt: không** (D26) → xóa khỏi danh sách |
| 9 | Python gửi UDP có kịp không | Đo trên loopback hôm nay: **165 k gói/s** (gói 1024 B = 170 MB/s). Cần: 720p ≈ 54 k gói/s, 1080p ≈ 91 k gói/s | **Phía CPU đủ** (dư 1,8 lần cho 1080p). Còn phải đo: (i) qua card mạng thật `enp0s31f6` khi cắm board; (ii) cộng thêm thời gian đọc webcam và chuyển sang RGB565. Nếu thiếu: gửi theo lô bằng `sendmmsg`, hoặc một helper nhỏ viết bằng C |
| 10 | Tối ưu diện tích engine | | **Đã xong** (D18) → xóa khỏi danh sách |
