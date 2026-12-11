# Đặc tả kỹ thuật SoC — Secure Video Provenance SoC

| Mục | Giá trị |
|---|---|
| Phiên bản | **v0.1 (draft)**, 2026-12-11 |
| Trạng thái | Bản nháp đầu tiên. Các mục đánh dấu **[TBD]** sẽ chốt trong lúc thiết kế |
| Căn cứ | Quyết định D1–D13 trong `notes/decisions.md`, đề xuất v3 |
| Quy ước | Thanh ghi 32-bit, little-endian (theo RISC-V). Dữ liệu mạng big-endian. `RW` đọc/ghi, `RO` chỉ đọc, `WO` chỉ ghi, `W1C` ghi 1 để xóa, `W1S` ghi 1 để kích hoạt (tự xóa) |

---

## 1. Tổng quan

### 1.1 Mục tiêu
1. Băm SHA-256 / HMAC-SHA256 dữ liệu video và file với thông lượng vượt băng thông Gigabit Ethernet (≥ 125 MB/s).
2. Xác thực tính toàn vẹn của luồng video theo từng frame bằng hash chain + HMAC. Phát hiện frame bị sửa, chèn, xóa hoặc đảo thứ tự.
3. Chạy được trên FPGA DE2-115 và đi đến GDSII trên SKY130 (cấu hình ASIC).

### 1.2 Hai cấu hình (tham số `SOC_TARGET`)

| Khối | `FPGA` (DE2-115) | `ASIC` (SKY130) |
|---|---|---|
| Ibex RV32IMC | ✅ | ✅ |
| AXI4 crossbar + APB | ✅ | ✅ |
| BootROM | 16 KB (M9K) | 2 KB (ROM tổng hợp từ logic) |
| SRAM on-chip | 64 KB (M9K) | 8 KB (macro OpenRAM/DFFRAM) [TBD] |
| SHA cluster | `N_CORES` = 4 | `N_CORES` = 2 |
| DMA | 4 kênh | 2 kênh |
| UART, GPIO, Timer, SPI, CLINT, PLIC | ✅ | ✅ |
| SDRAM controller (128 MB) | ✅ | ❌ |
| GbE MAC + UDP offload (RGMII) | ✅ | ❌ |
| SD host | ✅ | ❌ |
| VGA controller | ✅ | ❌ |

### 1.3 Sơ đồ khối

```
        Ibex RV32IMC
        instr OBI   data OBI
            │           │
      OBI→AXI      OBI→AXI                  GbE MAC + UDP offload ◄══ RGMII ══ 88E1111 PHY
            │           │                       │ AXI4-Stream (payload + tuser)
            M0          M1         M2 (DMA)     ▼
  ┌─────────┴───────────┴───────────┴───── AXI4 Crossbar (32-bit) ─────────────────────┐
  S0          S1          S2          S3            S4            S5          S6
 BootROM    SRAM        SDRAM      AXI→APB      SHA cluster     DMA regs    MAC regs
                        ctrl        bridge      (AXI4-Lite      (AXI4-Lite) (AXI4-Lite)
                         │            │          regs + AXIS in)
                         │            ├─ UART ├─ GPIO ├─ TIMER ├─ SPI ├─ SD host
                         │            ├─ VGA regs ├─ SYSCTRL ├─ CLINT ├─ PLIC
                         └──► VGA scan-out (đọc trực tiếp qua cổng riêng của SDRAM ctrl)
```

---

## 2. Clock và reset

### 2.1 Miền clock — FPGA

| Clock | Tần số | Nguồn | Dùng cho |
|---|---|---|---|
| `clk_sys` | 50 MHz | PLL0 từ `CLOCK_50` | Ibex, AXI, APB, SHA cluster, DMA, ngoại vi |
| `clk_sdram` | 100 MHz (+ bản dịch pha cho chân SDRAM_CLK) | PLL0 | SDRAM controller |
| `clk_vga` | 74,25 MHz | PLL1 | VGA 1280x720@60 |
| `enet_rx_clk` | 125 MHz (RGMII, lấy từ PHY) | PHY | MAC RX |
| `enet_gtx_clk` | 125 MHz (+ bản dịch 90°) | PLL2 | MAC TX |

