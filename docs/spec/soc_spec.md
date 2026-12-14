# Đặc tả kỹ thuật SoC — Secure Video Provenance SoC

| Mục | Giá trị |
|---|---|
| Phiên bản | **v0.4 (draft)**, 2026-12-14 |
| Trạng thái | Bản nháp. Các mục đánh dấu **[TBD]** sẽ chốt trong lúc thiết kế; cụm SHA-256 đã có RTL (P4) và bộ kiểm chứng (P5), xem `hw/ip/sha256_cluster/doc/SPEC.md` |
| Căn cứ | Quyết định D1–D55 trong `notes/decisions.md`, đề xuất v3 |
| Thay đổi so với v0.3 | Thêm khối SYSDBG (debug qua JTAG, D47, D53, D54): vùng debug `0x1A11_0000`, master SBA, tín hiệu `debug_req`/`ndmreset`; SYSCTRL kèm bộ điều khiển reset và `RESET_CAUSE` (D52); watchdog bark/bite qua SYSCTRL (D51); UART kiểu OpenTitan rút gọn (D49); mục 8.1–8.3 tín hiệu liên khối và hợp đồng ngoại vi APB; cấu trúc thư mục theo từng IP (D55) |
| Thay đổi so với v0.2 | Cụm SHA-256 theo thiết kế đã cài: băm theo đoạn 4 KB, hai đường vào (AXIS, CPU), keyring tự tính ipad/opad, kết quả đúng thứ tự (D27, D32, D34–D42); thanh ghi cluster chuyển sang APB (D33, D43); `tuser` mới (D39); chốt các TBD của §13 theo D26–D28 (mục 13) |
| Thay đổi so với v0.1 | Chỉ SHA-256 (D15); phân loại ngoại vi A/B/C/D, VGA và SD xuống mức B (D14); giao diện lõi `sha256_core` chi tiết (mục 5.2); menu CLI + nguồn webcam (D16, D17, mục 9.4); phương pháp đánh giá hiệu năng (mục 11.2) |
| Quy ước | Thanh ghi 32-bit, little-endian (theo RISC-V). Dữ liệu mạng big-endian. `RW` đọc/ghi, `RO` chỉ đọc, `WO` chỉ ghi, `W1C` ghi 1 để xóa, `W1S` ghi 1 để kích hoạt (tự xóa) |

---

## 1. Tổng quan

### 1.1 Mục tiêu
1. Băm SHA-256 / HMAC-SHA256 dữ liệu video và file với thông lượng vượt băng thông Gigabit Ethernet (≥ 125 MB/s).
2. Xác thực tính toàn vẹn của luồng video theo từng frame bằng hash chain + HMAC. Phát hiện frame bị sửa, chèn, xóa hoặc đảo thứ tự.
3. Chạy được trên FPGA DE2-115 và đi đến GDSII trên SKY130 (cấu hình ASIC).
4. Định lượng lợi ích của bộ tăng tốc so với SHA-256 phần mềm trên chính Ibex, và so với các nền tảng khác bằng chỉ số đã chuẩn hóa (cycle/byte, nJ/byte, MB/s/kLE). Xem mục 11.2.
5. Xử lý real-time nguồn video sống (webcam 720p30 của PC), không chỉ file có sẵn.

### 1.2 Hai cấu hình (tham số `SOC_TARGET`)

| Khối | `FPGA` (DE2-115) | `ASIC` (SKY130) | Mức (D14) |
|---|---|---|---|
| Ibex RV32IMC | ✅ | ✅ | A |
| AXI4 crossbar + APB | ✅ | ✅ | A |
| BootROM | 16 KB (M9K) | 2 KB (ROM tổng hợp từ logic) | A |
| SRAM on-chip | 64 KB (M9K) | 8 KB (macro OpenRAM/DFFRAM) [TBD] | A |
| SHA cluster | `NumCores` = 4 | `NumCores` = 2 (FIFO vào nhỏ hơn, TBD-001) | A |
| DMA | 4 kênh | 2 kênh | A |
| UART, GPIO, Timer, SPI, CLINT, PLIC | ✅ | ✅ | A (SPI: B) |
| SDRAM controller (128 MB) | ✅ | ❌ | A |
| GbE MAC + UDP offload (RGMII) | ✅ | ❌ | A |
| SD host | B | ✅ | ❌ | **B** |
| VGA controller | ✅ | ❌ | **B** |

**Mức (D14):** **A** = bắt buộc cho luồng chính SIGN/VERIFY/FILE. **B** = làm sau khi luồng chính chạy trên board. Ngoại vi board **mức C** (để dành nâng cấp: ENET1, camera D5M, TV decoder, Flash, EEPROM, LCD, SRAM 2 MB, audio) và **mức D** (không dùng: USB OTG, PS/2, IrDA, HSMC, SMA) không có trong RTL v1; chân của chúng vẫn có trong `fpga/de2-115/DE2_115_pins.qsf`.

### 1.3 Sơ đồ khối

