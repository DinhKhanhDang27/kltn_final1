---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "timer"
subtitle: "Hai timer 32 bit dùng chung bộ chia, watchdog bark/bite với pet magic, một ngắt gộp"
doc_id: "BLK-TIMER-001"
version: "0.3"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "timer (top; APB4 Completer, base 0x4000_2000)"
ip_version: "0.2.0"
ip_status: "verified"
manifest: "rtl/timer/timer.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo hợp đồng thiết kế theo template BLK, chốt hành vi watchdog (D66-D68), RTL và kiểm chứng TEST-TIMER1..8 đã chạy"
  - version: "0.2"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Vẽ lại sơ đồ khối bằng util/diagram (D82)"
  - version: "0.3"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Thêm chế độ 64 bit (D91): TIMER0_CTRL.mode64, timer_count64, cổng irq_timer_o; TEST-TIMER10, mutant M27–M33; đo Quartus; irq_o nối intmap (D86) thay PLIC"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `timer`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-TIMER*` nhóm test · `MUT` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

**Trạng thái tài liệu (v0.1):** RTL đã cài, kiểm chứng đã chạy (mục "Kết quả"); chưa có SVA/coverage chức năng, đã tổng hợp Quartus (mục Hiệu năng); v0.3 thêm chế độ 64 bit (D91), chưa có số ASIC (D44).

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`timer` là ngoại vi APB cho CPU Ibex: hai timer 32 bit dùng chung bộ chia tick `PRESCALE` 16 bit, và một watchdog hai ngưỡng (bark rồi bite) cứu được hệ thống treo bằng cách yêu cầu reset toàn SoC qua SYSCTRL (D51, D52). Một ngắt mức gộp `irq_o` nối PLIC nguồn 3.

Hành vi quan sát được:

- Mỗi timer đếm tick; chạm `CMP` thì đặt cờ ngắt; chế độ chu kỳ (COUNT về 0) hoặc một lần (dừng, `done` = 1).
- Watchdog đếm tick kể từ lúc bật hoặc lần pet cuối. Tới `BARK`: cờ ngắt `wdt_bark`. Tới `BITE`: `wdt_rst_o` lên 1 và giữ tới reset. Ghi đúng magic vào `WDT_PET` nạp lại bộ đếm; ghi sai magic chỉ tăng bộ đếm lỗi và đặt cờ ngắt.
- `lock` chốt trạng thái bật của watchdog tới reset. `wdt_pause_i` = 1 dừng bộ đếm watchdog.

**Bao gồm:** bộ chia, hai kênh timer, watchdog, khối thanh ghi APB, ngắt gộp. **Không bao gồm:** `mtime`/`mtimecmp` của CLINT (khối riêng, làm sau); chốt nguyên nhân reset và tạo xung reset hệ thống (SYSCTRL, D52); nối `wdt_pause_i` với debug mode của Ibex và nối PLIC (bước ghép SoC).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | Secure Video Provenance SoC, ngoại vi APB sau cầu AXI→APB, base `0x4000_2000`, cửa sổ 4 KB (dùng 128 byte) |
| Công nghệ / thư viện | FPGA: EP4CE22F17C6 (D7); ASIC: SKY130 sky130_fd_sc_hd (D13) |
| Chế độ hoạt động và tải | Một clock `clk_sys` 50 MHz (D27); tick tối đa mỗi clock |
| Bối cảnh bảo mật / đặc quyền | Không phân quyền ở mức IP; khóa watchdog (`lock`) chống firmware lỗi tắt watchdog |
| Phụ thuộc bên ngoài | SYSCTRL (nhận `wdt_rst_o`, reset lại timer bằng `rst_ni`), debug mode CPU (`wdt_pause_i`), PLIC (`irq_o`) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Bộ chia tick chung `PRESCALE` 16 bit | Bắt buộc | Luôn có | REQ-FUNC-001 |
| FEAT-002 | Hai timer 32 bit, one-shot và chu kỳ, `CMP`, `COUNT` | Bắt buộc | Luôn có | REQ-FUNC-002..004 |
| FEAT-003 | Ngắt gộp `irq_o` với `INTR_STATE` w1c / `INTR_ENABLE` | Bắt buộc | Luôn có | REQ-IRQ-001..003 |
| FEAT-004 | Watchdog bark rồi bite, `wdt_rst_o` mức | Bắt buộc | Luôn có | REQ-WDT-001..005 |
| FEAT-005 | Pet bằng magic, đếm và báo pet sai | Bắt buộc | Luôn có | REQ-WDT-006..008 |
| FEAT-006 | Khóa `lock` và dừng `wdt_pause_i` | Bắt buộc | Luôn có | REQ-WDT-009, REQ-WDT-010 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001, 002 | Tick hệ điều hành 1 kHz, đo thời gian xử lý frame | Tick chính xác, chu kỳ ổn định | `PRESCALE` = 49 999 (tick 1 kHz ở 50 MHz) | Lịch trình lệch, timeout sai | REQ-FUNC-001..004 | D51 |
| FEAT-004, 005 | Cứu CPU treo khi băm/xác thực video | Reset đúng hạn, không reset nhầm khi firmware còn khỏe | BARK 500 ms, BITE 1 s | Hệ thống treo vĩnh viễn hoặc reset nhầm | REQ-WDT-001..008 | D51 |
| FEAT-006 | Dừng ở breakpoint không bị reset; không cho firmware lỗi tắt watchdog | `pause` từ debug mode; khóa tới reset | – | Không gỡ lỗi được / watchdog bị vô hiệu | REQ-WDT-009, 010 | D47, D51 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | AMBA APB Protocol Specification, ARM IHI 0024E; `docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf` | Completer APB4 | Hành vi bus do `timer_reg_top` (reggen) hiện thực |
| REF-002 | OpenTitan `aon_timer` (REF-OTAON-001); `docs/references/opensource/opentitan_aon_timer/SPEC.md` | Watchdog bark/bite | Chỉ để tham khảo thiết kế, không phải chuẩn |