- Mọi đường dữ liệu qua miền clock khác đều dùng **async FIFO** (gray-code pointer) hoặc **bộ đồng bộ 2-FF** cho tín hiệu 1 bit.
- Kiểm tra thông lượng tại `clk_sys` = 50 MHz:
  - AXIS 32-bit = 200 MB/s ≥ 125 MB/s của GbE. ✅
  - Mỗi lõi SHA đạt 64 B / 65 cycle × 50 MHz ≈ 49 MB/s → 4 lõi ≈ 197 MB/s ≥ 125 MB/s. ✅
- Ngân sách SDRAM ở 100 MHz × 32-bit (đỉnh 400 MB/s, hiệu dụng ~260 MB/s):
  - Ghi frame: tối đa ~93 MB/s.
  - Đọc VGA 720p60 RGB565: ~110 MB/s.
  - Tổng ~203 MB/s → đủ, nhưng arbiter phải ưu tiên VGA.

### 2.2 Miền clock — ASIC
- Chỉ một miền `clk_sys`, mục tiêu **50 MHz** trên `sky130_fd_sc_hd` (corner tt). Có thể nâng lên nếu timing cho phép.

### 2.3 Reset
- `rst_n` vào bất đồng bộ, nhả đồng bộ (bộ đồng bộ reset riêng cho từng miền clock).
- Nguồn reset trên FPGA: `KEY[0]` và cờ PLL locked.
- Ibex bắt đầu chạy tại `boot_addr_i + 0x80` với `boot_addr_i = 0x0000_0000`.

---

## 3. Bus

### 3.1 AXI4 crossbar
- Rộng 32 bit dữ liệu, 32 bit địa chỉ, ID 4 bit, có burst INCR (tối đa 16 beat). Theo AXI spec IHI0022 Issue L.
- **Master:**

| Master | Nguồn | Ghi chú |
|---|---|---|
| M0 | Ibex instruction (OBI→AXI) | Chỉ đọc |
| M1 | Ibex data (OBI→AXI) | Đọc và ghi |
| M2 | DMA | Burst |

- **Slave:** S0–S6 theo memory map (mục 4). Địa chỉ không thuộc slave nào → DECERR.
- Phân xử: round-robin trên mỗi slave. Không hỗ trợ truyền xen kẽ (interleave) giữa các ID khác nhau ở v1.
- Kiểm chứng: dùng SBY formal để chứng minh tuân thủ giao thức (VALID giữ ổn định cho đến READY, không mất beat, đếm burst đúng).

### 3.2 Bridge OBI → AXI
- Ibex phát ra yêu cầu `req/gnt/rvalid` cùng `be` và `we`. Bridge chuyển mỗi yêu cầu thành **một** giao dịch AXI single-beat.
- Hỗ trợ tối đa 2 yêu cầu đang chờ trả lời (outstanding) [TBD]. Lỗi `SLVERR/DECERR` từ AXI được trả về Ibex qua `err`.

### 3.3 APB
- APB4 (IHI0024 Issue E), hỗ trợ `PSTRB` và `PSLVERR`. Mỗi ngoại vi chiếm 4 KB.

### 3.4 AXI4-Stream (đường dữ liệu chính)
- `tdata[31:0]`, `tkeep[3:0]`, `tlast` (kết thúc **message**, tức một frame hoặc một file), `tuser` như sau:

| Bit `tuser` | Tên | Ý nghĩa |
|---|---|---|
| [15:0] | `stream_id` | ID của luồng |
| [17:16] | `mode` | 0 = FILE, 1 = VIDEO_720P_RGB565, 2 = VIDEO_1080P_YUV420 |
| [18] | `sof` | Beat đầu tiên của message |
| [19] | `hmac` | Message dùng HMAC (key trong keyslot) |
| [21:20] | `keyslot` | Chọn key HMAC (0..3) |
| [31:22] | — | Dự trữ |