```
        Ibex RV32IMC
        instr OBI   data OBI
            │           │
      OBI→AXI      OBI→AXI                  GbE MAC + UDP offload ◄══ RGMII ══ 88E1111 PHY
            │           │                       │ AXI4-Stream (payload + tuser)
            M0          M1         M2 (DMA)     ▼
  ┌─────────┴───────────┴───────────┴───── AXI4 Crossbar (32-bit) ─────────────────────┐
  S0          S1          S2          S3            S4            S5
 BootROM    SRAM        SDRAM      AXI→APB      DMA regs      MAC regs
                        ctrl        bridge      (AXI4-Lite)   (AXI4-Lite)
                         │            │
                         │            ├─ UART ├─ GPIO ├─ TIMER ├─ SPI ├─ SD host ├─ VGA regs
                         │            ├─ SYSCTRL ├─ SHA cluster (thanh ghi, D43) ├─ CLINT ├─ PLIC
                         └──► VGA scan-out (đọc trực tiếp qua cổng riêng của SDRAM ctrl)
```

Cổng dữ liệu AXI4-Stream của SHA cluster **không** nằm trên crossbar: bộ chọn nguồn đặt trước cổng nối trực tiếp MAC/UDP (đường A) hoặc DMA `MEM2STREAM` (đường B) vào `msg_*` của cluster (D37); đường C là CPU ghi `CPU_DATA` qua APB.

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
- Nguồn reset trên FPGA: `KEY[0]` và cờ PLL locked, đưa vào `rst_por_ni` của SYSCTRL. SYSCTRL gộp `rst_por_ni`, `wdt_rst` (watchdog bite, TIMER), `ndmreset` (SYSDBG) và reset mềm (`SOFT_RESET` với khóa 0xA5), chốt nguyên nhân vào `RESET_CAUSE`, kéo dài xung rồi nhả đồng bộ thành `rst_sys_no` cho toàn SoC (mục 8.1). `RESET_CAUSE` và `SCRATCH` thuộc miền `rst_por_ni` nên sống qua reset hệ thống.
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
| M3 | SYSDBG — System Bus Access của Debug Module | Cả FPGA và ASIC, đọc/ghi từng word (mục 8.2) |

- **Slave:** S0–S7 theo memory map (mục 4). Địa chỉ không thuộc slave nào → DECERR.
- Phân xử: round-robin trên mỗi slave. Không hỗ trợ truyền xen kẽ (interleave) giữa các ID khác nhau ở v1.
- Kiểm chứng: dùng SBY formal để chứng minh tuân thủ giao thức (VALID giữ ổn định cho đến READY, không mất beat, đếm burst đúng).

### 3.2 Bridge OBI → AXI
- Ibex phát ra yêu cầu `req/gnt/rvalid` cùng `be` và `we`. Bridge chuyển mỗi yêu cầu thành **một** giao dịch AXI single-beat.
- Hỗ trợ tối đa 2 yêu cầu đang chờ trả lời (outstanding) [TBD]. Lỗi `SLVERR/DECERR` từ AXI được trả về Ibex qua `err`.

### 3.3 APB
- APB4 (IHI0024 Issue E), hỗ trợ `PSTRB` và `PSLVERR`. Mỗi ngoại vi chiếm 4 KB.

### 3.4 AXI4-Stream (đường dữ liệu chính)
- `tdata[31:0]` (byte đầu ở `[31:24]`), `tkeep[3:0]` (dồn trái, chỉ beat cuối được thiếu byte; message rỗng = một beat `tlast` với `tkeep = 0000`), `tlast` (kết thúc **message**, tức một frame hoặc một file), và `tuser` lấy ở **beat đầu** của message (D28, D39):

| Bit `tuser` | Tên | Ý nghĩa |
|---|---|---|
| [52:21] | `frame_id` | Số thứ tự frame (32 bit); cluster đưa nguyên vào kết quả |
| [20:5] | `stream_id` | ID của luồng |
| [4:3] | `mode` | 0 = FILE, 1 = VIDEO 720p (chia đoạn 4 KB), 2 = VIDEO 1080p (như 1), 3 = dự trữ (báo lỗi `mode`) |
| [2] | `hmac` | Message dùng HMAC (chỉ với `mode = FILE`) |
| [1:0] | `keyslot` | Chọn key HMAC (0..3) |

- Beat đầu của message là beat đứng sau beat `tlast` trước đó (không có tín hiệu `sof` riêng). `chunk_idx` do cluster tự sinh khi chia đoạn nên không nằm trong `tuser`. Vi phạm quy ước `tkeep` được báo bằng `ERR_FLAGS.proto`, message vẫn tạo một kết quả có cờ lỗi (không treo luồng).