Không có chuẩn chính thức (ISO/IEEE/NIST) cho timer và watchdog. Hành vi của IP do chính tài liệu này quy định (kèm D51, D66-D68); kiểm chứng bằng mô hình Python độc lập, không bằng vector chính thức.

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (APB, IHI0024E) quy định hành vi bus.
2. Quyết định đã chốt (`notes/decisions.md`: D51, D66-D68) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/timer/timer.yml` (D24).
5. Thanh ghi: nguồn duy nhất là `rtl/timer/timer_regs.yml` (D25); bảng ở mục Thanh ghi do reggen sinh.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA APB | IHI0024E (APB4) | Completer, `PREADY` = 1 | `PSTRB`, `PSLVERR` | Ghi với `PSTRB` != 4'b1111 bị từ chối bằng `PSLVERR` (reggen) |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-IF-001 | IP PHẢI là APB4 Completer với cổng `clk_i`, `rst_ni`, `apb_req_i`, `apb_rsp_o`, `wdt_pause_i`, `wdt_rst_o`, `irq_o`, `irq_timer_o`; `PREADY` = 1 | REF-001, D51 | Mọi cấu hình | Mô phỏng, TEST-TIMER1 |
| REQ-RST-001 | Sau reset mọi thanh ghi PHẢI về giá trị trong bảng thanh ghi; `irq_o` = 0 và `wdt_rst_o` = 0 | D51, D66 | Mọi cấu hình | Mô phỏng, TEST-TIMER1 |
| REQ-REG-001 | Trường `rw` PHẢI đọc lại đúng giá trị ghi (che theo độ rộng trường) | D25 | Mọi cấu hình | Mô phỏng, TEST-TIMER1 |
| REQ-REG-002 | Ghi vào trường `ro` PHẢI bị bỏ qua, không lỗi | D25 | Mọi cấu hình | Mô phỏng, TEST-TIMER1 |
| REQ-REG-003 | Địa chỉ không có thanh ghi, không thẳng hàng, hoặc ghi `PSTRB` != 4'b1111 PHẢI trả `PSLVERR` và không đổi trạng thái | REF-001, D25 | Mọi cấu hình | Mô phỏng, TEST-TIMER1 |
| REQ-FUNC-001 | Tick PHẢI xảy ra đúng một lần mỗi `PRESCALE.div + 1` clock; đổi `div` có hiệu lực ngay (so `pre >= div`); `div` = 0: tick mỗi clock | D51 | Mọi cấu hình | Mô phỏng, TEST-TIMER2 |
| REQ-FUNC-002 | Timer one-shot PHẢI đặt ngắt và `done` khi chạm `CMP`, dừng giữ COUNT; `en` = 0 xóa COUNT và `done` để chạy lại | D51, D66 | Mọi cấu hình | Mô phỏng, TEST-TIMER3 |
| REQ-FUNC-003 | Timer chu kỳ PHẢI đặt ngắt và đặt COUNT về 0 mỗi lần chạm `CMP` (chu kỳ `CMP` tick, `CMP` = 0 như 1); hai timer PHẢI độc lập | D51, D66 | Mọi cấu hình | Mô phỏng, TEST-TIMER3 |
| REQ-FUNC-004 | Điều kiện chạm PHẢI là `COUNT + 1 >= CMP` tính trên 32 bit (CMP lớn hơn 16 bit chạy đúng; hạ `CMP` dưới COUNT thì chạm ở tick kế) | D66 | Mọi cấu hình | Mô phỏng, TEST-TIMER3 |
| REQ-FUNC-005 | Hành vi toàn khối PHẢI khớp mô hình từng cycle với lưu lượng APB, pause và reset ngẫu nhiên | D51 | Mọi cấu hình | Mô phỏng ngẫu nhiên, TEST-TIMER8 |
| REQ-FUNC-006 | Khi `TIMER0_CTRL.mode64` = 1, `TIMER0` và `TIMER1` **PHẢI** ghép thành một bộ đếm tự do 64 bit: `COUNT64` = {`TIMER1_COUNT`, `TIMER0_COUNT`} tăng 1 mỗi tick khi `TIMER0_CTRL.en` = 1 và về 0 khi `en` = 0; `CMP64` = {`TIMER1_CMP`, `TIMER0_CMP`}; `irq_timer_o` **PHẢI** bằng (`en` và `COUNT64` >= `CMP64`) ở mức, tổ hợp từ thanh ghi; hai kênh 32 bit **PHẢI** bị vô hiệu (không đặt `INTR_STATE.timer0/1`, `done` = 0); `irq_timer_o` **PHẢI** bằng 0 khi `mode64` = 0; số nhớ **PHẢI** lan từ nửa thấp sang nửa cao và tràn 64 bit quay về 0. | D91 | Mọi cấu hình | Mô phỏng: TEST-TIMER10, TEST-TIMER8 (lockstep); mutant M27–M33 |
| REQ-IRQ-001 | `INTR_STATE` PHẢI là w1c theo từng bit; ghi 0 không xóa | D25 | Mọi cấu hình | Mô phỏng, TEST-TIMER4 |
| REQ-IRQ-002 | `irq_o` PHẢI bằng OR của (`INTR_STATE` AND `INTR_ENABLE`), tổ hợp từ thanh ghi | D51 | Mọi cấu hình | Mô phỏng, TEST-TIMER4 |
| REQ-IRQ-003 | Sự kiện phần cứng đặt cờ PHẢI thắng lệnh xóa w1c cùng cycle | D25 | Mọi cấu hình | Mô phỏng, TEST-TIMER4 |
| REQ-WDT-001 | Với cấu hình hợp lệ, cờ `wdt_bark` PHẢI được đặt đúng khi WDT_COUNT đạt `BARK` (tick thứ `BARK` kể từ lúc bật hoặc pet), một lần mỗi chu kỳ pet | D66 | Mọi cấu hình | Mô phỏng, TEST-TIMER5 |
| REQ-WDT-002 | `wdt_rst_o` PHẢI lên 1 đúng khi WDT_COUNT đạt `BITE`; bộ đếm đứng sau đó | D66 | Mọi cấu hình | Mô phỏng, TEST-TIMER5 |
| REQ-WDT-003 | `wdt_rst_o` PHẢI là mức, giữ 1 tới khi `rst_ni` về 0; tắt watchdog, pet, xóa cờ không được hạ nó | D66 | Mọi cấu hình | Mô phỏng, TEST-TIMER5 |
| REQ-WDT-004 | Cấu hình hợp lệ là 1 <= `BARK` < `BITE`; cấu hình không hợp lệ PHẢI làm bộ đếm không chạy (giữ giá trị) và `WDT_CTRL.cfg_err` = 1 | D67 | Mọi cấu hình | Mô phỏng, TEST-TIMER5 |
| REQ-WDT-005 | Khi `en` bật lại (0 sang 1) bộ đếm PHẢI bắt đầu từ 0 và cho phép bark mới; cờ `INTR_STATE` cũ vẫn dính tới khi w1c | D67 | Mọi cấu hình | Mô phỏng, TEST-TIMER5 |
| REQ-WDT-006 | Ghi `0x5045_5421` vào `WDT_PET` PHẢI nạp lại WDT_COUNT = 0 và cho phép bark lại; sau bite pet PHẢI bị bỏ qua | D68 | Mọi cấu hình | Mô phỏng, TEST-TIMER6 |
| REQ-WDT-007 | Ghi giá trị khác magic PHẢI không đổi bộ đếm, tăng `WDT_BADPET` (bão hòa 255, chỉ reset mới xóa) và đặt cờ `wdt_badpet` | D68 | Mọi cấu hình | Mô phỏng, TEST-TIMER6 |
| REQ-WDT-008 | Pet và tick cùng cycle PHẢI để pet thắng (không bark, không bite) | D68 | Mọi cấu hình | Mô phỏng, TEST-TIMER6 |
| REQ-WDT-009 | Khi `lock` được ghi 1 lúc watchdog đang bật, trạng thái bật PHẢI bị chốt tới reset (ghi `en` = 0 không tắt); `lock` ghi lúc watchdog chưa bật PHẢI bị bỏ qua | D66 | Mọi cấu hình | Mô phỏng, TEST-TIMER7 |
| REQ-WDT-010 | `wdt_pause_i` = 1 PHẢI dừng bộ đếm watchdog (không bark, không bite); không ảnh hưởng timer thường; pet vẫn nhận | D51 | Mọi cấu hình | Mô phỏng, TEST-TIMER7 |
| REQ-PPA-001 | IP NÊN nhỏ hơn 5% LE của EP4CE22F17C6 (1 116 LE; D107, trước đó 1% LE của EP4CE115) | D51, D107 | FPGA | Quartus trên EP4CE115 trước D107: 1 035 LE (4,6% của EP4CE22); chưa đo lại trên EP4CE22 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-BASE | FEAT-001..006 | Không có | APB 32 bit, `irq_o`, `wdt_*` | Cấu hình duy nhất (không có tham số elaborate) | Mô phỏng mức khối |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `u_reg_top` (`timer_reg_top`, sinh) | APB4 Completer, thanh ghi, w1c, xung `qe` của `WDT_PET` | `apb_*`, `reg2hw`, `hw2reg` | CLK-SYS / RST-SYS | Thanh ghi rw, cờ ngắt |
| bộ chia (trong `timer`) | `tick` = (`pre_q` >= `div`); `pre_q` chạy tự do | `prescale_div` → `tick` | CLK-SYS / RST-SYS | `pre_q` 16 bit |
| `u_chan0`, `u_chan1` (`timer_chan`) | Một timer: đếm, so `CMP`, one-shot/chu kỳ | `tick`, `en`, `periodic`, `cmp` → `count`, `done`, `hit` | CLK-SYS / RST-SYS | `count_q` 32 bit, `done_q` |
| `u_wdt` (`timer_wdt`) | Watchdog: đếm, bark, bite, pet, lock, pause | `tick`, `pause`, `en`, `lock`, `bark`, `bite`, `pet` → `count`, `bark_evt`, `rst` | CLK-SYS / RST-SYS | `count_q`, `bark_seen_q`, `rst_q`, `lock_q`, `en_lat_q`, `badpet_q` |

## Block diagram

![IP timer — bộ chia dùng chung, kênh timer, watchdog và ngắt gộp (từ RTL rtl/timer; nguồn docs/ip/timer/timer_block.dgm.yml)](timer_block.svg){width=97%}

Watchdog với chân `wdt_pause_i`, `wdt_rst_o` được vẽ riêng ở hình sau.

![IP timer — watchdog: tick, pause, cấu hình và sự kiện với u_reg_top, wdt_rst_o (từ RTL rtl/timer; nguồn docs/ip/timer/timer_wdt.dgm.yml)](timer_wdt.svg){width=100%}

## Giao dịch và luồng dữ liệu

1. CPU cấu hình qua APB; `u_reg_top` giữ giá trị trong `reg2hw`.
2. Mỗi clock bộ chia sinh `tick` hoặc không; các kênh và watchdog chỉ hành động ở cycle có `tick`.
3. Sự kiện (chạm CMP, bark, pet sai) làm cờ tương ứng trong `INTR_STATE` lên 1 ở cạnh lên kế tiếp; `irq_o` là OR tổ hợp của cờ AND mặt nạ.
4. Bite chốt `rst_q`; `wdt_rst_o` = `rst_q` cho tới khi SYSCTRL kéo `rst_ni` xuống.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | `irq_o` = OR(`INTR_STATE` AND `INTR_ENABLE`) ở mọi cycle | Monitor lockstep (so `irq_o` mỗi cycle), TEST-TIMER1..8 |
| INV-002 | `wdt_rst_o` chỉ lên khi bộ đếm watchdog đạt `BITE`; đã lên thì không xuống trước reset | Monitor lockstep mỗi cycle |
| INV-003 | COUNT của timer = 0 khi `en` = 0 | Mô hình lockstep (đọc COUNT) |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-APB | AMBA APB4 (IHI0024E) | Completer | Vào/ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-IRQ | Ngắt mức | Nguồn | Ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-WDT | Tín hiệu riêng | `wdt_pause_i` vào, `wdt_rst_o` ra | Vào/ra | CLK-SYS | Bắt buộc | Mọi cấu hình |

## Danh sách cổng đầy đủ

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock hệ thống `clk_sys` | CLK-SYS | Clock | – | – | Mọi cấu hình |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, tích cực thấp (reset hệ thống từ SYSCTRL) | CLK-SYS | Reset | – | Đặt bất đồng bộ | Mọi cấu hình |
| `apb_req_i` | vào | 74 | `apb_pkg::apb_req_t` | CLK-SYS | Dữ liệu | – | Lấy mẫu ở cạnh lên | Mọi cấu hình |
| `apb_rsp_o` | ra | 34 | `apb_pkg::apb_rsp_t` (`PREADY` = 1) | CLK-SYS | Dữ liệu | 0 | Tổ hợp từ thanh ghi | Mọi cấu hình |
| `wdt_pause_i` | vào | 1 | 1 = dừng bộ đếm watchdog (nối debug mode CPU) | CLK-SYS | Mức, đồng bộ | – | Lấy mẫu ở cạnh lên; phải đồng bộ với `clk_i` | Mọi cấu hình |
| `wdt_rst_o` | ra | 1 | Yêu cầu reset hệ thống: mức, giữ 1 tới reset | CLK-SYS | Mức (flop) | 0 | Từ flop `rst_q` | Mọi cấu hình |
| `irq_o` | ra | 1 | Ngắt mức gộp tới `intmap` nguồn 2 (D86) | CLK-SYS | Mức (tổ hợp từ thanh ghi) | 0 | Ổn định sau cạnh lên | Mọi cấu hình |
| `irq_timer_o` | ra | 1 | Ngắt thời gian mức của chế độ 64 bit, nối `irq_timer_i` của Ibex (D91) | CLK-SYS | Mức (tổ hợp từ thanh ghi) | 0 | Ổn định sau cạnh lên | Mọi cấu hình |

## Hành vi giao thức

APB4 do `timer_reg_top` (reggen) hiện thực, không wait state, giao dịch hoàn tất ở pha access. Chi tiết lỗi ở mục "Hành vi truy cập bus".

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `irq_o` (bit `timer0`, `timer1`) | Mức cao | Timer chạm `CMP` | Ghi 1 vào bit tương ứng của `INTR_STATE` | `INTR_ENABLE`; không ưu tiên (một ngắt gộp) | Không (một miền) | 0 |
| `irq_o` (bit `wdt_bark`) | Mức cao | Bộ đếm watchdog đạt `BARK` | Ghi 1 vào `INTR_STATE.wdt_bark` | `INTR_ENABLE` | Không | 0 |
| `irq_o` (bit `wdt_badpet`) | Mức cao | Ghi `WDT_PET` sai magic | Ghi 1 vào `INTR_STATE.wdt_badpet` | `INTR_ENABLE` | Không | 0 |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Reset sau bite | Bên tích hợp (SYSCTRL) PHẢI dùng `wdt_rst_o` tạo reset hệ thống và PHẢI reset chính `timer` bằng `rst_ni` trong reset đó (nếu không `wdt_rst_o` vẫn giữ 1) | Đã chốt (D66) |
| Nguyên nhân reset | SYSCTRL chốt `RESET_CAUSE.wdt` ở cạnh lên đầu tiên của `wdt_rst_o` (mức giữ nên không mất sự kiện) | Đã chốt |
| `wdt_pause_i` | PHẢI đồng bộ với `clk_i` (debug mode của Ibex cùng `clk_sys`); nếu khác miền thì bên tích hợp thêm bộ đồng bộ 2 FF | Đã chốt |
| `intmap` | `irq_o` nối nguồn 2 của `intmap`, ngắt mức; `irq_timer_o` nối `irq_timer_i` của Ibex (D86, D91) | Đã chốt |
| Địa chỉ | Base `0x4000_2000`; offset ở bảng thanh ghi | Đã chốt |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 | – | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| Không áp dụng: một miền clock | | | | |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ đặt, đồng bộ nhả (do SYSCTRL) | Toàn IP, kể cả `rst_q`, `lock_q` | Đồng bộ với CLK-SYS | Theo bảng thanh ghi; `rst_q` = 0, `lock_q` = 0 |

## Power intent

Không áp dụng: một miền nguồn.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24). IP không có tham số elaborate: độ rộng cố định (bộ chia 16 bit, đếm 32 bit), magic là hằng `PetMagic = 32'h5045_5421` trong `timer_wdt.sv`.

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng |
|---|---|---|---|---|---|---|
| Không có | | | | | | |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `PRESCALE.div` | 16 bit | Không dấu, 0..65535 | Ghi 32 bit cắt còn 16 | Không tràn (so `>=`) |
| `COUNT`, `CMP`, `BARK`, `BITE` | 32 bit | Không dấu | – | `count + 1` modulo 2^32, nhưng bộ đếm luôn dừng hoặc quay về 0 trước khi tràn (CMP/BITE <= 0xFFFF_FFFF) |
| `WDT_BADPET.count` | 8 bit | Không dấu | – | Bão hòa 255 |
| `PetMagic` | 32 bit | `0x5045_5421` ("PET!") | – | – |

