# secworks/sha256: tóm tắt đặc tả (bản tham khảo)

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/secworks/sha256 |
| Commit đã kéo về | `ccb3c08a2e268dfffd14d0a9f3fc55bf36de2b48` (2026-12-09), clone ngày 2026-12-11 |
| Tác giả | Joachim Strömbergson (Assured Security Consultants) |
| License | BSD 2-Clause (`LICENSE`): được dùng và trích dẫn, phải giữ thông báo bản quyền |
| Ngôn ngữ | Verilog 2001 |
| Thuật toán | SHA-256 và SHA-224 (FIPS 180-4) |
| Vai trò trong đồ án | **Chỉ để đối chiếu** (baseline số liệu, related work). Không đưa vào RTL của đồ án |

Upstream không có tài liệu riêng (thư mục `doc` ghi "currently not done"). Mọi thông tin dưới đây lấy từ `README.md` và mã nguồn trong `src/rtl/`. Block diagram do mình vẽ lại từ mã nguồn.

## 1. Block diagram (vẽ lại từ `src/rtl/sha256_core.v`, `sha256_w_mem.v`, `sha256_k_constants.v`)

```
                 init / next / mode(224|256)
                          │
                  ┌───────▼────────┐  t_ctr (0..63)
                  │  FSM điều khiển ├───────────────┬──────────────┐
                  │ IDLE→ROUNDS→DONE│               │              │
                  └───────┬────────┘               ▼              ▼
                          │                 ┌─────────────┐ ┌──────────────┐
  block[511:0] ──────────────────────────► │ sha256_w_mem│ │ sha256_k_    │
                          │                 │ 16×32b +    │ │ constants    │
                          │                 │ mở rộng W[t]│ │ ROM K[t]     │
                          │                 └──────┬──────┘ └──────┬───────┘
                          │                        │ W[t]          │ K[t]
                          ▼                        ▼               ▼
        ┌──────────────────────┐ init  ┌───────────────────────────────────┐
        │ H0..H7 (8×32b)       ├──────►│ a..h (8×32b) + logic một round    │
        │ digest = H           │◄──────┤ T1 = h+Σ1(e)+Ch+K[t]+W[t]          │
        └──────────┬───────────┘ H+=a..h│ T2 = Σ0(a)+Maj                    │
                   │                    └───────────────────────────────────┘
                   ▼
           digest[255:0], digest_valid, ready
```

Các wrapper bọc quanh lõi:
- `sha256.v`: giao tiếp thanh ghi 32 bit, có tùy chọn tự động padding (`sha256_final_padding.v`).
- `src/interfaces/stream`: giao tiếp dạng stream (Olof Kindgren). **Không có padding.**
- `src/interfaces/axi4`: AXI4-Lite slave (Sanjay A Menon). Upstream ghi là đang phát triển.

## 2. Giao tiếp lõi `sha256_core`

| Port | Hướng | Mô tả |
|---|---|---|
| `clk`, `reset_n` | in | Clock, reset tích cực mức thấp |
| `init` | in | Bắt đầu message mới bằng block hiện tại (dùng IV) |
| `next` | in | Xử lý block tiếp theo của message |
| `mode` | in | 1 = SHA-256, 0 = SHA-224 |
| `block[511:0]` | in | Block 512 bit đã padding |
| `ready` | out | Lõi rảnh |
| `digest[255:0]`, `digest_valid` | out | Kết quả |

## 3. Số liệu upstream công bố (README)

| Nền tảng | Tài nguyên | Fmax | Độ trễ |
|---|---|---|---|
| **Cyclone IV E EP4CE6F17C6** (Quartus II 13.1) | **3882 LE**, 1813 register | **74 MHz** | 66 cycle |
| Cyclone IV GX EP4CGX22CF19C6 | 3773 LE | 76 MHz | 66 cycle |
| Cyclone V | 1469 ALM | 79 MHz | 66 cycle |
| Artix-7 xc7a200t-3 (ISE 14.7) | 2471 LUT | 108 MHz | 66 cycle |
| ASIC 40 nm low-power | 14 200 µm² | 250 MHz | — |
| SKY130 qua LibreLane (`data/sky130.yaml`) | `CLOCK_PERIOD` = 25,9 ns (~38,6 MHz) | — | — |

**Thông lượng suy ra:** 512 bit / 66 cycle × 74 MHz ≈ **574 Mbit/s ≈ 71,8 MB/s** trên Cyclone IV E.

## 4. Điểm khác với thiết kế của đồ án (`rtl/sha/sha256_core.sv`)

| | secworks | Đồ án |
|---|---|---|
| Số cycle/block | 66 | **65** (cycle cộng H gộp với cycle nạp block kế tiếp) |
| Nạp trạng thái ngoài (HMAC tính sẵn ipad/opad) | Không | Có (`INIT_LOAD`) |
| Giao tiếp | init/next dạng xung | valid/ready (kiểu AXIS) |
| Message schedule | `sha256_w_mem`: 16 thanh ghi + mạch mở rộng | Cửa sổ trượt 16 word (cùng ý tưởng) |
| SHA-224 | Có | Không (D15) |

## 5. File quan trọng
- `src/rtl/sha256_core.v`: lõi nén
- `src/rtl/sha256_w_mem.v`: message schedule
- `src/rtl/sha256_final_padding.v`: padding phần cứng, tham khảo khi viết `sha256_padder`
- `src/model/sha256.py`: mô hình Python
- `data/sky130.yaml`: cấu hình LibreLane cho SKY130, tham khảo khi chạy OpenLane