---|---|---|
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
| `0x1A11_0000` | 4 KB | S7 | Debug ROM/RAM của SYSDBG (`DmBaseAddr` mặc định của Ibex; Ibex nhảy vào đây khi vào debug mode) | ✅ | ✅ |
| `0x4000_0000` | 1 MB | S3 | Vùng APB (mục 4.1) | ✅ | ✅ |
| `0x5001_0000` | 64 KB | S4 | Thanh ghi DMA | ✅ | ✅ |
| `0x5002_0000` | 64 KB | S5 | Thanh ghi GbE MAC/UDP | ✅ | ❌ |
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
| `0x0_7000` | SHA cluster `sha256_cluster` (cửa sổ 512 byte, thanh ghi sinh bởi reggen, D33, D43) | 6 |
| `0x1_0000` | CLINT (`msip`, `mtimecmp`, `mtime`; 64 KB) | `irq_timer`, `irq_software` |
| `0x2_0000` | PLIC (tối đa 31 nguồn, 1 target; vùng 64 KB rút gọn) | `irq_external` |

**Nguồn ngắt PLIC:** 1 UART · 2 GPIO · 3 TIMER · 4 SPI · 5 SD · 6 SHA · 7 DMA · 8 MAC RX · 9 VGA vsync · 10 MAC error.

---

## 5. SHA-256 cluster

### 5.1 Kiến trúc

Chi tiết quy phạm: `hw/ip/sha256_cluster/doc/SPEC.md` (BLK-SHA256CL-001, yêu cầu `REQ-*` và ma trận truy vết). Mục này tóm tắt ở mức SoC.

```
 AXIS msg (MAC/DMA) ─┐                       ┌─► lane 0: FIFO vào 4 KB ─► sha256_engine ─┐
                     ├─► ingress ─ vòng tròn ┼─► lane 1 ...                              ├─► collect ─► FIFO kết quả ─► APB
 CPU_DATA (APB) ─────┘  (chia đoạn 4 KB,     └─► lane N-1                                │   (đúng thứ tự)   (RES_META pop)
                          kiểm lỗi)                  ▲  ipad/opad                      │
                                                     └───────── keyring (4 slot) ◄─────┘ job khóa
```

- **Engine:** `sha256_engine` = `sha256_padder` (AXIS byte stream → block 512 bit có padding) + `sha256_core` (1 round/cycle, 65 cycle/block khi dữ liệu liên tục, mục 5.2–5.3). Có chế độ RAW (D39) nén đúng một block không padding để keyring tự tính ipad/opad.
- **Phân đoạn (D27, D32):** frame VIDEO được chia thành đoạn 4096 byte; mỗi đoạn là một job `leaf_i = SHA256("SVPL" ‖ i ‖ đoạn_i)` (i là số 32 bit big-endian; header 8 byte do lane chèn). Message FILE là một job, SHA-256 chuẩn. Root tầng 2 `SHA256("SVPN" ‖ frame_id ‖ n ‖ leaves)` do firmware băm qua đường CPU trên chính cluster.
- **Phân lane và thứ tự (D39):** ingress giao job cho các lane theo vòng tròn `0..NumCores-1`; collect thu kết quả theo cùng vòng tròn nên FIFO kết quả luôn đúng thứ tự chấp nhận, dù lane nào xong trước. Mỗi lane có FIFO vào 4 KB (1024 word) nên 4 engine chạy song song thật dù nguồn chỉ 1 word/cycle (D41: job đẩy ở đầu đoạn, độ dài đi cùng dữ liệu, message FILE lớn không treo).
- **HMAC (D34, D41):** `HMAC(K, m) = H((K⊕opad) ‖ H((K⊕ipad) ‖ m))`. Keyring giữ 4 slot trạng thái ipad/opad do chính engine tính (chế độ RAW) nên key không đi qua phần mềm sau khi nạp và không đọc ngược được. Bước ngoài do lane tự thực hiện trên cùng engine. Lệnh nạp/xóa key được hoãn tới khi không còn message HMAC đang chạy.
- **Hai đường vào (D37):** AXIS (MAC thời gian thực, hoặc DMA từ SDRAM) và CPU (`CPU_DATA`, dùng cho tầng 2 Merkle, hash chain, HMAC của tag); đổi nguồn chỉ có hiệu lực ở ranh giới message.
- **Hash chain** (v1 làm bằng firmware, v2 [TBD] làm bằng phần cứng): `C_0 = 0^256`, `C_i = SHA256(C_{i-1} ‖ frame_id_i ‖ D_i)` với `D_i` là digest của frame `i`; `tag = HMAC(K, C_n ‖ n)` dùng làm chữ ký cho toàn bộ luồng.

### 5.2 Lõi `sha256_core` (đã hiện thực: `hw/ip/sha256/rtl/sha256_core.sv`)

Theo FIPS 180-4 §6.2.2. Hằng số và hàm logic ở `hw/ip/sha256/rtl/sha256_pkg.sv` (§4.1.2, §4.2.2, §5.3.3).