# Hành vi chức năng chi tiết

## Quy ước thời gian

Mẫu `k` là cạnh xuống giữa cạnh lên `R(k-1)` và `R(k)`. Một lệnh ghi APB có pha access ở mẫu `n` có hiệu lực (giá trị trong thanh ghi) sau cạnh `R(n)`; cạnh `R(n+1)` là cạnh đầu tiên dùng giá trị mới. Xung `qe` của `WDT_PET` kéo dài một cycle sau `R(n)`, nên pet tác dụng ở `R(n+1)`. Cờ do sự kiện ở `R(m)` đặt thấy ở mẫu `m+1`, và `irq_o` lên ở mẫu `m+1` nếu đã bật mặt nạ.

## Bộ chia tick

`pre_q` chạy tự do từ reset. Ở mỗi cạnh lên: `tick` = (`pre_q` >= `div`); nếu `tick` thì `pre_q` = 0, ngược lại `pre_q` = `pre_q + 1`. Vậy `tick` lặp mỗi `div + 1` clock; đổi `div` xuống dưới `pre_q` hiện tại cho tick ngay ở cạnh kế. Pha tick không gắn với thời điểm bật `en`: tick đầu tiên sau khi bật đến sau 1 tới `div + 1` clock.

## Timer (mỗi kênh)