- `frame_id` (32 bit) được truyền ở beat đầu tiên bằng kênh phụ `meta_*` song song với `sof` [TBD: hoặc gói vào header nội bộ].

---

## 4. Memory map

| Địa chỉ bắt đầu | Kích thước | Slave | Nội dung | FPGA | ASIC |
|---|---|---|---|---|---|
| `0x0000_0000` | 16 KB | S0 | BootROM | ✅ | 2 KB |
| `0x1000_0000` | 64 KB | S1 | SRAM on-chip | ✅ | 8 KB |
| `0x4000_0000` | 1 MB | S3 | Vùng APB (mục 4.1) | ✅ | ✅ |
| `0x5000_0000` | 64 KB | S4 | Thanh ghi SHA cluster | ✅ | ✅ |
| `0x5001_0000` | 64 KB | S5 | Thanh ghi DMA | ✅ | ✅ |
| `0x5002_0000` | 64 KB | S6 | Thanh ghi GbE MAC/UDP | ✅ | ❌ |
| `0x8000_0000` | 128 MB | S2 | SDRAM | ✅ | ❌ |

### 4.1 Vùng APB (`0x4000_0000`)

| Offset | Ngoại vi | IRQ (PLIC) |
|---|---|---|
| `0x0_0000` | UART0 (console, 115200 8N1) | 1 |
| `0x0_1000` | GPIO (LED, switch, nút bấm) | 2 |
| `0x0_2000` | TIMER (2 timer đa dụng + watchdog) | 3 |
| `0x0_3000` | SPI0 (flash / ASIC boot) | 4 |
| `0x0_4000` | SD host | 5 |
| `0x0_5000` | Thanh ghi VGA | 9 (vsync) |
| `0x0_6000` | SYSCTRL (ID, version, scratch, trạng thái clock) | — |
| `0x1_0000` | CLINT (`msip`, `mtimecmp`, `mtime`; 64 KB) | `irq_timer`, `irq_software` |
| `0x2_0000` | PLIC (tối đa 31 nguồn, 1 target; vùng 64 KB rút gọn) | `irq_external` |

**Nguồn ngắt PLIC:** 1 UART · 2 GPIO · 3 TIMER · 4 SPI · 5 SD · 6 SHA · 7 DMA · 8 MAC RX · 9 VGA vsync · 10 MAC error.

---

## 5. SHA-256 cluster

### 5.1 Kiến trúc
```
 AXIS in (từ MAC/DMA) ─► Dispatcher ─┬─► Core 0 ─┐
                                     ├─► Core 1 ─┤
 CPU (thanh ghi) ───────────────────►├─► ...    ─┼─► Result FIFO (frame_id, stream_id, digest, status) ─► CPU / DMA
                                     └─► Core N-1┘
                         Keyring HMAC (4 slot, lưu sẵn trạng thái ipad/opad)
```
- **Lõi (sha256_core):** 1 round/cycle, 64 round + 1 cycle cộng vào H → 65 cycle cho mỗi block 512 bit.
  - Tối ưu critical path: tính trước `W[t] + K[t]`, dùng CSA cho phép cộng nhiều toán hạng, biến thể unroll ×2 làm hướng nghiên cứu [TBD].
- **Padding bằng phần cứng:** lõi tự thêm bit `1`, các bit `0` và độ dài 64-bit khi gặp `tlast`. Hỗ trợ độ dài message bất kỳ tính theo byte.
- **Dispatcher:** một message (frame hoặc file) được gán trọn cho một lõi đang rảnh. Đây là song song hóa **theo frame**, vì SHA-256 không song song hóa được bên trong một message.
  - Với chế độ FILE chỉ có một message nên chỉ dùng một lõi. Chế độ `MERKLE` [TBD, v2] chia file thành các chunk 4 KB để chạy song song.
- **HMAC:** `HMAC(K, m) = H((K⊕opad) ‖ H((K⊕ipad) ‖ m))`.
  - Keyring tính sẵn và lưu trạng thái sau khi băm block `K⊕ipad` và `K⊕opad`. Nhờ vậy mỗi message tiết kiệm 2 lần nén.
  - Bước băm ngoài (outer) được tự động đưa lại vào chính lõi đó.