```
              in_init (CONT/IV/LOAD)   in_state[255:0]
                        │                    │
   in_block[511:0] ─┐   ▼                    ▼
   in_valid ───────►│ ┌──────────────── mux trạng thái đầu ───────────────┐
   in_ready ◄───────│ │  IV (H(0))  │  in_state  │  chain_q / h_sum (CONT)  │
                    │ └───────────────────────┬────────────────────────────┘
                    ▼                         ▼
        ┌────────────────────┐      ┌──────────────────────────┐   K[t] (ROM 64×32)
        │ Cửa sổ W 16×32b    │ W[t] │ a b c d e f g h (8×32b)  │◄──────────┐
        │ w[0]=W[t]          ├─────►│ T1 = h+Σ1(e)+Ch(e,f,g)   │           │
        │ W[t+16] = σ1(w14)+ │      │      +K[t]+W[t]          │      bộ đếm t (6 bit)
        │   w9+σ0(w1)+w0     │      │ T2 = Σ0(a)+Maj(a,b,c)    │      FSM IDLE/ROUND/FINAL
        └────────────────────┘      └────────────┬─────────────┘
                                                 │ sau round 63
                                  h_sum = chain_q + {a..h}  (8 bộ cộng 32 bit)
                                                 │
                              ┌──────────────────┴──────────────┐
                              ▼                                 ▼
                     chain_q (chaining value)          dig_q → digest[255:0], out_valid
```

| Port | Hướng | Mô tả |
|---|---|---|
| `clk`, `rst_n` | in | Reset bất đồng bộ, tích cực mức thấp |
| `in_valid` / `in_ready` | in / out | Handshake kiểu AXIS. `in_ready` = 0 trong 64 cycle round |
| `in_block[511:0]` | in | W0 ở bit [511:480], đúng thứ tự byte của message |
| `in_init[1:0]` | in | `0 CONT`: tiếp tục message · `1 IV`: message mới · `2 LOAD`: bắt đầu từ `in_state` (HMAC, trạng thái ipad/opad tính sẵn) |
| `in_state[255:0]` | in | Trạng thái nạp ngoài khi `LOAD` |
| `out_valid` | out | Xung 1 cycle khi xong một block |
| `digest[255:0]` | out | H0 ở bit [255:224]. Giữ nguyên đến block kế tiếp xong, kể cả khi message mới đã bắt đầu |
| `busy` | out | Lõi đang xử lý |

**Thời gian:** nhận block ở cycle 0, 64 round ở cycle 1..64, cycle 65 (`S_FINAL`) cộng H và **đồng thời nhận block kế tiếp** → 65 cycle/block khi liên tục.

**Kết quả kiểm chứng (2026-12-11):** cocotb trên Icarus và Verilator.
- PASS: NIST CAVP ShortMsg 65/65, LongMsg 64/64, Monte Carlo 100 checkpoint.
- PASS: HMAC CAVP [L=32] (30 vector) và RFC 4231, theo luồng keyring (`LOAD`).
- PASS: 310 message ngẫu nhiên so với `hashlib`, khoảng cách giữa 2 block đúng 65 cycle.
- Mutation test: sửa 1 bit của K[37] thì test FAIL.

**Kết quả tổng hợp (Quartus Prime Lite 24.1, EP4CE115F29C7, Slow 1200 mV 85°C), so với secworks/sha256 tổng hợp cùng điều kiện:**

| Lõi | LE | Register | Fmax | Cycle/block | Thông lượng @Fmax | Mbit/s / kLE |
|---|---|---|---|---|---|---|
| **Đồ án `sha256_core`** | **2 254** | 1 290 | **86,6 MHz** | **65** | **682 Mbit/s (85 MB/s)** | **303** |
| secworks `sha256_core` (commit `ccb3c08`) | 2 356 | 1 034 | 67,8 MHz | 66 | 526 Mbit/s (66 MB/s) | 223 |

Register nhiều hơn vì có thêm `dig_q` (256 bit) để không mất digest khi nhận block kế tiếp ngay. Bảng trên là số khi Quartus đọc trực tiếp RTL (`fpga/de2-115/synth_sha256_core/`). Bảng so sánh chính thức, khi mọi thiết kế đi chung một quy trình, nằm ở mục 5.3.

### 5.3 `sha256_padder` + `sha256_engine` (đã hiện thực)

```
 AXIS 32 bit ─► sha256_padder ──────────────────────────────► sha256_core ──► res_* (valid/ready)
 tdata/tkeep/   ┌───────────────┐  move   ┌───────────────┐ blk_*   (65 cycle/   digest cuối
 tlast +        │ asm_q 16×32b  ├────────►│ blk 512b +    ├───────► block)       của message
 s_init/s_state │ (ghép word,   │         │ init/state/   │            │
 /s_len_off     │  0x80, 0…,    │         │ last          │      hàng đợi cờ last (2)
                │  độ dài 64b)  │         └───────────────┘      + chặn block cuối khi
                └───────────────┘   double buffer: ghép block k+1    còn kết quả chưa đọc
                                    trong lúc lõi nén block k
```