Ở cạnh lên:

- `en` = 0: `COUNT` = 0, `done` = 0.
- `en` = 1, chưa `done`, có `tick`: `nxt` = `COUNT + 1`; nếu `nxt >= CMP` thì đặt cờ ngắt (`hit`). Chu kỳ (`periodic` = 1): `COUNT` = 0. Một lần: `COUNT` = `nxt`, `done` = 1 (dừng).
- Còn lại: giữ nguyên.

Hệ quả: chu kỳ ngắt = `CMP` tick (CMP = 0 và 1 đều là mỗi tick). Với one-shot, COUNT dừng ở `max(CMP, 1)` (hoặc cao hơn nếu CMP bị hạ khi đang chạy). Đổi `periodic` hoặc `CMP` khi đang chạy có hiệu lực ở tick kế. Muốn chạy lại one-shot: ghi `en` = 0 rồi `en` = 1.

## Watchdog

Trạng thái: `COUNT`, cờ `bark_seen` (đã bark trong chu kỳ pet này), `rst_q`, `lock_q`, `en_lat_q`, `BADPET`.

- **Bật hiệu lực (`active`)** = `lock_q ? en_lat_q : en`; `en_lat_q` chép `active` mỗi cycle; `lock_q` chốt khi `lock` = 1 lúc `active` = 1, giữ tới reset. Trước khi khóa `active` = `en` (tắt được); sau khi khóa `active` giữ giá trị lúc khóa, ghi `en` không tác dụng.
- **Cấu hình hợp lệ** `cfg_ok` = (`BARK` != 0) và (`BARK` < `BITE`). `cfg_err` = not `cfg_ok`.
- **Chạy** = có `tick`, `cfg_ok`, `wdt_pause_i` = 0, `rst_q` = 0.

Ở mỗi cạnh lên, theo thứ tự ưu tiên:

1. `active` = 0: `COUNT` = 0, `bark_seen` = 0.
2. Pet đúng magic và `rst_q` = 0: `COUNT` = 0, `bark_seen` = 0 (pet thắng tick cùng cycle).
3. Chạy: `COUNT` = `nxt` = `COUNT + 1`; nếu `nxt >= BARK` và `bark_seen` = 0 thì đặt cờ `wdt_bark` và `bark_seen` = 1; nếu `nxt >= BITE` thì `rst_q` = 1.
4. Còn lại giữ nguyên (gồm khi pause, khi cấu hình sai, khi đã bite).

`wdt_rst_o` = `rst_q` (mức, chỉ `rst_ni` xóa). Sau bite, `COUNT` đứng ở giá trị lúc bite, pet bị bỏ qua, nhưng `WDT_BADPET` vẫn đếm pet sai. Pet sai magic: `badpet_evt` đặt cờ `wdt_badpet` và tăng `BADPET` (bão hòa 255), không ảnh hưởng bộ đếm; pet (đúng hay sai) khi watchdog tắt không đổi gì khác.

Thời gian: với `PRESCALE` = 0, bật `en` bằng lệnh ghi ở mẫu `n` thì cờ bark thấy ở mẫu `n + BARK + 1` và `wdt_rst_o` thấy ở mẫu `n + BITE + 1`. Với `div` > 0, trễ thêm tối đa `div` clock (pha bộ chia tự do).

**Quy ước cấu hình (D67):** hợp lệ là 1 <= `BARK` < `BITE`. `BARK` = 0, `BARK` = `BITE`, `BARK` > `BITE` là không hợp lệ: bộ đếm không chạy (đứng, giữ giá trị), `WDT_CTRL.cfg_err` = 1, không bark, không bite (watchdog "mở", cố ý chọn thay vì reset ngay vì giá trị cấu hình sai gần như chắc chắn là lỗi phần mềm trong lúc cấu hình dở; firmware PHẢI đọc `cfg_err` sau khi bật). Giá trị reset (`BARK` = `0x7FFF_FFFF`, `BITE` = `0xFFFF_FFFF`) hợp lệ, nên bật watchdog chưa cấu hình sẽ không reset ngay. Ghi `BARK`/`BITE` khi đang chạy có hiệu lực ngay ở tick kế; `lock` không khóa hai thanh ghi này (giới hạn: reggen chưa hỗ trợ khóa ghi theo cờ; xem TBD-001).

**Khi `en` bật lại (D67):** 0 sang 1 bắt đầu đếm từ `COUNT` = 0, `bark_seen` = 0; cờ `INTR_STATE.wdt_bark` đã đặt vẫn dính tới khi w1c; `rst_q` không bị `en` xóa.

## Chế độ và chuyển trạng thái

Watchdog: `TẮT` (active = 0) → `ĐẾM` (active = 1, chưa bark) → `ĐÃ BARK` (bark_seen = 1) → `ĐÃ BITE` (rst_q = 1, chỉ reset thoát). Pet đúng từ `ĐẾM`, `ĐÃ BARK` về `ĐẾM` (COUNT = 0). `active` = 0 từ bất kỳ trạng thái trước bite về `TẮT`. Pause và cấu hình sai giữ nguyên trạng thái.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Ghi `PRESCALE`, `CMPn`, `TIMERn_CTRL` | Cấu hình timer | Timer đếm từ tick kế | 1 cycle sau ghi |
| OP-002 | Ghi `INTR_STATE` bit = 1 | Xóa cờ (sự kiện cùng cycle thắng) | Cờ về 0 | 1 cycle |
| OP-003 | Ghi `WDT_BARK`, `WDT_BITE`, rồi `WDT_CTRL.en` = 1 | Bật watchdog | Đếm từ 0 | 1 cycle |
| OP-004 | Ghi `WDT_PET` = magic | Pet | `COUNT` = 0 | Tác dụng ở cạnh thứ 2 sau pha access |
| OP-005 | Ghi `WDT_CTRL.lock` = 1 khi active | Khóa | `locked` = 1 | 1 cycle |

## Hành vi theo cycle

Không có waveform WaveDrom; hành vi theo cycle được định nghĩa bằng mô hình Python trong `dv/timer/test_timer.py` (lớp `TimerModel`) và so sánh từng cycle (lockstep) ở mọi test, cùng các kiểm tra thời điểm tuyệt đối ở TEST-TIMER3, 5, 6, 7.

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| Không có | – | – | – | – |