- **Hash chain** (v1 làm bằng firmware, v2 [TBD] làm bằng phần cứng):
  `C_0 = 0^256`, `C_i = SHA256(C_{i-1} ‖ frame_id_i ‖ D_i)` với `D_i` là digest của frame `i`.
  `tag = HMAC(K, C_n ‖ n)` dùng làm chữ ký cho toàn bộ luồng.

### 5.2 Thanh ghi (base `0x5000_0000`)

| Offset | Tên | Quyền | Mô tả |
|---|---|---|---|
| `0x000` | `ID` | RO | `0x5348_4132` ("SHA2") |
| `0x004` | `CFG` | RO | [7:0] `N_CORES`, [15:8] độ sâu FIFO kết quả, [16] có HMAC, [17] có Merkle |
| `0x008` | `CTRL` | RW | [0] `EN`, [1] `SRC_SEL` (0 = AXIS, 1 = CPU), [2] `SOFT_RST` (W1S) |
| `0x00C` | `STATUS` | RO | [N-1:0] lõi bận, [16] FIFO kết quả rỗng, [17] FIFO kết quả đầy |
| `0x010` | `IRQ_EN` | RW | [0] `RES_AVAIL`, [1] `ERR` |
| `0x014` | `IRQ_STATUS` | W1C | Như trên |
| `0x018` | `ERR_CODE` | RO | 1 = message bị cắt, 2 = sai keyslot, 3 = tràn FIFO |
| `0x020` | `PERF_CYCLES` | RO | Bộ đếm cycle khi có lõi bận (dùng để đo hiệu năng) |
| `0x024` | `PERF_BLOCKS` | RO | Tổng số block đã nén |
| **Đường CPU (`SRC_SEL` = 1)** ||||
| `0x040` | `CPU_MSG_CTRL` | RW | [0] `SOF`, [1] `LAST`, [2] `HMAC`, [5:4] `KEYSLOT`, [15:8] số byte hợp lệ của word cuối |
| `0x044` | `CPU_MSG_ID` | RW | `frame_id` |
| `0x048` | `CPU_DATA` | WO | Ghi word dữ liệu, ghi tuần tự |
| `0x04C` | `CPU_FIFO_LVL` | RO | Số chỗ trống trong FIFO vào |
| **Keyring** ||||
| `0x080` | `KEY_SEL` | RW | [1:0] slot |
| `0x084` | `KEY_LEN` | RW | Độ dài key tính theo byte (≤ 64; key dài hơn phải được firmware băm trước) |
| `0x088` | `KEY_DATA` | WO | Ghi key tuần tự 16 word. Key **không đọc ngược ra được** |
| `0x08C` | `KEY_CMD` | W1S | [0] `LOAD` (tính trước ipad/opad), [1] `CLEAR` |
| **FIFO kết quả** ||||
| `0x100` | `RES_META` | RO | [15:0] `stream_id`, [17:16] `mode`, [18] `hmac`, [19] lỗi. **Đọc thanh ghi này sẽ pop một phần tử khỏi FIFO** |
| `0x104` | `RES_FRAME_ID` | RO | Giá trị được chốt lúc pop |
| `0x108` | `RES_LEN` | RO | Độ dài message (byte) |
| `0x120`–`0x13C` | `RES_DIGEST[0..7]` | RO | Digest, word 0 = H0 |

---

## 6. DMA

- `N_CH` kênh (FPGA 4, ASIC 2), dùng descriptor nằm trong bộ nhớ, có thể nối thành chuỗi (scatter-gather).
- Kiểu chuyển: `MEM2MEM`, `MEM2STREAM` (đưa dữ liệu vào SHA cluster), `STREAM2MEM` (ghi payload từ MAC hoặc kết quả từ SHA).

**Descriptor (16 byte, căn 16 byte):**