- **Quy ước AXIS:** byte đầu ở `tdata[31:24]`. Chỉ beat cuối được có `tkeep` thiếu, và phải dồn trái (`0000/1000/1100/1110/1111`). Message rỗng là 1 beat có `tlast` và `tkeep = 0000`. Vi phạm quy ước thì `proto_err` lên một xung.
- **Kênh phụ ở beat đầu:** `s_init` (IV hoặc LOAD), `s_state`, `s_len_off`. Với HMAC: LOAD + trạng thái ipad/opad + `s_len_off` = 64.
- **Thông lượng (đo):** **65 cycle/block** khi dữ liệu liên tục. Message ngắn 1 block chạy liên tiếp thì mất 68 cycle mỗi message.
- **Kiểm chứng (2026-12-11):** `hw/ip/sha256/dv/test_sha256_engine.py`, chạy trên Icarus, Verilator và cả file sau sv2v.
  - PASS: NIST ShortMsg 65/65 và LongMsg 64/64, padding hoàn toàn bằng phần cứng.
  - PASS: mọi độ dài 0..200 byte.
  - PASS: 400 message ngẫu nhiên, có nghỉ `tvalid` và backpressure `res_ready`.
  - PASS: HMAC RFC 4231 và toàn bộ CAVP [L=32] (225 vector).
  - PASS: kiểm tra `proto_err`.
  - Mutation test 5/5 mutant bị bắt (nay là `hw/ip/sha256/dv/mutants.yml`, chạy `make mutate`).

**So sánh tổng hợp, cùng một quy trình** (`fpga/de2-115/synth_compare/run.sh`: sv2v → Quartus Lite 24.1, EP4CE115F29C7, Slow 85°C). Số cycle/block đều đo bằng mô phỏng có kiểm digest:

| Thiết kế | Phạm vi | LE | Fmax | Cycle/block | Thông lượng | Mbit/s/kLE |
|---|---|---|---|---|---|---|
| **Đồ án `sha256_core`** | chỉ hàm nén | **2 257** | 87,0 MHz | **65** | 685 Mbit/s | **304** |
| secworks `sha256_core` | chỉ hàm nén | 2 357 | 66,5 MHz | 66 | 516 Mbit/s | 219 |
| **Đồ án `sha256_engine`** | nén + padding + AXIS | 4 065 | **87,6 MHz** | **65** | **690 Mbit/s** | **170** |
| OpenTitan `prim_sha2` (SHA-256) | nén + padding | 3 113 | 78,9 MHz | 81 | 499 Mbit/s | 160 |
| OpenTitan `prim_sha2` (multimode) | SHA-256/384/512 | 6 641 | 70,0 MHz | 81 | 443 Mbit/s | 67 |
| secworks có padding | nén + padding | 3 248 | 67,4 MHz | chưa đo được | — | — |

- Engine của đồ án đổi **+31% LE lấy +38% thông lượng** so với OpenTitan. Phần LE thêm chủ yếu nằm ở double buffer (512 bit) và thanh ghi trạng thái khởi tạo (2 × 256 bit). Đây là hướng tối ưu diện tích [TBD], xem mục 13.
- secworks có padding: driver của mình cho digest sai với message từ 1 block đầy đủ trở lên. Chưa xác định do wrapper upstream hay do cách điều khiển, nên không đưa vào so sánh thông lượng.

### 5.4 Thanh ghi (APB, base `0x4000_7000`)

Bảng thanh ghi đầy đủ (30 thanh ghi, trường, quyền, giá trị reset) **không lặp lại ở đây**: nguồn duy nhất là `hw/ip/sha256_cluster/data/sha256_cluster_regs.yml` (D25); bảng Markdown nằm trong `hw/ip/sha256_cluster/doc/SPEC.md` (sinh tự động), header C ở `hw/ip/sha256_cluster/sw/sha256_cluster_regs.h`. Nhóm thanh ghi:

| Nhóm | Offset | Nội dung |
|---|---|---|
| Nhận dạng, cấu hình | `0x000`–`0x004` | `ID` = `0x5348_4132` ("SHA2"), `CFG` (`NumCores`, log2 độ sâu FIFO, có HMAC, có chia đoạn) |
| Điều khiển, trạng thái | `0x008`–`0x024` | `CTRL` (`en`, `src_sel`, `soft_rst`), `STATUS`, `IRQ_EN`, `IRQ_STATUS` (w1c), `ERR_FLAGS` (cờ bit dính w1c: `proto`, `keyslot`, `cpu_full`, `mode`), `PERF_CYCLES`, `PERF_BLOCKS` |
| Đường CPU | `0x040`–`0x04C` | `CPU_MSG_CTRL`, `CPU_MSG_ID`, `CPU_DATA` (mỗi lần ghi chụp word cùng siêu dữ liệu vào FIFO, D41), `CPU_FIFO_LVL` |
| Keyring | `0x080`–`0x090` | `KEY_SEL`, `KEY_LEN` (≤ 64), `KEY_DATA` (ghi tuần tự, không đọc ngược), `KEY_CMD` (`load`, `clear`), `KEY_STATUS` |
| Kết quả | `0x100`–`0x13C` | `RES_META` (**đọc là pop**, D40), `RES_FRAME_ID`, `RES_LEN`, `RES_CHUNK`, `RES_DIGEST0..7` |

Khác v0.2: lỗi là cờ bit dính `ERR_FLAGS` (không phải mã số); message lỗi vẫn tạo một phần tử kết quả có `err = 1` đúng vị trí; `CTRL.soft_rst` xóa FIFO, cờ lỗi, trạng thái ngắt và bộ đếm nhưng giữ keyring.