## Phân xử, đệm và thông lượng

Không áp dụng: không có FIFO hay phân xử. Mỗi truy cập APB hoàn tất một cycle (không wait state).

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| Không áp dụng: chỉ có thanh ghi flop | | | | | | | | |

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Nguồn duy nhất: `rtl/timer/timer_regs.yml` (D25), sinh `rtl/timer/timer_reg_pkg.sv`, `rtl/timer/timer_reg_top.sv` (APB4 Completer), `sw/include/timer_regs.h` và bảng dưới đây bằng `util/reggen`. Base `0x4000_2000`, cửa sổ dùng 128 byte (`addr_width` = 7).

<!-- BEGIN GENERATED: regs -->
*Bảng sinh tự động từ `rtl/timer/timer_regs.yml` bởi `util/reggen/reggen.py` — không sửa tay.*

| Offset | Thanh ghi | Mô tả |
|---|---|---|
| `0x000` | `PRESCALE` | Bộ chia tick chung: một tick mỗi div+1 clock (div = 0: mỗi clock) |
| `0x004` | `INTR_STATE` | Cờ ngắt (w1c); irq_o = OR của (INTR_STATE & INTR_ENABLE) |
| `0x008` | `INTR_ENABLE` | Mặt nạ ngắt |
| `0x010` | `TIMER0_CTRL` | Điều khiển timer 0 |
| `0x014` | `TIMER0_CMP` | Giá trị so sánh timer 0 (CMP = 0 hành xử như CMP = 1) |
| `0x018` | `TIMER0_COUNT` | Bộ đếm timer 0 |
| `0x020` | `TIMER1_CTRL` | Điều khiển timer 1 |
| `0x024` | `TIMER1_CMP` | Giá trị so sánh timer 1 |
| `0x028` | `TIMER1_COUNT` | Bộ đếm timer 1 |
| `0x030` | `WDT_CTRL` | Điều khiển watchdog (D66) |
| `0x034` | `WDT_BARK` | Ngưỡng bark (tick kể từ lần pet/bật) |
| `0x038` | `WDT_BITE` | Ngưỡng bite |
| `0x03c` | `WDT_COUNT` | Bộ đếm watchdog |
| `0x040` | `WDT_PET` | Pet: ghi 0x5045_5421 nạp lại bộ đếm; giá trị khác không làm gì ngoài tăng WDT_BADPET |
| `0x044` | `WDT_BADPET` | Số lần ghi WDT_PET sai magic (bão hòa 255, chỉ xóa bằng reset) |

| Thanh ghi | Field | Bit | Quyền | Reset | Mô tả |
|---|---|---|---|---|---|
| `PRESCALE` | `div` | 15:0 | RW | `0x0` | chu kỳ tick - 1; có hiệu lực ngay |
| `INTR_STATE` | `wdt_badpet` | 3 | W1C | `0x0` | ghi WDT_PET sai magic |
| `INTR_STATE` | `wdt_bark` | 2 | W1C | `0x0` | watchdog đếm tới BARK |
| `INTR_STATE` | `timer1` | 1 | W1C | `0x0` | timer 1 chạm CMP |
| `INTR_STATE` | `timer0` | 0 | W1C | `0x0` | timer 0 chạm CMP |
| `INTR_ENABLE` | `wdt_badpet` | 3 | RW | `0x0` | cho phép ngắt pet sai |
| `INTR_ENABLE` | `wdt_bark` | 2 | RW | `0x0` | cho phép ngắt bark |
| `INTR_ENABLE` | `timer1` | 1 | RW | `0x0` | cho phép ngắt timer 1 |
| `INTR_ENABLE` | `timer0` | 0 | RW | `0x0` | cho phép ngắt timer 0 |
| `TIMER0_CTRL` | `done` | 8 | RO | `0x0` | one-shot đã chạm CMP (xóa bằng en = 0); luôn 0 ở chế độ 64 bit |
| `TIMER0_CTRL` | `mode64` | 2 | RW | `0x0` | 1 = chế độ 64 bit (D91): TIMER0 và TIMER1 ghép thành một bộ đếm tự do 64 bit, COUNT64 = {TIMER1_COUNT, TIMER0_COUNT}, CMP64 = {TIMER1_CMP, TIMER0_CMP}; irq_timer_o = en và COUNT64 >= CMP64 (mức); periodic, done và INTR_STATE.timer0/1 không dùng; en = 0 xóa COUNT64 |
| `TIMER0_CTRL` | `periodic` | 1 | RW | `0x0` | 1 = chu kỳ (COUNT về 0 khi chạm CMP); 0 = một lần (dừng, done = 1) |
| `TIMER0_CTRL` | `en` | 0 | RW | `0x0` | 1 = đếm; 0 = dừng, COUNT về 0 và xóa done |
| `TIMER0_CMP` | `cmp` | 31:0 | RW | `0xffffffff` | ngắt khi COUNT sau tick đạt hoặc vượt CMP |
| `TIMER0_COUNT` | `count` | 31:0 | RO | `0x0` | số tick từ lúc en (hoặc từ lần chạm CMP gần nhất khi periodic) |
| `TIMER1_CTRL` | `done` | 8 | RO | `0x0` | one-shot đã chạm CMP (xóa bằng en = 0) |
| `TIMER1_CTRL` | `periodic` | 1 | RW | `0x0` | 1 = chu kỳ; 0 = một lần |
| `TIMER1_CTRL` | `en` | 0 | RW | `0x0` | 1 = đếm; 0 = dừng, COUNT về 0 và xóa done |
| `TIMER1_CMP` | `cmp` | 31:0 | RW | `0xffffffff` | ngắt khi COUNT sau tick đạt hoặc vượt CMP |
| `TIMER1_COUNT` | `count` | 31:0 | RO | `0x0` | số tick |
| `WDT_CTRL` | `cfg_err` | 10 | RO | `0x0` | cấu hình không hợp lệ (BARK = 0 hoặc BARK >= BITE): bộ đếm không chạy |
| `WDT_CTRL` | `locked` | 9 | RO | `0x0` | đã khóa: en không tắt được tới reset |
| `WDT_CTRL` | `active` | 8 | RO | `0x0` | watchdog đang bật thật (en hiệu lực) |
| `WDT_CTRL` | `lock` | 1 | RW | `0x0` | ghi 1 khi active = 1: khóa trạng thái bật tới reset (ghi 1 khi active = 0 bị bỏ qua) |
| `WDT_CTRL` | `en` | 0 | RW | `0x0` | 1 = bật watchdog; 0 = tắt, WDT_COUNT về 0 (không có tác dụng khi locked = 1) |
| `WDT_BARK` | `bark` | 31:0 | RW | `0x7fffffff` | hợp lệ khi 1 <= BARK < BITE |
| `WDT_BITE` | `bite` | 31:0 | RW | `0xffffffff` | đếm tới BITE: wdt_rst_o lên mức 1 tới reset |
| `WDT_COUNT` | `count` | 31:0 | RO | `0x0` | số tick từ lần pet hoặc lần bật gần nhất |
| `WDT_PET` | `magic` | 31:0 | WO | `0x0` | giá trị magic |
| `WDT_BADPET` | `count` | 7:0 | RO | `0x0` | bộ đếm bão hòa |
<!-- END GENERATED: regs -->

## Trình tự lập trình