| Word | Trường |
|---|---|
| 0 | `SRC_ADDR` |
| 1 | `DST_ADDR` |
| 2 | [23:0] `LEN` (byte), [24] `IRQ_ON_DONE`, [25] `LAST_DESC`, [26] `TLAST_AT_END`, [31:27] dự trữ |
| 3 | `NEXT_DESC` (0 = hết chuỗi) |

**Thanh ghi (base `0x5001_0000`, mỗi kênh cách nhau `0x40`):**

| Offset | Tên | Quyền | Mô tả |
|---|---|---|---|
| `0x00` | `CH_CTRL` | RW | [0] `START` (W1S), [1] `ABORT` (W1S), [3:2] kiểu chuyển, [7:4] độ dài burst |
| `0x04` | `CH_STATUS` | RO | [0] `BUSY`, [1] `DONE`, [2] `ERR` (lỗi AXI) |
| `0x08` | `CH_DESC_PTR` | RW | Địa chỉ descriptor đầu tiên |
| `0x0C` | `CH_BYTES_DONE` | RO | Số byte đã chuyển |
| `0x10` | `CH_IRQ` | W1C | [0] `DONE`, [1] `ERR` |

---

## 7. GbE MAC + UDP offload (chỉ FPGA)

### 7.1 Đường nhận (RX)
`RGMII (125 MHz DDR)` → `IDDR` → MAC RX (bỏ preamble/SFD, kiểm CRC32) → async FIFO sang `clk_sys` → **Parser**:
1. EtherType `0x0800` (IPv4) hoặc `0x0806` (ARP).
2. IPv4: chỉ nhận IHL = 5 (không có option), kiểm header checksum, không chấp nhận phân mảnh (cờ MF hoặc offset ≠ 0 → drop).
3. UDP: cổng đích = `UDP_PORT` (mặc định 5000). Bỏ qua UDP checksum ở v1 vì CRC32 của Ethernet đã bảo vệ dữ liệu [TBD].
4. Header ứng dụng (mục 9) → xuất AXIS payload + `tuser` → SHA dispatcher, đồng thời ghi vào SDRAM qua DMA (`STREAM2MEM`) nếu bật `FB_EN`.

- **ARP responder bằng phần cứng:** trả lời ARP request hỏi `IP_ADDR`.
- **Không hỗ trợ:** ICMP, TCP, IP option, phân mảnh.
- **Chế độ dự phòng:** MII 100 Mbps (đặt jumper JP1 ở chân 2-3 và `CTRL.SPEED` = 0).

### 7.2 Đường gửi (TX)
- CPU ghi gói kết quả (≤ 256 byte payload UDP) vào TX buffer. MAC tự thêm header Ethernet/IP/UDP, IP checksum, CRC32 rồi gửi qua RGMII TX (`GTX_CLK` dịch 90°).

### 7.3 Thanh ghi (base `0x5002_0000`)

| Offset | Tên | Quyền | Mô tả |
|---|---|---|---|
| `0x00` | `CTRL` | RW | [0] `RX_EN`, [1] `TX_EN`, [2] `SPEED` (1 = 1G RGMII, 0 = 100M MII), [3] `FB_EN`, [4] `ARP_EN`, [5] `PROMISC` |
| `0x04` | `STATUS` | RO | [0] link up, [2:1] tốc độ (đọc qua MDIO) |
| `0x08`/`0x0C` | `MAC_ADDR_LO/HI` | RW | Mặc định `02:00:5E:00:00:01` (địa chỉ quản lý cục bộ) |
| `0x10` | `IP_ADDR` | RW | Mặc định `192.168.10.2` |
| `0x14` | `UDP_PORT` | RW | Mặc định 5000 |
| `0x18` | `PEER_IP` | RW | IP của PC (mặc định `192.168.10.1`) |
| `0x1C` | `PEER_MAC_LO/HI` | RW | Học tự động từ gói đầu tiên hoặc đặt cố định |
| `0x30`–`0x4C` | Bộ đếm | RO | `RX_FRAMES`, `RX_BYTES`, `CRC_ERR`, `IP_ERR`, `DROP_PORT`, `DROP_OVF`, `SEQ_ERR`, `TX_FRAMES` |
| `0x80` | `TX_LEN` | RW | Độ dài payload |
| `0x84` | `TX_CMD` | W1S | [0] `SEND` |
| `0x88` | `TX_STATUS` | RO | [0] bận |
| `0x100`–`0x1FC` | `TX_BUF` | WO | Buffer payload 256 byte |
| `0x200` | `MDIO_CMD` | RW | Đọc/ghi thanh ghi PHY qua MDIO |