---|---|---|---|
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

## 8. Các ngoại vi khác (tóm tắt, chi tiết thanh ghi ở spec v0.3)

| Khối | Mức | Chức năng chính |
|---|---|---|
| UART0 | A | 8N1, baud cấu hình được (mặc định 115200), FIFO TX/RX 16 byte, ngắt |
| GPIO | A | 32 output (LEDR/LEDG/HEX), 32 input (SW/KEY), ngắt theo sườn |
| TIMER | A | 2 timer 32-bit có prescaler, watchdog |
| SPI0 | B | SPI master mode 0/3, dùng cho flash (ASIC boot) |
| SD host | v1: SPI mode (CMD0/8/55/41/17/18). v2: SD 4-bit [TBD]. Firmware tự đọc FAT32 |
| VGA | B | 1280x720@60, đọc frame buffer RGB565 tại `FB_BASE` trong SDRAM. Overlay chữ dùng font ROM 8x16 (thanh trạng thái 80x2 ký tự). Chế độ 1080p hiển thị preview grayscale từ plane Y, thu nhỏ ×2 còn 960x540 |
| SYSCTRL | A | `SOC_ID`, `VERSION`, `TARGET` (FPGA/ASIC), `SCRATCH`, PLL locked |

---

### 8.1 Hợp đồng chung của ngoại vi APB và tín hiệu liên khối (D55)
- UART, GPIO, TIMER, SYSCTRL là APB slave (`apb_pkg`), thanh ghi sinh bằng reggen, một cửa sổ 4 KB, một clock `clk_sys`; cổng chuẩn `clk_i`, `rst_ni`, `apb_req_i`, `apb_rsp_o`, `irq_o` (mức, nếu có ngắt). Chi tiết thanh ghi nằm ở `hw/ip/<ip>/doc/SPEC.md` của từng khối, không lặp lại ở đây.

| Tín hiệu | Từ | Tới | Ý nghĩa |
|---|---|---|---|
| `uart_rx_i`, `uart_tx_o` | chân board | UART0 | UART 8N1, mặc định 115200 |
| `gpio_in_i[31:0]`, `gpio_out_o[31:0]` | chân board | GPIO | SW/KEY vào, LEDR/LEDG/HEX ra |
| `wdt_rst_o` → `wdt_rst_i` | TIMER | SYSCTRL | watchdog bite: yêu cầu reset toàn SoC |
| `wdt_pause_i` | debug mode của Ibex | TIMER | dừng watchdog khi CPU dừng ở debug |
| `ndmreset_o` → `ndmreset_i` | SYSDBG | SYSCTRL | debugger yêu cầu reset toàn SoC (trừ miền debug) |
| `debug_req_o` → `debug_req_i` | SYSDBG | Ibex | yêu cầu CPU vào debug mode |
| `rst_sys_no` | SYSCTRL | mọi khối | reset hệ thống, nhả đồng bộ |
| `rst_por_ni` | nút/PLL locked | SYSCTRL, SYSDBG | reset nguồn |
| `boot_sel_i` | chân `SW[17]` | SYSCTRL | chọn UART bootloader (mục 10) |
| `pll_locked_i` | PLL | SYSCTRL | trạng thái clock |
| `irq_o` | UART, GPIO, TIMER | PLIC nguồn 1, 2, 3 | ngắt mức |

### 8.2 SYSDBG — truy cập bus qua JTAG (D47, D53, D54, D79; **D80 thay Debug Module bằng cầu JTAG → AXI master**)
- **Cập nhật D80:** đọc kỹ D80 trong `notes/decisions.md` trước khi dùng mục này. SYSDBG là cầu JTAG → AXI master (DTM + khối `dmi → AXI`, master M3), không còn Debug Module/gdb; vùng `0x1A11_0000`, `debug_req` và `DbgTriggerEn` dưới đây không dùng trong cấu hình mặc định. Mục này sẽ được viết lại khi chuyển spec sang template.
- Thành phần: Debug Module (`pulp-platform/riscv-dbg`, vendor), DTM của đồ án (`sysdbg_dtm`, theo RISC-V Debug Specification 0.13.2 mục 6) và bộ bọc FPGA `sld_virtual_jtag` của Quartus (đi qua cáp USB-Blaster, không tốn chân GPIO).
- Hai cổng bus của Debug Module: **slave** (debug ROM/RAM) tại `0x1A11_0000`, 4 KB, trùng `DmBaseAddr` mặc định của Ibex (`DmHaltAddr = 0x1A11_0800`, `DmExceptionAddr = 0x1A11_0808`); **master SBA** (M3) để debugger đọc/ghi bộ nhớ khi CPU chạy. Cả hai ở giao diện req/gnt/rvalid, nối vào crossbar bằng adapter của pulp axi khi ghép SoC.
- Ibex: nối `debug_req_i`; bật `DbgTriggerEn` để có breakpoint phần cứng (quyết định khi ghép SoC).
- Chưa kiểm bằng OpenOCD/gdb trên board; phương án dự phòng nếu `sld_virtual_jtag` không chạy với OpenOCD: đưa TCK/TMS/TDI/TDO ra header GPIO. **Cấu hình ASIC giữ khối này (D79):** vào bằng 5 chân JTAG của chip (`TCK`, `TMS`, `TDI`, `TDO`, `TRSTn`) qua TAP thật (`dmi_jtag_tap`), DTM, Debug Module; cho phép đọc/ghi bus qua SBA và dừng/chạy từng lệnh CPU. Khác FPGA chỉ ở lớp TAP: FPGA đi qua `sld_virtual_jtag` (USB-Blaster) hoặc chân header GPIO.