1. **Tick và timer:** ghi `PRESCALE.div` (49 999 cho tick 1 kHz ở 50 MHz), `TIMERn_CMP`, `INTR_ENABLE`, rồi `TIMERn_CTRL` (en, periodic). Phục vụ ngắt: đọc `INTR_STATE`, ghi lại giá trị đó để xóa. One-shot chạy lại: ghi `en` = 0 rồi 1.
2. **Watchdog:** ghi `WDT_BARK`, `WDT_BITE` (1 <= BARK < BITE), `INTR_ENABLE.wdt_bark`; ghi `WDT_CTRL.en` = 1; đọc `WDT_CTRL` kiểm `cfg_err` = 0 và `active` = 1; tùy chọn ghi `en` = 1 và `lock` = 1 để khóa.
3. **Pet:** định kỳ ghi `0x5045_5421` vào `WDT_PET` trong khoảng ngắn hơn `BARK` tick. Ngắt bark là cảnh báo cuối cùng trước bite; phần mềm nên pet ngay trong trình phục vụ nếu còn khỏe.
4. **Sau bite:** SYSCTRL reset SoC; firmware đọc `RESET_CAUSE.wdt` (SYSCTRL).

## Kết nối thanh ghi với thiết kế

| Trường | Tín hiệu | Ghi chú |
|---|---|---|
| `PRESCALE.div` | `reg2hw.prescale_div` → so với `pre_q` | |
| `TIMERn_CTRL.en/periodic/done` | `timer_chan`: `en_i`, `periodic_i`, `done_o` | `done` là ro từ phần cứng |
| `TIMERn_CMP`, `COUNT` | `cmp_i`, `count_o` | |
| `INTR_STATE.*` | `hw2reg.intr_state_*_set` do `hit0`, `hit1`, `bark_evt`, `badpet_evt` | w1c, set thắng |
| `WDT_CTRL.en/lock` | `timer_wdt`: `en_i`, `lock_i` | Đọc lại giá trị ghi; `active`, `locked` là trạng thái thật |
| `WDT_BARK/BITE/COUNT` | `bark_i`, `bite_i`, `count_o` | |
| `WDT_PET.magic` | `pet_val_i` và xung `pet_qe_i` | wo: đọc ra 0 |
| `WDT_BADPET.count` | `badpet_cnt_o` | |

## Hành vi truy cập bus

`PREADY` = 1 (không wait state). `PSLVERR` = 1 khi địa chỉ không có thanh ghi, `PADDR[1:0]` != 0, hoặc ghi với `PSTRB` != 4'b1111; giao dịch lỗi không đổi thanh ghi và đọc ra 0. Ghi vào thanh ghi `ro` bị bỏ qua, không lỗi.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | Truy cập APB sai địa chỉ, không thẳng hàng, `PSTRB` != 4'b1111 | `PSLVERR` = 1, không đổi trạng thái | Không | Truy cập đúng | – |
| ERR-002 | Pet sai magic | `WDT_BADPET` tăng, cờ `wdt_badpet` | `INTR_STATE.wdt_badpet` | w1c cờ; bộ đếm chỉ xóa bằng reset | 0 |
| ERR-003 | Cấu hình watchdog không hợp lệ (`BARK` = 0 hoặc `BARK` >= `BITE`) | `WDT_CTRL.cfg_err` = 1, bộ đếm không chạy | Không | Ghi lại `BARK`, `BITE` hợp lệ | `cfg_err` = 0 (giá trị reset hợp lệ) |
| ERR-004 | Watchdog hết giờ (bite) | `wdt_rst_o` = 1 giữ tới reset | Không (SYSCTRL xử lý) | Reset hệ thống | 0 |