---

## 8. Các ngoại vi khác (tóm tắt, chi tiết thanh ghi ở spec v0.2)

| Khối | Chức năng chính |
|---|---|
| UART0 | 8N1, baud cấu hình được (mặc định 115200), FIFO TX/RX 16 byte, ngắt |
| GPIO | 32 output (LEDR/LEDG/HEX), 32 input (SW/KEY), ngắt theo sườn |
| TIMER | 2 timer 32-bit có prescaler, watchdog |
| SPI0 | SPI master mode 0/3, dùng cho flash (ASIC boot) |
| SD host | v1: SPI mode (CMD0/8/55/41/17/18). v2: SD 4-bit [TBD]. Firmware tự đọc FAT32 |
| VGA | 1280x720@60, đọc frame buffer RGB565 tại `FB_BASE` trong SDRAM. Overlay chữ dùng font ROM 8x16 (thanh trạng thái 80x2 ký tự). Chế độ 1080p hiển thị preview grayscale từ plane Y, thu nhỏ ×2 còn 960x540 |
| SYSCTRL | `SOC_ID`, `VERSION`, `TARGET` (FPGA/ASIC), `SCRATCH`, PLL locked |

---

## 9. Giao thức UDP giữa PC và board (cổng 5000)

### 9.1 Header (24 byte, big-endian)

| Byte | Trường | Mô tả |
|---|---|---|
| 0–1 | `magic` | `0x5356` ("SV") |
| 2 | `version` | `1` |
| 3 | `type` | 0 = DATA, 1 = CMD, 0x80 = RESULT, 0x81 = ACK/NACK |
| 4 | `mode` | 0 = FILE, 1 = 720P_RGB565, 2 = 1080P_YUV420 |
| 5 | `flags` | [0] SOF (gói đầu message), [1] EOF (gói cuối message), [2] HMAC, [3] END_STREAM, [5:4] keyslot |
| 6–7 | `stream_id` | ID luồng |
| 8–11 | `frame_id` | Số thứ tự frame (với FILE luôn là 0) |
| 12–15 | `offset` | Offset tính theo byte của payload trong message |
| 16–19 | `msg_len` | Tổng độ dài message (byte), có nghĩa khi SOF = 1 |
| 20–21 | `payload_len` | Độ dài payload của gói này |
| 22–23 | `seq` | Số thứ tự gói (modulo 65536) để phát hiện mất gói |

- Payload tối đa **1408 byte** (= 22 block 64 byte). Gói IP = 20 B IP + 8 B UDP + 24 B header + 1408 B payload = 1460 B ≤ MTU 1500, nên không bị phân mảnh.
- **Thứ tự:** băm on-the-fly đòi hỏi các gói đến đúng thứ tự. Nếu `offset` không liên tục hoặc `seq` bị nhảy, frame bị đánh dấu `LOST`, board gửi NACK và PC gửi lại cả frame.

### 9.2 Gói kết quả (board → PC, type = 0x80)
Gồm header, sau đó: `status` (1 B: 0 = OK, 1 = VERIFIED, 2 = TAMPERED, 3 = LOST, 4 = ERROR) · `digest` (32 B) · `chain` (32 B, giá trị `C_i`) · `tag` (32 B, chỉ có ở gói END_STREAM).

### 9.3 Kịch bản ứng dụng