### 8.3 Ngoại vi chưa nằm trong đợt đầu
CLINT, PLIC, SPI0, SD host và VGA giữ nguyên mô tả ở mục 4.1 và 8; làm ở bước ghép SoC hoặc sau.

---

## 9. Giao thức UDP giữa PC và board (cổng 5000)

### 9.1 Header (24 byte, big-endian)

| Byte | Trường | Mô tả |
|---|---|---|
| 0–1 | `magic` | `0x5356` ("SV") |
| 2 | `version` | `1` |
| 3 | `type` | 0 = DATA, 1 = CMD, 0x80 = RESULT, 0x81 = ACK/NACK |
| 4 | `mode` | 0 = FILE (gồm cả text), 1 = 720P_RGB565 (gồm cả webcam), 2 = 1080P_YUV420 |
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

### 9.4 Giao diện người dùng: menu CLI `sw/pc_app/sha_soc.py` (D16, D17)

Script Python chạy trong terminal, không có GUI. OpenCV dùng để đọc video/webcam và mở cửa sổ xem trước. Menu chọn theo 2 bước:

```
Chọn dữ liệu:   1. Video 720p RGB565 (file)   2. Video 1080p YUV420 (file)
                3. Webcam 720p (real-time)     4. File bất kỳ     5. Text (nhập trực tiếp)
Chọn kịch bản:  1. Hash thuần   2. SIGN (HMAC + hash chain → manifest JSON)   3. VERIFY (so manifest)
```

- **Webcam:** `/dev/video0` (Integrated_Webcam_HD) cho 1280×720 MJPEG ở 30 fps (đã đo). PC giải nén rồi chuyển sang RGB565 và gửi với `mode` = 1 (~55 MB/s). Webcam không có 1080p, chế độ 1080p chỉ dùng file.
- Mỗi kết quả được đối chiếu với `hashlib`/`hmac` ngay trên PC. Script in thông lượng (MB/s, fps) và trạng thái OK / TAMPERED / LOST.
- **UART:** board in log. Ngoài ra có chế độ text: gõ chuỗi trên terminal UART (115200 8N1), board trả về SHA-256, dùng để demo khi không cắm mạng.
- **Rủi ro:** Python gửi khoảng 40 000 gói UDP mỗi giây. Nếu nghẽn thì gửi theo lô (`sendmmsg`) hoặc viết helper gửi bằng C. Cần đo sớm.

---

## 10. Boot và phần mềm

- **FPGA:** BootROM (M9K) được khởi tạo bằng file `.hex` lúc tổng hợp, chứa firmware chính.
  - Có chế độ **UART bootloader**: giữ `SW[17]` khi reset → nạp ELF/bin qua UART vào SRAM hoặc SDRAM rồi nhảy tới đó.
- **ASIC:** BootROM 2 KB chứa bootloader. Bootloader chép firmware từ SPI flash (hoặc UART) vào SRAM.
- **Toolchain:** `riscv-none-elf-gcc` 15.2, `-march=rv32imc -mabi=ilp32`, bare-metal (crt0 + linker script + HAL).
- **Firmware chính:** khởi tạo MAC/SHA/DMA/VGA → vòng lặp xử lý ngắt kết quả SHA → cập nhật hash chain → gửi gói RESULT → cập nhật overlay.

---

## 11. Kiểm chứng

### 11.1 Kế hoạch kiểm chứng

| Mức | Công cụ | Nội dung |
|---|---|---|
| Unit | cocotb + Icarus/Verilator | `sha256_core`: toàn bộ test vector NIST CAVP (ShortMsg/LongMsg) và hàng nghìn message ngẫu nhiên so với `hashlib`. HMAC: so với RFC 4231 và `hmac` của Python |
| Unit | cocotb | MAC/parser: gói Ethernet tạo bằng `scapy`, chèn lỗi CRC/checksum |
| Formal | SBY | Giao thức AXI4/AXIS/APB, FIFO, arbiter |
| Hệ thống | Verilator + firmware C | Toàn SoC chạy firmware, so log UART |
| Ibex | Spike cosim (đã có trên máy) | So từng lệnh nếu cần debug CPU |
| FPGA | SignalTap, UART, bộ đếm hiệu năng | Bring-up từng khối |
| ASIC | OpenLane2 | STA (nhiều corner), DRC/LVS sạch, kiểm tra antenna |

Test vector lấy từ NIST CAVP và RFC 4231, lưu ở `docs/references/test_vectors/` và `docs/references/standards/`. Quy trình kiểm theo SHAVS.