# Hiệu năng, công suất và diện tích

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | LE / Fmax (FPGA) | <= 5% LE (D107); Fmax >= 50 MHz | EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), Slow 85C | Quartus | 1 035 LE (0,9%), 382 FF, 100,19 MHz — đạt (`results/syn_fpga/ip_summary.csv`, cấu hình `timer`) | Mục tiêu |
| PPA-002 | Độ trễ APB | 0 wait state | – | Mô phỏng | `PREADY` = 1 (test TIMER1) | Cứng |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint` sạch: Verilator `-Wall` (waiver `lint/timer.vlt`), Icarus elaborate, Verible lint và format. Top dùng Emacs AUTO (`util/vauto.sh`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `timer` | Top: bộ chia, nối khối, ngắt gộp | – | CLK-SYS | APB, `wdt_*`, `irq_o` |
| `timer_reg_top` / `timer_reg_pkg` | Thanh ghi APB (sinh) | `u_reg_top` | CLK-SYS | `reg2hw`, `hw2reg` |
| `timer_chan` | Một kênh timer | `u_chan0`, `u_chan1` | CLK-SYS | `tick`, `en`, `cmp`, `count`, `hit` |
| `timer_wdt` | Watchdog | `u_wdt` | CLK-SYS | `tick`, `pause`, `pet`, `rst` |

## Giả định tổng hợp

Không latch (`always_comb` gán đủ), reset bất đồng bộ, không dùng primitive riêng của vendor, không dùng bộ nhớ.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Kiểm chứng bằng mô hình Python viết độc lập với RTL, chạy lockstep từng cycle cùng DUT (monitor lấy mẫu bus APB và `wdt_pause_i`, so `irq_o`, `wdt_rst_o`, dữ liệu đọc và `PSLVERR` ở mọi cycle) cộng các kiểm tra thời điểm tuyệt đối ghi ngay trong test (ví dụ cờ ngắt phải lên đúng `CMP + 1` mẫu sau lệnh ghi `en`) để mô hình và RTL không cùng sai im lặng. Các nhóm chạy bằng `make sim IP=timer` (suite smoke, regress, full; `tests.yml`).

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-TIMER1 `test_reset_and_regs` | REQ-IF-001, REQ-RST-001, REQ-REG-001..003 | Đọc mọi giá trị reset; rw đọc lại; ghi ro; địa chỉ sai, không thẳng hàng, `PSTRB` một phần; reset giữa chừng | Khớp bảng và mô hình | Có định hướng | CFG-BASE |
| TEST-TIMER2 `test_prescale` | REQ-FUNC-001 | `div` = 0, 1, 3, 300 (bốn tick đo bằng hiệu thời gian hai lần chạy); hạ `div` từ 1000 xuống 2 khi đang đếm; `div` = 0xFFFF (65 536 cycle) | Khoảng tick = `div + 1`; hạ có hiệu lực ngay | Có định hướng | CFG-BASE |
| TEST-TIMER3 `test_oneshot`, `test_periodic`, `test_cmp_corner` | REQ-FUNC-002..004 | One-shot với `CMP` = 5, 1, 0 và `div` = 0, 2; periodic hai timer `CMP` 4 và 7; đổi chế độ khi chạy; `CMP` = 0x1_0005 (bắn đúng ở 65 541 tick); `CMP` mặc định; hạ `CMP` dưới COUNT | Thời điểm ngắt tuyệt đối; COUNT, done đúng; chạy lại bằng `en` 0→1 | Có định hướng | CFG-BASE |
| TEST-TIMER4 `test_irq` | REQ-IRQ-001..003 | Hai timer ngắt; mặt nạ; w1c từng bit; ghi 0; periodic mỗi cycle với w1c liên tục | `irq_o` đúng; set thắng clear | Có định hướng | CFG-BASE |
| TEST-TIMER5 `test_wdt_bark_bite`, `test_wdt_cfg` | REQ-WDT-001..005 | BARK 10, BITE 25 với `div` 0 và 3; bark một lần mỗi chu kỳ pet; mức `wdt_rst_o`; tắt không hạ rst; cấu hình sai (BARK = 0, BARK = BITE, BARK > BITE); cấu hình nhỏ nhất 1/2; sai cấu hình khi đang chạy; bật lại | Bark ở mẫu `n + 11`, bite ở `n + 26`; `cfg_err`; COUNT đứng sau bite | Có định hướng | CFG-BASE |
| TEST-TIMER6 `test_wdt_pet`, `test_wdt_race` | REQ-WDT-006..008 | Pet đều không bark; pet sai một bit, bit cao, bit 16; pet sai mãi vẫn bite; `BADPET` bão hòa 255; pet sau bite; quét độ trễ pet quanh BITE (16 điểm) và BARK (10 điểm) | Pet thắng khi tới trước hoặc cùng cạnh tick; cả hai nhánh (cứu được, không cứu được) đều xảy ra | Có định hướng | CFG-BASE |
| TEST-TIMER7 `test_wdt_lock`, `test_wdt_pause` | REQ-WDT-009, 010 | Lock khi chưa active (bỏ qua); lock khi active rồi ghi `en` = 0; pause 200 cycle (timer 0 vẫn chạy); pet trong lúc pause; pause đúng một cycle trước bite; pause từ reset | Active giữ 1; COUNT đứng khi pause; bite trễ đúng một tick | Có định hướng | CFG-BASE |
| TEST-TIMER8 `test_random` | REQ-FUNC-005 | 1 500 thao tác APB ngẫu nhiên (hạt giống `TIMER_SEED`, mặc định 1) trộn đọc/ghi mọi thanh ghi, giá trị nhỏ để hay chạm sự kiện, pause ngẫu nhiên, reset ngẫu nhiên | Khớp mô hình từng cycle | Ngẫu nhiên có hạt giống | CFG-BASE |
| TEST-TIMER10 `test_mode64` | REQ-FUNC-006 | Chế độ 64 bit: `CMP64` nhỏ, mức `irq_timer_o` lên đúng lúc; tăng/giảm `CMP` làm mức hạ/lên; `en` = 0 xóa `COUNT64`; tràn nửa thấp sang nửa cao và tràn 64 bit (nạp trực tiếp bộ đếm); quay về chế độ 32 bit (`irq_timer_o` = 0 dù `CMP64` nhỏ); kênh 1 không bị ảnh hưởng; mô hình lockstep so `irq_timer_o` mỗi cycle | Khớp mô hình; mức đúng | Có định hướng + lockstep | CFG-BASE |

## Mô hình tham chiếu và vector chính thức

Không có chuẩn chính thức và không có vector chính thức cho timer/watchdog (CLAUDE.md quy tắc 6 áp dụng bằng cách: mô hình viết độc lập, kiểm thời điểm tuyệt đối, và mutation). Mô hình `TimerModel` trong `dv/timer/test_timer.py` viết từ mục "Hành vi chức năng chi tiết" này, không đọc RTL. Tham khảo thiết kế (không phải vector): OpenTitan `aon_timer` (REF-002).

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Chưa có | – | Chưa có SVA, chưa đo coverage (TBD-002) | INV-001..003 kiểm bằng monitor lockstep thay thế |

## Mutation test

| Mã | Lỗi cài vào | Kết quả (cấu hình default, dừng ở test FAIL đầu) |
|---|---|---|
| MUT-001 (M1) | bộ chia: so sánh >= thành == (hạ PRESCALE khi đang đếm không còn có hiệu lực) | bị bắt (test FAIL ở lần thứ 2 trong 13 test) |
| MUT-002 (M2) | bộ chia: không xóa bộ đếm khi tick | bị bắt (test FAIL ở lần thứ 2 trong 13 test) |
| MUT-003 (M3) | bộ chia: bước đếm 2 thay vì 1 | bị bắt (test FAIL ở lần thứ 2 trong 13 test) |
| MUT-004 (M4) | kênh 0 lấy CMP của timer 1 | bị bắt (test FAIL ở lần thứ 2 trong 13 test) |
| MUT-005 (M5) | cờ ngắt timer 1 bị set bởi hit của timer 0 | bị bắt (test FAIL ở lần thứ 3 trong 13 test) |
| MUT-006 (M6) | ngắt pet sai không nằm trong irq_o | bị bắt (test FAIL ở lần thứ 9 trong 13 test) |
| MUT-007 (M7) | so sánh >= thành == (CMP = 0 và hạ CMP dưới COUNT không bắn) | bị bắt (test FAIL ở lần thứ 3 trong 13 test) |
| MUT-008 (M8) | bỏ chế độ periodic | bị bắt (test FAIL ở lần thứ 4 trong 13 test) |
| MUT-009 (M9) | one-shot không đặt done (tiếp tục đếm và bắn) | bị bắt (test FAIL ở lần thứ 3 trong 13 test) |
| MUT-010 (M10) | en = 0 không xóa COUNT | bị bắt (test FAIL ở lần thứ 3 trong 13 test) |
| MUT-011 (M11) | hit_o bắn lại sau khi one-shot done | bị bắt (test FAIL ở lần thứ 3 trong 13 test) |
| MUT-012 (M12) | COUNT rộng 16 bit (nxt bị cắt) | bị bắt (test FAIL ở lần thứ 5 trong 13 test) |
| MUT-013 (M13) | pet nhận mọi giá trị | bị bắt (test FAIL ở lần thứ 9 trong 13 test) |
| MUT-014 (M14) | so sánh magic chỉ 16 bit thấp | bị bắt (test FAIL ở lần thứ 9 trong 13 test) |
| MUT-015 (M15) | BARK < BITE thành BARK <= BITE | bị bắt (test FAIL ở lần thứ 8 trong 13 test) |
| MUT-016 (M16) | BARK = 0 được coi là hợp lệ | bị bắt (test FAIL ở lần thứ 8 trong 13 test) |
| MUT-017 (M17) | wdt_pause_i bị bỏ qua | bị bắt (test FAIL ở lần thứ 12 trong 13 test) |
| MUT-018 (M18) | lock chốt cả khi chưa active | bị bắt (test FAIL ở lần thứ 11 trong 13 test) |
| MUT-019 (M19) | lock không giữ en (active theo en_i) | bị bắt (test FAIL ở lần thứ 11 trong 13 test) |
| MUT-020 (M20) | bite trễ một tick (> thay vì >=) | bị bắt (test FAIL ở lần thứ 7 trong 13 test) |
| MUT-021 (M21) | pet vẫn nạp lại sau bite | bị bắt (test FAIL ở lần thứ 9 trong 13 test) |
| MUT-022 (M22) | bộ đếm pet sai không bão hòa (quay vòng) | bị bắt (test FAIL ở lần thứ 9 trong 13 test) |
| MUT-023 (M23) | bark bắn khi pet cùng cycle | bị bắt (test FAIL ở lần thứ 10 trong 13 test) |
| MUT-024 (M24) | bark bắn lại sau khi xóa cờ (bỏ bark_seen) | bị bắt (test FAIL ở lần thứ 7 trong 13 test) |
| MUT-025 (M25) | bộ đếm vẫn chạy sau bite | bị bắt (test FAIL ở lần thứ 7 trong 13 test) |
| MUT-026 (M26) | pet đúng không xóa bark_seen (bark không bắn lại) | bị bắt (test FAIL ở lần thứ 7 trong 13 test) |
| MUT-027 (M27) | chế độ 64 bit: mức irq_timer_o dùng > thay vì >= | bị bắt (1/14 test FAIL) |
| MUT-028 (M28) | chế độ 64 bit: bộ đếm không có số nhớ sang nửa cao | bị bắt (1/14 test FAIL) |
| MUT-029 (M29) | chế độ 64 bit: mức irq_timer_o không xét en | bị bắt (2/14 test FAIL) |
| MUT-030 (M30) | chế độ 64 bit: kênh 0 không bị vô hiệu (vẫn đặt INTR_STATE.timer0) | bị bắt (2/14 test FAIL) |
| MUT-031 (M31) | chế độ 64 bit: TIMER1_COUNT không đọc nửa cao của COUNT64 | bị bắt (1/14 test FAIL) |
| MUT-032 (M32) | bộ đếm 64 bit chạy cả khi không ở chế độ 64 bit (irq_timer_o lên ở chế độ 32 bit) | bị bắt (1/14 test FAIL) |
| MUT-033 (M33) | chế độ 64 bit: CMP64 ghép ngược hai nửa | bị bắt (1/14 test FAIL) |

Tổng: 33/33 mutant bị bắt, không có mutant tương đương. Lần chạy đầu của M32 lọt (bộ đếm 64 bit chạy ở chế độ 32 bit không bị phát hiện vì `CMP64` trong test quá lớn); đã sửa `test_mode64` dùng `CMP64` nhỏ ở chế độ 32 bit rồi M32 bị bắt.

Nguồn: `dv/timer/timer_mutants.yml`; chạy `make mutate IP=timer`.

## Kết quả

Chạy ngày 2026-12-15 (v0.3) trên cây làm việc chưa commit (xem `results/sim/timer/summary.csv`). Công cụ: Icarus Verilog 13.0, Verilator 5.054, cocotb 2.1.0.

| Lệnh | Kết quả |
|---|---|
| `make sim IP=timer SUITE=full` (icarus) | 14 test PASS, 0 FAIL |
| `make sim IP=timer SUITE=full` (verilator) | 14 test PASS, 0 FAIL |
| `make mutate IP=timer` | 33/33 mutant bị bắt (26 mutant của v0.1–0.2 đã bắt ở lần chạy 2026-12-14; M27–M33 bắt ở 2026-12-15) |
| `make lint IP=timer` | Verilator `-Wall` (waiver `lint/timer.vlt`), Icarus, Verible lint và format đều sạch |
| Quartus (`fpga/de0-nano/synth_ip/run.sh timer`) | 1 035 LE, 382 FF, 0 M9K, Fmax 100,19 MHz |

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Không có yêu cầu riêng; toàn bộ là flop đồng bộ, reset bất đồng bộ |
| Clock / reset khi test | Reset bất đồng bộ `rst_ni` có thể được điều khiển trực tiếp khi quét |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz) | Theo SDC chung của SoC | Một nhóm | SDC cấp SoC |

## Ngân sách timing giao tiếp

Đường dài nhất: bộ so 32 bit `count + 1 >= cmp` và cộng 32 bit trong một cycle (trong `timer_chan`, `timer_wdt`); `irq_o` là tổ hợp từ thanh ghi ra cổng (bên tích hợp nên đệm bằng thanh ghi ở PLIC). `wdt_rst_o` ra từ flop.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| Không có | | | | | | | |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Không dùng M9K; logic và flop thường |
| ASIC (SKY130, OpenLane2) | Không có macro; `wdt_pause_i` đồng bộ với `clk_i` (xem hợp đồng tích hợp) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Firmware lỗi không được tắt watchdog đã khóa; pet nhầm (con trỏ lạc ghi giá trị khác) không nạp lại | REQ-WDT-009, REQ-WDT-007 |
| An toàn chức năng | Cấu hình sai không được tự gây reset (fail-open, báo `cfg_err`); bite là mức giữ tới reset nên SYSCTRL không mất sự kiện | REQ-WDT-004, REQ-WDT-003 |
| Giới hạn đã biết | `lock` không khóa `BARK`/`BITE` (TBD-001); firmware có thể đặt `BITE` rất lớn để vô hiệu hóa thực tế | Ghi nhận; xử lý nếu reggen hỗ trợ khóa ghi |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-IF-001 | `timer`, `timer_reg_top` | TEST-TIMER1 | Mô phỏng | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-RST-001 | mọi module | TEST-TIMER1 | Mô phỏng | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-REG-001..003 | `timer_reg_top` | TEST-TIMER1 | Mô phỏng | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-FUNC-001 | `timer` (bộ chia) | TEST-TIMER2 | Mô phỏng | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-FUNC-002..004 | `timer_chan` | TEST-TIMER3 | Mô phỏng | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-FUNC-005 | toàn khối | TEST-TIMER8 | Mô phỏng ngẫu nhiên | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-FUNC-006 | `timer_count64`, `timer` | TEST-TIMER10, TEST-TIMER8; M27–M33 | Mô phỏng, lockstep, mutation | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-IRQ-001..003 | `timer_reg_top`, `timer` | TEST-TIMER4 | Mô phỏng | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-WDT-001..005 | `timer_wdt` | TEST-TIMER5 | Mô phỏng | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-WDT-006..008 | `timer_wdt` | TEST-TIMER6 | Mô phỏng | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-WDT-009, 010 | `timer_wdt` | TEST-TIMER7 | Mô phỏng | CFG-BASE | PASS (xem mục Kết quả) |
| REQ-PPA-001 | toàn khối | PPA-001 | Quartus | FPGA | Đạt: 1 035 LE |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | `wdt_pause_i` đồng bộ với `clk_i` | Không có CDC trong IP | Mở (kiểm khi ghép SoC) |
| ASM-002 | Giả định | SYSCTRL reset `timer` (qua `rst_ni`) trong reset do `wdt_rst_o` gây ra | `wdt_rst_o` hạ xuống | Mở (kiểm khi ghép SoC) |
| DEP-001 | Phụ thuộc | `rtl/apb_pkg` (kiểu `apb_req_t`, `apb_rsp_t`) | – | Đã có |
| D51 | Quyết định | Hai timer + watchdog bark/bite qua SYSCTRL, một ngắt gộp | Kiến trúc | Đã chốt |
| D66 | Quyết định | Bite là mức giữ tới reset; `lock` chốt trạng thái bật (chỉ khi đang bật); bộ đếm đứng sau bite | REQ-WDT-002, 003, 009 | Đã chốt |
| D67 | Quyết định | Cấu hình hợp lệ 1 <= BARK < BITE; không hợp lệ thì không chạy và báo `cfg_err`; bật lại đếm từ 0; reset BARK = 0x7FFF_FFFF, BITE = 0xFFFF_FFFF | REQ-WDT-004, 005 | Đã chốt |
| D68 | Quyết định | Pet bằng magic `0x5045_5421`; pet sai đếm (bão hòa 255) và báo; pet thắng tick cùng cycle; điều kiện chạm là `>=` | REQ-WDT-006..008, REQ-FUNC-004 | Đã chốt |
| TBD-001 | Chưa quyết | Khóa ghi `BARK`/`BITE` theo `lock` (reggen chưa hỗ trợ khóa ghi theo cờ) | Bảo mật | Cần quyết khi mở rộng reggen |
| TBD-002 | Chưa quyết | SVA và coverage chức năng | Kiểm chứng | Sau khi ghép SoC |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| tick | Một xung chia từ clock theo `PRESCALE`; đơn vị đếm của timer và watchdog |
| bark | Cảnh báo watchdog: đặt cờ ngắt khi đếm tới `BARK` |
| bite | Hành động watchdog: yêu cầu reset hệ thống khi đếm tới `BITE` |
| pet | Ghi magic vào `WDT_PET` để nạp lại bộ đếm watchdog |
| lockstep | Mô hình Python bước cùng DUT từng cycle và so kết quả |

# Tài liệu làm cơ sở cho template

1. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
2. Template đặc tả khối `docs/templates/blk/BLK_TEMPLATE.md`.
3. Quyết định về manifest IP (D24) và mô tả thanh ghi (D25) trong `notes/decisions.md`.
4. OpenTitan `aon_timer` (REF-OTAON-001) làm tham khảo thiết kế watchdog.