1. **SIGN (đăng ký):** PC gửi video gốc. Board, đóng vai thiết bị tin cậy giữ khóa bí mật trong keyring, tính `D_i`, `C_i` và `tag`. PC lưu các giá trị này thành **manifest** (JSON).
2. **VERIFY (kiểm tra):** PC gửi video cần kiểm tra cùng manifest (gửi bằng gói `CMD`, hoặc board đọc từ SD).
   - Board tính lại `D_i` và so với manifest. Khớp thì báo VERIFIED, lệch thì báo TAMPERED.
   - Chèn hoặc xóa frame sẽ làm chuỗi `C_i` bị lệch từ frame đó trở đi. `tag` cuối cùng chứng minh toàn bộ luồng.
3. **FILE:** băm hoặc HMAC một file bất kỳ (text, ảnh...). Kết quả phải khớp `sha256sum` / `hashlib`.

---

## 10. Boot và phần mềm

- **FPGA:** BootROM (M9K) được khởi tạo bằng file `.hex` lúc tổng hợp, chứa firmware chính.
  - Có chế độ **UART bootloader**: giữ `SW[17]` khi reset → nạp ELF/bin qua UART vào SRAM hoặc SDRAM rồi nhảy tới đó.
- **ASIC:** BootROM 2 KB chứa bootloader. Bootloader chép firmware từ SPI flash (hoặc UART) vào SRAM.
- **Toolchain:** `riscv-none-elf-gcc` 15.2, `-march=rv32imc -mabi=ilp32`, bare-metal (crt0 + linker script + HAL).
- **Firmware chính:** khởi tạo MAC/SHA/DMA/VGA → vòng lặp xử lý ngắt kết quả SHA → cập nhật hash chain → gửi gói RESULT → cập nhật overlay.

---

## 11. Kiểm chứng

| Mức | Công cụ | Nội dung |
|---|---|---|
| Unit | cocotb + Icarus/Verilator | `sha256_core`: toàn bộ test vector NIST CAVP (ShortMsg/LongMsg) và hàng nghìn message ngẫu nhiên so với `hashlib`. HMAC: so với RFC 4231 và `hmac` của Python |
| Unit | cocotb | MAC/parser: gói Ethernet tạo bằng `scapy`, chèn lỗi CRC/checksum |
| Formal | SBY | Giao thức AXI4/AXIS/APB, FIFO, arbiter |
| Hệ thống | Verilator + firmware C | Toàn SoC chạy firmware, so log UART |
| Ibex | Spike cosim (đã có trên máy) | So từng lệnh nếu cần debug CPU |
| FPGA | SignalTap, UART, bộ đếm hiệu năng | Bring-up từng khối |
| ASIC | OpenLane2 | STA (nhiều corner), DRC/LVS sạch, kiểm tra antenna |

---

## 12. Cấu trúc thư mục (dự kiến)

```
rtl/
  core/        ibex (vendor), obi2axi
  bus/         axi_xbar, axi2apb, axis_fifo, cdc
  sha/         sha256_core, sha256_cluster, hmac_keyring, dispatcher
  dma/
  periph/      uart, gpio, timer, spi, sd, clint, plic, sysctrl, vga
  net/         rgmii_phy_if, eth_mac_rx/tx, udp_parser, arp
  mem/         bootrom, sram_wrap, sdram_ctrl
  top/         soc_top.sv, de2_115_top.sv, asic_top.sv
tb/            cocotb tests cho từng khối và toàn SoC
fw/            bootloader, HAL, firmware chính, linker script
sw/pc_app/     ứng dụng Python + OpenCV
fpga/de2_115/  project Quartus, .qsf, .sdc
asic/openlane/ config.json, macro, constraint
docs/          spec, proposal, references, báo cáo
```

---

## 13. Các mục [TBD] cần chốt ở v0.2
1. Truyền `frame_id` trong luồng AXIS bằng kênh phụ hay header nội bộ.
2. Kích thước SRAM của bản ASIC (macro OpenRAM hay DFFRAM).
3. Bridge OBI→AXI cho phép bao nhiêu yêu cầu outstanding.
4. Có kiểm UDP checksum hay không.
5. Đưa hash chain và chế độ Merkle vào phần cứng (v2).
6. SD 4-bit mode (v2).