### 11.2 Đánh giá hiệu năng (D15)

So sánh trên 3 trục. Không so thông lượng tuyệt đối giữa các nền tảng khác xung nhịp và công suất.

1. **Cùng hệ thống:** SHA-256 phần mềm (C, `-O2`) chạy trên Ibex so với bộ tăng tốc. Đo bằng `mcycle` và `PERF_CYCLES`. Tùy chọn thêm mức thứ 3 là Ibex có Zbb (lệnh rotate).
2. **Đã chuẩn hóa:** cycle/byte, MB/s trên mỗi MHz, nJ/byte (công suất lấy từ Quartus PowerPlay và OpenLane). So với:
   - PC phát triển i5-6300HQ: ~340 MB/s (`openssl speed`, 1 luồng, không có SHA-NI).
   - STM32F439: SW 2,36 MB/s, HW 75,8 MB/s (Oryx Embedded).
3. **Với thiết kế đã công bố:** LE, Fmax, Mbit/s/kLE trên FPGA (secworks đã tổng hợp cùng điều kiện, xem mục 5.2), µm² và Mbit/s/mm² trên SKY130.

Kịch bản đo hệ thống: 720p30 RGB565 (55 MB/s), 1080p30 YUV420 (93 MB/s), webcam 720p30, file lớn. Chỉ số đo: fps duy trì được, tỉ lệ mất gói, tải CPU Ibex.

---

## 12. Cấu trúc thư mục

Theo D22–D25 (đã áp dụng cho các IP hiện có; IP chưa làm đặt theo cùng khuôn):

```
hw/ip/<ip>/       <ip>.yml (manifest), <ip>.f (sinh), rtl/, dv/ (tests.yml, mutants.yml), lint/, doc/SPEC.md + SPEC.pdf, data/<ip>_regs.yml, sw/
hw/prim/          apb_pkg, prim_fifo_sync (linh kiện dùng chung)
hw/vendor/        ibex, riscv_dbg (nguyên bản upstream; riscv_dbg thêm ở D53)
hw/dv/common/     mô hình SHA-256 Python, đọc vector NIST, bộ lái APB dùng chung (`apb_master.py`)
hw/ip đã có       sha256 (core, padder, engine), sha256_cluster
hw/ip sẽ có       uart, gpio, timer, sysctrl, sysdbg (đợt ngoại vi 1, D55), dma, mac/udp, spi, sd, vga, clint, plic, soc top
fw/               bootloader, HAL, firmware chính, linker script
sw/pc_app/        sha_soc.py: menu CLI Python + OpenCV
fpga/de2-115/     DE2_115_pins.qsf/.csv, synth_compare, synth_prim, synth_cluster, project SoC
asic/openlane/    config, macro, constraint
util/             ipgen (manifest), reggen (thanh ghi), flow (lint, simflow), vauto.sh
results/          số liệu đo (sim, syn_fpga) kèm commit và lệnh
docs/             spec, proposal, references (standards, test_vectors, opensource), templates, báo cáo
```

---

## 13. Các mục [TBD]

Đã chốt (theo `notes/decisions.md`):
1. `frame_id` truyền bằng kênh phụ `msg_tuser` ở beat đầu (D28, D39; mục 3.4).
2. SRAM ASIC: 4 × macro OpenRAM `sky130_sram_2kbyte_1rw1r_32x512_8` = 8 KB (D28). Còn phải thử chèn macro trong OpenLane2.
3. Cổng lệnh Ibex nối thẳng ROM/SRAM; cổng dữ liệu qua bridge OBI→AXI với 1 yêu cầu chờ (D28).
4. Không kiểm UDP checksum, PC gửi checksum = 0 (D28).
5. Merkle tầng 1 bằng phần cứng ngay ở v1 (D28, D32, D39); tầng 2 và hash chain bằng firmware; hash chain bằng phần cứng là v2 [TBD].
6. SD chỉ SPI mode; SD 4-bit là hướng phát triển (D28).
7. Biến thể lõi tối ưu (tính trước W+K, CSA, unroll ×2): làm sau khi demo chạy (D28).
8. Ibex cấu hình `small`, không Zbb (D26).
9. Thanh ghi cluster ở APB `0x4000_7000` (D33, D43).

Còn mở:
- SYSDBG: nối Ibex và crossbar (adapter AXI↔mem, phụ thuộc vendor `pulp-platform/axi`); OpenOCD/gdb qua `sld_virtual_jtag` chưa thử trên board.
- Tốc độ gửi UDP thực tế của Python trên PC (phải đo trước khi chốt kiến trúc gửi).
- `InFifoDepth` và việc dùng OpenRAM cho FIFO vào trên ASIC (TBD-001 của BLK-SHA256CL-001).
- Xóa bí mật trong lane/engine sau HMAC (TBD-008 của BLK-SHA256CL-001).
- Tối ưu diện tích engine: tham số `DoubleBuf` đã có (D18); ablation diện tích ↔ thông lượng đã đo ở mục 5.3.
