---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "sysctrl"
subtitle: "Điều khiển hệ thống: nhận dạng SoC, nguyên nhân reset, reset mềm, thanh ghi nháp, bộ điều khiển reset"
doc_id: "BLK-SYSCTRL-001"
version: "0.4"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "sysctrl (top), sysctrl_rstctrl, sysctrl_reg_top (sinh bởi reggen)"
ip_version: "1.0.0"
ip_status: "draft"
manifest: "rtl/sysctrl/sysctrl.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo hợp đồng thiết kế theo template BLK (D52, D69–D71): RTL, kiểm chứng TEST-SYSCTRL1…11 và mutation 25/25 đã chạy; chưa tổng hợp Quartus (TBD-001)"
  - version: "0.2"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Đổi đường dẫn tham chiếu spec SoC từ docs/spec/soc_spec.md sang docs/spec/soc/SPEC.md (D81); không đổi nội dung kỹ thuật"
  - version: "0.3"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Vẽ lại sơ đồ khối bằng util/diagram (D82)"
  - version: "0.4"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Thêm CPU_CTRL.hold và cổng rst_cpu_no (D87); TEST-SYSCTRL12, mutant M26–M28; đo Quartus"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `sysctrl`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-SYSCTRL*` test của bench `sysctrl` · `MUT` mutant (`M*` trong `dv/sysctrl/sysctrl_mutants.yml`) · `ASM` giả định · `DEP` phụ thuộc · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

**Trạng thái tài liệu (v0.1):** RTL đã cài, kiểm chứng đã chạy (13 test × 6 tổ hợp simulator/cấu hình, mutation 25/25, lint sạch). **Chưa** tổng hợp Quartus (phiên chính làm một lượt cho cả năm ngoại vi; TBD-001), chưa có SVA và coverage chức năng (TBD-002), chưa có số ASIC (D44). Kết quả đo nằm ở `results/sim/sysctrl/summary.csv`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`sysctrl` là ngoại vi APB (base `0x4000_6000`, cửa sổ 4 KB, không có ngắt) làm hai việc: (1) cho firmware biết SoC là gì (ID, phiên bản, FPGA hay ASIC, PLL đã khóa chưa, boot từ đâu, vì sao vừa reset); (2) là **nơi duy nhất tạo reset hệ thống** `rst_sys_no` cho toàn SoC, gộp bốn nguồn: reset nguồn, watchdog bite, `ndmreset` của debugger và reset mềm.

**Bao gồm:** khối thanh ghi (reggen); bộ điều khiển reset (kéo dài, nhả đồng bộ); chốt nguyên nhân reset; hai thanh ghi nháp sống qua reset hệ thống; bộ đồng bộ 2 FF cho `pll_locked_i`, `boot_sel_i`.

**Không bao gồm:** bộ đồng bộ reset nguồn `rst_por_ni` (chip top, D70); tạo `rst_por_ni` từ `KEY[0]` và PLL (chip top); watchdog (TIMER, D51); debug module (SYSDBG); điều khiển clock/PLL; reset từng module riêng (một cây reset duy nhất, không có reset lá); phân biệt miền debug trong cây reset (bước ghép SoC quyết định SYSDBG có dùng `rst_sys_no` hay không).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | Secure Video Provenance SoC (Ibex + cụm SHA-256), spec `docs/system/soc_spec.md` §2.3, §8.1 |
| Công nghệ / thư viện | FPGA: EP4CE22F17C6 (D7); ASIC: SKY130 sky130_fd_sc_hd (D13); RTL không dùng primitive riêng của vendor |
| Chế độ hoạt động và tải | Một clock `clk_sys` 50 MHz (D27); truy cập bus thưa thớt, không có yêu cầu thông lượng |
| Bối cảnh bảo mật / đặc quyền | Reset mềm cần khóa 0xA5 để tránh ghi nhầm; không có phân quyền riêng (CPU là chủ duy nhất của bus ngoại vi); thanh ghi nháp không phải bí mật |
| Phụ thuộc bên ngoài | `apb_pkg` (kiểu `apb_req_t`/`apb_rsp_t`); `rst_por_ni` nhả đồng bộ (ASM-002); nguồn `wdt_rst_i`, `ndmreset_i` là đầu ra thanh ghi cùng `clk_i`, không glitch (ASM-003) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Nhận dạng: `ID`, `VERSION`, `TARGET` (FPGA/ASIC, bit tính năng, `ResetCycles`) | Bắt buộc | Luôn có | REQ-FUNC-001 |
| FEAT-002 | `CLK_STATUS` (PLL khóa) và `BOOT_MODE` (`boot_sel_i`) qua bộ đồng bộ 2 FF | Bắt buộc | Luôn có | REQ-FUNC-002 |
| FEAT-003 | `RESET_CAUSE` w1c, nhiều bit: por, wdt, sw, dm | Bắt buộc | Luôn có | REQ-FUNC-003 |
| FEAT-004 | `SOFT_RESET` khóa 0xA5 | Bắt buộc | Luôn có | REQ-FUNC-004 |
| FEAT-005 | `SCRATCH0/1` sống qua reset hệ thống, mất sau reset nguồn | Bắt buộc | Luôn có | REQ-FUNC-005 |
| FEAT-006 | Gộp bốn nguồn reset, kéo dài `ResetCycles + 2` clock, nhả đồng bộ | Bắt buộc | Luôn có | REQ-RST-001…005 |
| FEAT-007 | Tham số `SocTarget`, `ResetCycles` | Bắt buộc | Luôn có | REQ-CFG-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | Bootloader và driver kiểm tra đúng SoC, biết chạy trên FPGA hay ASIC | Hằng số đọc được ngay sau reset | `ID` = `0x5359_5343`, `TARGET.target` = 0 (FPGA) | Firmware chạy nhầm cấu hình | REQ-FUNC-001 | D52 |
| FEAT-002 | Bootloader chọn nạp từ UART (`SW[17]` = 1) hay chạy chương trình trong flash/SDRAM | Mức chân ổn định (không metastable) | `BOOT_MODE.boot_sel` | Đọc sai chế độ boot | REQ-FUNC-002 | D52, spec §10 |
| FEAT-003 | Sau watchdog bite hay debugger reset, firmware phân biệt khởi động nguội và nóng, ghi nhật ký lỗi | Nguyên nhân chính xác, nhiều bit khi nhiều nguồn | `RESET_CAUSE` = `0x2` sau bite | Không biết vì sao khởi động lại; không phân biệt treo và nguồn | REQ-FUNC-003 | D51, D52 |
| FEAT-004 | Firmware tự khởi động lại (cập nhật cấu hình, thoát lỗi không cứu được) | Một thao tác có khóa chống ghi nhầm | Ghi `0xA5` vào `SOFT_RESET` | Ghi nhầm làm reset giữa chừng | REQ-FUNC-004 | D52 |
| FEAT-005 | Chuyển thông tin qua lần khởi động lại (mã lỗi, cờ "đã cập nhật", địa chỉ resume) | Dữ liệu không bị xóa bởi reset hệ thống | 2 word 32 bit | Mất dữ liệu sau bite; khó chẩn đoán | REQ-FUNC-005 | D52 |
| FEAT-006 | Cứu hệ thống treo (watchdog), debugger reset CPU/ngoại vi | Mọi module (Ibex, cluster, DMA, SDRAM, ngoại vi) cùng được reset đủ lâu và nhả cùng lúc | Thấp 18 clock (`ResetCycles` = 16) = 360 ns @ 50 MHz | Module ra khỏi reset sớm/muộn, kẹt trạng thái, glitch reset | REQ-RST-001…005 | D51, D69 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | AMBA APB Protocol Specification, ARM IHI 0024E; `docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf` | Giao thức completer APB4, `PSTRB`, `PSLVERR` | Hành vi bus do `sysctrl_reg_top` (reggen) hiện thực; kiểm bằng scoreboard |
| REF-002 | OpenTitan `rstmgr`, `docs/references/opensource/opentitan_rstmgr/SPEC.md` (REF-OTRSTMGR-001) | Khái niệm: nguyên nhân reset nhiều bit w1c, POR bất đồng bộ đặt/đồng bộ nhả | Chỉ tham khảo khái niệm, không phải chuẩn |
| REF-003 | `docs/system/soc_spec.md` v0.4 §2.3 (reset), §4 (memory map), §8.1 (tín hiệu liên khối), §10 (boot) | `rst_por_ni`, `wdt_rst`, `ndmreset`, `rst_sys_no`, `boot_sel_i` | Hợp đồng liên khối của SoC |

**Không có chuẩn chính thức** cho hành vi bộ điều khiển reset của một SoC. Hành vi được định nghĩa bởi tài liệu này (D69–D71) và kiểm bằng mô hình Python độc lập theo cycle (mục Đặc tả kiểm chứng).

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (APB, đúng phiên bản đã khai báo) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/sysctrl/sysctrl.yml` (D24). Bảng trong tài liệu phải khớp manifest.
5. Thanh ghi: nguồn duy nhất là `rtl/sysctrl/sysctrl_regs.yml` (D25). Không khai báo lại offset, trường, quyền truy cập hay giá trị reset trong tài liệu này.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`; không đoán, không nới lỏng yêu cầu.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA APB | IHI0024E (APB4) | Completer | `PSTRB` (ghi một phần là lỗi), `PSLVERR`; 0 wait state; không dùng `PPROT` | Ghi với `PSTRB` khác `4'b1111` là lỗi bus (hành vi của reggen, D33) |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | `ID` PHẢI bằng `0x5359_5343`; `VERSION` bằng version manifest (1.0.0 → major 1, minor 0, patch 0); `TARGET.target` bằng `SocTarget`, bốn bit tính năng bằng 1, `TARGET.reset_cycles` bằng `ResetCycles` | D52, D71 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL1 |
| REQ-FUNC-002 | `CLK_STATUS.pll_locked` và `BOOT_MODE.boot_sel` PHẢI là `pll_locked_i`, `boot_sel_i` qua đúng 2 FF (miền `rst_por_ni`, reset về 0); phản ánh giá trị hiện tại của chân | D52, D70 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL8, 11 |
| REQ-FUNC-003 | `RESET_CAUSE` PHẢI là w1c với bit `por`, `wdt`, `sw`, `dm`: `por` = 1 sau reset nguồn, các bit còn lại = 0; phần cứng đặt bit tương ứng ở **cạnh lấy mẫu nguồn**, kể cả khi hệ thống đang giữ reset; nhiều nguồn cùng lúc → nhiều bit; ghi 1 xóa bit, ghi 0 không đổi; đặt của phần cứng thắng xóa cùng cycle; bit không đặt thì không bị đặt bởi bất kỳ nguồn nào khác | D52, D69 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL3, 5, 6 |
| REQ-FUNC-004 | `SOFT_RESET`: ghi `key[7:0] = 0xA5` PHẢI kích đúng một lần reset hệ thống, đặt cause `sw`; khóa khác bị bỏ qua (không reset, không đặt cause, không lỗi bus); `[31:8]` bị bỏ qua; thanh ghi đọc ra 0 | D52, D71 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL3, 4 |
| REQ-FUNC-005 | `SCRATCH0/1` PHẢI giữ giá trị qua reset hệ thống (wdt, dm, sw) và về 0 sau reset nguồn | D52 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL7 |
| REQ-RST-001 | `rst_sys_no` PHẢI thấp ngay (bất đồng bộ) và suốt khi `rst_por_ni` thấp | Brief, D52 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL2 |
| REQ-RST-002 | Sau một xung nguồn 1 clock, `rst_sys_no` PHẢI thấp **đúng `ResetCycles + 2`** mẫu (≥ `ResetCycles`); hạ xuống sau đúng một cạnh kể từ cạnh lấy mẫu nguồn; sau reset nguồn, thấp `ResetCycles + 2` mẫu kể từ cạnh xuống đầu tiên có `rst_por_ni` cao | D69 | Mọi cấu hình | Mô phỏng (phép đo độc lập với mô hình), TEST-SYSCTRL2, 3 |
| REQ-RST-003 | Nguồn là **mức**: giữ cao `k` clock thì thấp `k − 1 + ResetCycles + 2` clock. Nguồn thứ hai đến sau `d` clock (`1 ≤ d ≤ ResetCycles + 2`) PHẢI tạo một đoạn thấp dài `d + ResetCycles + 2`; `d` lớn hơn tạo hai đoạn riêng; không bao giờ có xung cao một clock giữa hai đoạn khi nguồn đến đúng cạnh `rst_sys_no` sắp lên | D69 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL3, 9 |
| REQ-RST-004 | Nhả `rst_sys_no` PHẢI đồng bộ với `clk_i` qua 2 FF; reset PHẢI không glitch (nguồn đến lúc đang nhả ghi đè, không tạo xung cao một clock) | Brief, D69 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL9, mutant M1, M4, M20 |
| REQ-RST-005 | Mọi flop của IP (khối thanh ghi, bộ đồng bộ, bộ reset) PHẢI chạy trên `rst_por_ni`; bus APB PHẢI dùng được khi `rst_sys_no` đang thấp; nhiễu giữa hai sườn clock trên `wdt_rst_i`, `ndmreset_i` PHẢI không gây reset | D52, D71 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL5, 7, 10, mutant M12 |
| REQ-CPU-001 | Thanh ghi `CPU_CTRL` (offset `0x28`, trường `hold` bit 0, `rw`, reset 0) **PHẢI** được đặt ở miền `rst_por_ni` (sống qua reset hệ thống, xóa bằng reset nguồn); cổng `rst_cpu_no` **PHẢI** bằng `rst_sys_no & ~CPU_CTRL.hold` ở mọi cycle: `hold` = 1 giữ CPU ở reset dù reset hệ thống đã nhả; `hold` = 0 thì `rst_cpu_no` theo `rst_sys_no` (kể cả bất đồng bộ khi `rst_por_ni` thấp). | D87 | Mọi cấu hình | Mô phỏng: TEST-SYSCTRL12, TEST-SYSCTRL11 (scoreboard so `rst_cpu_no` mỗi cycle); mutant M26–M28 |
| REQ-IF-001 | Giao tiếp APB4: 0 wait state, `PSLVERR` khi địa chỉ không có thanh ghi hoặc ghi với `PSTRB` khác `4'b1111`; truy cập lỗi không đổi trạng thái, đọc ra 0 | REF-001, D33 | Mọi cấu hình | Mô phỏng, TEST-SYSCTRL1, 11 |
| REQ-CFG-001 | `SocTarget` ∈ {0, 1}; `ResetCycles` ∈ [2, 255]; tham số ngoài dải PHẢI báo lỗi elaboration | D69 | Mọi cấu hình | Elaboration (`$error`), cấu hình n2, n16, n255 |
| REQ-IMPL-001 | RTL PHẢI qua `make lint` sạch (Verilator `-Wall`, Verible), mọi waiver có lý do; khối AUTO không sửa tay | CLAUDE.md quy tắc 4, 5 | Mọi cấu hình | `make lint IP=sysctrl` |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-FPGA (`n16`) | FEAT-001…007; `SocTarget` = 0, `ResetCycles` = 16 | Không có | APB 32 bit | Cấu hình FPGA mặc định | Mô phỏng icarus + verilator, mutation |
| CFG-MIN (`n2`) | `SocTarget` = 1, `ResetCycles` = 2 | Không có | APB 32 bit | Biên dưới của `ResetCycles`, mục tiêu ASIC | Mô phỏng icarus + verilator |
| CFG-MAX (`n255`) | `ResetCycles` = 255 | Không có | APB 32 bit | Biên trên (trường `reset_cycles` 8 bit, bộ đếm 8 bit) | Mô phỏng icarus + verilator |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `u_reg_top` (`sysctrl_reg_top`, sinh) | APB completer, giải mã thanh ghi, `RESET_CAUSE` w1c, `SCRATCH`, xung `qe` của `SOFT_RESET` | APB; `reg2hw`, `hw2reg` | CLK-SYS / RST-POR | cause 4 bit, key 8 bit + qe, scratch 2 × 32 bit |
| bộ đồng bộ `pll_sync_q`, `boot_sync_q` (trong `sysctrl`) | Đồng bộ 2 FF `pll_locked_i`, `boot_sel_i` | chân vào → `hw2reg` | CLK-SYS / RST-POR | 2 × 2 FF |
| gộp yêu cầu (trong `sysctrl`) | `sw_rst_req = qe & (key == 0xA5)`; `rst_req = wdt | ndm | sw`; đặt bit cause | `wdt_rst_i`, `ndmreset_i`, `reg2hw` → `rst_req`, `hw2reg.*_set` | CLK-SYS / RST-POR | không có (tổ hợp) |
| `u_rstctrl` (`sysctrl_rstctrl`) | Bộ đếm lùi `ResetCycles`, bộ đồng bộ nhả 2 FF, xuất `rst_sys_no` | `rst_req` → `rst_sys_no` | CLK-SYS / RST-POR | bộ đếm `⌈log2(ResetCycles+1)⌉` bit, 2 FF |

## Block diagram

![sysctrl: khối thanh ghi, bộ đồng bộ, gộp yêu cầu, bộ điều khiển reset (nguồn docs/ip/sysctrl/sysctrl_block.dgm.yml)](sysctrl_block.svg){width=100%}

## Giao dịch và luồng dữ liệu

1. **Đọc/ghi thanh ghi:** APB tới `u_reg_top`, hoàn tất ở pha access (0 wait state). Ghi `SOFT_RESET` lưu `key` và tạo `qe` một cycle ở cạnh kế (`reg2hw.soft_reset_key_qe`).
2. **Kích reset:** ở cạnh `clk_i` kế tiếp, nếu `rst_req` = 1 (wdt, ndm, hoặc `qe` kèm khóa đúng) thì cùng cạnh đó (a) bit cause tương ứng được đặt, (b) bộ đếm nạp `ResetCycles`, (c) hai FF đồng bộ về 0 nên `rst_sys_no` hạ xuống.
3. **Giữ và nhả:** khi `rst_req` = 0, bộ đếm đếm lùi mỗi clock; khi bằng 0 thì `sync1` lên ở cạnh kế, `sync2` (= `rst_sys_no`) lên ở cạnh sau nữa.
4. **Reset nguồn:** `rst_por_ni` thấp đặt bất đồng bộ bộ đếm = `ResetCycles`, hai FF = 0 (nên `rst_sys_no` = 0), cause = `por`, scratch = 0.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | `rst_por_ni` = 0 ⇒ `rst_sys_no` = 0 (tại mọi mẫu) | Scoreboard (mỗi cycle), TEST-SYSCTRL2 |
| INV-002 | Nếu `rst_sys_no` đã cao thì ở cạnh có `rst_req` = 1 nó hạ xuống; nếu `rst_sys_no` đang thấp thì nó không bao giờ lên trước khi bộ đếm về 0 rồi 2 cạnh | Scoreboard + phép đo độ dài, TEST-SYSCTRL3, 9 |
| INV-003 | Bit cause chỉ được đặt bởi: reset nguồn (por), cạnh có nguồn tương ứng bằng 1; chỉ được xóa bởi ghi w1c hoặc reset nguồn | Scoreboard, TEST-SYSCTRL3, 6, 11 |
| INV-004 | `SCRATCH` và `RESET_CAUSE` không bị đổi bởi `rst_sys_no` | TEST-SYSCTRL7, mutant M12 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-APB | AMBA APB4 (IHI0024E), `apb_pkg::apb_req_t/apb_rsp_t` | Completer (subordinate) | Vào/ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-RSTSRC | Yêu cầu reset mức `wdt_rst_i` (TIMER), `ndmreset_i` (SYSDBG) | Sink | Vào | CLK-SYS (đồng bộ, ASM-003) | Bắt buộc | Mọi cấu hình |
| IF-EXT | `pll_locked_i` (PLL), `boot_sel_i` (`SW[17]`) | Sink | Vào | Không đồng bộ (qua 2 FF) | Bắt buộc | Mọi cấu hình |
| IF-RSTSYS | `rst_sys_no` | Source | Ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-RSTCPU | `rst_cpu_no` | Source | Ra | CLK-SYS | Bắt buộc | Mọi cấu hình |

## Danh sách cổng đầy đủ

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock hệ thống `clk_sys` | CLK-SYS | Clock | – | Sườn lên | Mọi cấu hình |
| `rst_por_ni` | vào | 1 | Reset nguồn, tích cực mức thấp; đặt bất đồng bộ, nhả đồng bộ (ASM-002) | CLK-SYS | Reset | – | Bất đồng bộ đặt | Mọi cấu hình |
| `apb_req_i` | vào | 74 | `apb_req_t` {psel, penable, pwrite, paddr[31:0], pwdata[31:0], pstrb[3:0], pprot[2:0]} | CLK-SYS | Dữ liệu | 0 | Sườn lên | Mọi cấu hình |
| `apb_rsp_o` | ra | 34 | `apb_rsp_t` {pready, prdata[31:0], pslverr} | CLK-SYS | Dữ liệu | pready = 1 | Tổ hợp từ `apb_req_i` và thanh ghi | Mọi cấu hình |
| `wdt_rst_i` | vào | 1 | Watchdog bite (mức) | CLK-SYS | Yêu cầu reset | 0 | Lấy mẫu ở sườn lên | Mọi cấu hình |
| `ndmreset_i` | vào | 1 | Debugger yêu cầu reset (mức) | CLK-SYS | Yêu cầu reset | 0 | Lấy mẫu ở sườn lên | Mọi cấu hình |
| `pll_locked_i` | vào | 1 | PLL đã khóa | Không đồng bộ | Trạng thái | 0 | Qua 2 FF | Mọi cấu hình |
| `boot_sel_i` | vào | 1 | `SW[17]`: 1 = UART bootloader | Không đồng bộ | Trạng thái | 0 | Qua 2 FF | Mọi cấu hình |
| `rst_sys_no` | ra | 1 | Reset hệ thống, tích cực mức thấp, nhả đồng bộ | CLK-SYS | Reset | 0 | Thanh ghi (đầu ra `sync2_q`), không qua logic | Mọi cấu hình |
| `rst_cpu_no` | ra | 1 | Reset riêng của CPU, tích cực mức thấp: `rst_sys_no & ~CPU_CTRL.hold` (D87) | CLK-SYS | Reset | 0 | AND tổ hợp của hai tín hiệu đồng bộ `clk_i` | Mọi cấu hình |

## Hành vi giao thức

APB theo mục "Hành vi truy cập bus". Các nguồn reset là mức: một xung rộng đúng một chu kỳ clock (được lấy mẫu một lần) đủ để kích; giữ cao nhiều chu kỳ thì kéo dài reset. Nguồn **PHẢI** do thanh ghi cùng `clk_i` lái (ASM-003): `sysctrl` không lọc nhiễu, nhiễu nằm giữa hai sườn lên bị bỏ qua vì chỉ lấy mẫu ở sườn lên.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| Không áp dụng: `sysctrl` không có ngắt (D52). Firmware phát hiện reset bằng `RESET_CAUSE` sau khởi động | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| `rst_por_ni` | Bên tích hợp (chip top) PHẢI tạo `rst_por_ni` từ `KEY[0]` và `pll_locked`, đặt bất đồng bộ và **nhả đồng bộ với `clk_i`** (ASM-002) | Đã chốt (D70); thực hiện ở bước ghép SoC |
| Mọi khối | PHẢI dùng `rst_sys_no` (không dùng `rst_por_ni`) làm reset, trừ SYSCTRL | Đã chốt |
| `rst_sys_no` | Mức thấp tối thiểu `ResetCycles + 2` clock: khối nào cần reset dài hơn thì tự kéo dài | Đã chốt |
| `wdt_rst_i` | TIMER PHẢI hạ `wdt_rst_o` khi chính nó bị reset bởi `rst_sys_no`, nếu không hệ thống giữ reset mãi (nguồn là mức, D69) | Đã chốt; kiểm ở bước ghép SoC |
| `ndmreset_i` | SYSDBG PHẢI hạ `ndmreset_o` tự động khi hết yêu cầu; spec §8.1 quy định `ndmreset` reset toàn SoC trừ miền debug, nên SYSDBG PHẢI không dùng `rst_sys_no` cho miền debug | Đã chốt; kiểm ở bước ghép SoC |
| `boot_sel_i` | Firmware NÊN đọc `BOOT_MODE` sớm ở lần boot: thanh ghi phản ánh giá trị hiện tại của chân, không chốt lúc reset (D70) | Đã chốt |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 | Duy nhất | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| CDC-001 | PLL → CLK-SYS | `pll_locked_i` | 2 FF (`pll_sync_q`) | TEST-SYSCTRL8; mô phỏng mức RTL không mô hình metastability, chỉ kiểm độ trễ 2 cạnh |
| CDC-002 | `SW[17]` → CLK-SYS | `boot_sel_i` | 2 FF (`boot_sync_q`) | TEST-SYSCTRL8 |
| CDC-003 | Chip top → CLK-SYS | `rst_por_ni` (nhả) | Không có trong IP: chip top bảo đảm nhả đồng bộ (ASM-002) | Không kiểm trong IP |
| CDC-004 | CLK-SYS → CLK-SYS | `wdt_rst_i`, `ndmreset_i` | Không cần: cùng miền clock (ASM-003) | – |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-POR | `rst_por_ni` | Tích cực mức thấp | Bất đồng bộ đặt; nhả đồng bộ do chip top (ASM-002) | Toàn IP (mọi flop), kể cả khối thanh ghi (cổng `rst_ni` của reggen nối với `rst_por_ni`) | Chip top | `RESET_CAUSE` = `0x1`; scratch = 0; đồng bộ boot/pll = 0; bộ đếm = `ResetCycles`; `sync1` = `sync2` = 0 |
| RST-SYS | `rst_sys_no` (đầu ra) | Tích cực mức thấp | Hạ đồng bộ một cạnh sau nguồn (bất đồng bộ nếu do `rst_por_ni`); nhả đồng bộ qua 2 FF | Toàn SoC trừ `sysctrl` | `ResetCycles + 2` clock sau nguồn cuối | – |

Trình tự khởi động nguội: `rst_por_ni` cao → bộ đếm đếm lùi từ `ResetCycles` → `rst_sys_no` lên sau `ResetCycles + 2` mẫu → Ibex chạy → firmware đọc `RESET_CAUSE` (= `por`).

## Power intent

Không áp dụng: một miền nguồn, không có power gating.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `SocTarget` | Mục tiêu hiện thực, đọc ở `TARGET.target` | 0 | 0 (FPGA), 1 (ASIC) | – | – | Chỉ đổi giá trị thanh ghi |
| `ResetCycles` | Số clock giữ bộ đếm trước bộ đồng bộ nhả | 16 | 2…255 | clock | – | Độ dài reset = `ResetCycles + 2`; độ rộng bộ đếm; `TARGET.reset_cycles` |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| Bộ đếm reset `cnt_q` | `⌈log2(ResetCycles+1)⌉` (≤ 8) | Không dấu, đếm lùi về 0 | – | Dừng ở 0 |
| `SOFT_RESET.key` | 8 | `0xA5` kích; khác bị bỏ qua | Ghi 32 bit: chỉ `[7:0]` được so | – |
| `RESET_CAUSE` | 4 (bit 0 por, 1 wdt, 2 sw, 3 dm) | Mặt nạ bit | Bit `[31:4]` đọc 0 | – |
| `TARGET.reset_cycles` | 8 | `ResetCycles` | – | `ResetCycles` ≤ 255 |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Bộ điều khiển reset không có FSM tường minh; trạng thái là (`cnt_q`, `sync1_q`, `sync2_q`):

| Trạng thái | Điều kiện | `rst_sys_no` | Chuyển tiếp ở cạnh `clk_i` kế |
|---|---|---|---|
| HOLD-POR | `rst_por_ni` = 0 | 0 | Giữ (đặt bất đồng bộ: cnt = `ResetCycles`, sync = 0) |
| COUNT | `cnt_q` ≠ 0, sync = 00 | 0 | `rst_req` ? nạp lại : `cnt_q − 1` |
| RELEASE1 | `cnt_q` = 0, `sync1` = 0 | 0 | `rst_req` ? nạp lại, → COUNT : `sync1` ← 1 |
| RELEASE2 | `sync1` = 1, `sync2` = 0 | 0 | `rst_req` ? nạp lại, → COUNT : `sync2` ← 1 |
| RUN | `sync2` = 1 | 1 | `rst_req` ? nạp lại, `sync1` ← 0, `sync2` ← 0 : giữ |

Ba ngoại lệ đáng ghi: (a) `rst_req` ghi đè mọi chuyển tiếp, kể cả RELEASE2 → RUN (không glitch); (b) trong COUNT, `rst_req` nạp lại `ResetCycles` nên thời gian giữ tính từ nguồn cuối; (c) `rst_req` đến lúc RUN hạ `rst_sys_no` ở cạnh đó.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Xung `wdt_rst_i` 1 clock, lấy mẫu ở cạnh `k` | Đặt cause `wdt`; nạp bộ đếm; `rst_sys_no` hạ | `rst_sys_no` thấp `ResetCycles + 2` mẫu rồi lên | Hạ sau cạnh `k`; lên sau cạnh `k + ResetCycles + 2` |
| OP-002 | Xung `ndmreset_i` | Như OP-001, cause `dm` | Như trên | Như trên |
| OP-003 | Ghi `0xA5` vào `SOFT_RESET` (access ở cạnh `A`) | `qe` lên sau `A`; ở cạnh `A + 1` thấy `sw_rst_req`: cause `sw`, nạp bộ đếm | Như OP-001 với `k = A + 1` | Hạ sau cạnh `A + 1` |
| OP-004 | Ghi khóa khác `0xA5` (kể cả ghi một phần là lỗi bus) | Không có tác dụng | Không reset, không đổi cause | – |
| OP-005 | Nguồn thứ hai đến lúc đang giữ/nhả | Nạp lại bộ đếm, xóa đồng bộ; cause cộng dồn | Một đoạn thấp dài `d + ResetCycles + 2` nếu `d ≤ ResetCycles + 2` | Xem REQ-RST-003 |
| OP-006 | `rst_por_ni` xuống thấp | Mọi flop về giá trị reset bất đồng bộ | `rst_sys_no` = 0 ngay | 0 cycle |
| OP-007 | Ghi w1c vào `RESET_CAUSE` | Bit có giá trị 1 trong dữ liệu bị xóa; set của phần cứng cùng cycle thắng | Bit xóa | Hiệu lực sau cạnh access |

## Hành vi theo cycle

Ký hiệu `Ek` là sườn lên thứ `k` của `clk_i`; `N` = `ResetCycles`. Mẫu `Fk` là mẫu ở sườn xuống ngay sau `Ek`.

| Mã waveform | Chức năng / thao tác | Kịch bản (thành công / lỗi / biên) | Tín hiệu | Mô tả theo cycle |
|---|---|---|---|---|
| WF-001 | OP-001 | Xung nguồn 1 clock lúc đang chạy | `wdt_rst_i`, `cnt_q`, `sync1_q`, `sync2_q`, `rst_sys_no` | Nguồn lên sau `E(k−1)`, được lấy mẫu ở `Ek`; sau `Ek`: `cnt` = `N`, sync = 00, `rst_sys_no` = 0. Sau `E(k+N)`: `cnt` = 0. Sau `E(k+N+1)`: `sync1` = 1. Sau `E(k+N+2)`: `sync2` = 1, `rst_sys_no` = 1. Mẫu thấp: `Fk … F(k+N+1)` = `N + 2` mẫu |
| WF-002 | OP-005 | Nguồn thứ hai sau `d` clock, `d ≤ N + 2` | như trên | Lấy mẫu ở `Ek` và `E(k+d)`; nạp lại ở `E(k+d)` (kể cả khi `sync1` = 1, hoặc `E(k+N+2)` đúng lúc `sync2` sắp lên: `sync2` giữ 0). Một đoạn thấp `d + N + 2` mẫu |
| WF-003 | OP-005 | `d = N + 3` | như trên | `sync2` đã lên sau `E(k+N+2)`: có đúng một mẫu cao `F(k+N+2)`, rồi hạ lại ở `E(k+N+3)`: hai đoạn thấp, mỗi đoạn `N + 2` |
| WF-004 | OP-006 | Nhả reset nguồn | `rst_por_ni`, `rst_sys_no` | `rst_por_ni` lên ngay sau `E(p−1)`; mẫu `F(p−1)` đã có `por` cao nhưng `rst_sys_no` = 0; `cnt` giảm từ `E(p)`; `sync1` lên ở `E(p+N)`, `sync2` ở `E(p+N+1)`. Mẫu thấp: `F(p−1) … F(p+N)` = `N + 2` |

Không dùng WaveDrom ở bản này (TBD-003); bảng cycle ở trên là bản đầy đủ và được TEST-SYSCTRL2, 3, 9 kiểm bằng phép đo độc lập.

## Phân xử, đệm và thông lượng

Không áp dụng: không có hàng đợi hay phân xử. Nhiều nguồn cùng lúc được OR lại (mức), cause cộng dồn. Truy cập APB 0 wait state; bus dùng được khi `rst_sys_no` đang thấp (REQ-RST-005).

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| Không áp dụng: chỉ có flop (cause, key, scratch 2 × 32, bộ đếm, đồng bộ) | | | | | | | | |

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Nguồn duy nhất: `rtl/sysctrl/sysctrl_regs.yml` (D25), sinh `rtl/sysctrl/sysctrl_reg_pkg.sv`, `rtl/sysctrl/sysctrl_reg_top.sv` (APB4 completer), `sw/include/sysctrl_regs.h` và bảng dưới đây bằng `util/reggen`. Base `0x4000_6000`, cửa sổ 4 KB (khối giải mã 8 bit địa chỉ thấp, bit cao hơn do crossbar giải mã).

<!-- BEGIN GENERATED: regs -->
*Bảng sinh tự động từ `rtl/sysctrl/sysctrl_regs.yml` bởi `util/reggen/reggen.py` — không sửa tay.*

| Offset | Thanh ghi | Mô tả |
|---|---|---|
| `0x000` | `ID` | Mã nhận dạng 0x5359_5343 ("SYSC") |
| `0x004` | `VERSION` | Phiên bản IP (khớp version trong manifest) |
| `0x008` | `TARGET` | Mục tiêu hiện thực (tham số SocTarget), bit tính năng và ResetCycles |
| `0x00c` | `CLK_STATUS` | Trạng thái clock |
| `0x010` | `BOOT_MODE` | Chế độ boot |
| `0x014` | `RESET_CAUSE` | Nguyên nhân reset (w1c, có thể nhiều bit); phần cứng đặt bit, firmware ghi 1 để xóa |
| `0x018` | `SOFT_RESET` | Reset mềm: chỉ ghi đúng khóa 0xA5 vào KEY mới kích reset hệ thống; khóa sai bị bỏ qua (không lỗi) |
| `0x020` | `SCRATCH0` | Thanh ghi nháp 0, giữ giá trị qua reset hệ thống, mất sau reset nguồn |
| `0x024` | `SCRATCH1` | Thanh ghi nháp 1, giữ giá trị qua reset hệ thống, mất sau reset nguồn |
| `0x028` | `CPU_CTRL` | Giữ CPU ở reset (D87): dùng khi nạp SRAM qua JTAG; nằm ở miền rst_por nên sống qua reset hệ thống |

| Thanh ghi | Field | Bit | Quyền | Reset | Mô tả |
|---|---|---|---|---|---|
| `ID` | `id` | 31:0 | RO | `0x0` | hằng số do phần cứng cấp |
| `VERSION` | `major` | 23:16 | RO | `0x0` | số chính |
| `VERSION` | `minor` | 15:8 | RO | `0x0` | số phụ |
| `VERSION` | `patch` | 7:0 | RO | `0x0` | số vá |
| `TARGET` | `reset_cycles` | 23:16 | RO | `0x0` | ResetCycles: số clock giữ reset tối thiểu trước bộ đồng bộ nhả |
| `TARGET` | `has_pll_sts` | 11 | RO | `0x0` | có CLK_STATUS từ pll_locked_i (luôn 1) |
| `TARGET` | `has_boot_sel` | 10 | RO | `0x0` | có BOOT_MODE từ chân boot_sel_i (luôn 1) |
| `TARGET` | `has_soft_rst` | 9 | RO | `0x0` | có SOFT_RESET (luôn 1) |
| `TARGET` | `has_cause` | 8 | RO | `0x0` | có RESET_CAUSE (luôn 1) |
| `TARGET` | `target` | 0 | RO | `0x0` | SocTarget: 0 = FPGA, 1 = ASIC |
| `CLK_STATUS` | `pll_locked` | 0 | RO | `0x0` | pll_locked_i qua bộ đồng bộ 2 FF (1 = PLL đã khóa) |
| `BOOT_MODE` | `boot_sel` | 0 | RO | `0x0` | boot_sel_i (SW[0]) qua bộ đồng bộ 2 FF, giá trị hiện tại của chân: 1 = UART bootloader |
| `RESET_CAUSE` | `dm` | 3 | W1C | `0x0` | ndmreset_i (debugger) |
| `RESET_CAUSE` | `sw` | 2 | W1C | `0x0` | reset mềm (SOFT_RESET với khóa 0xA5) |
| `RESET_CAUSE` | `wdt` | 1 | W1C | `0x0` | wdt_rst_i (watchdog bite) |
| `RESET_CAUSE` | `por` | 0 | W1C | `0x1` | reset nguồn (rst_por_ni); bằng 1 sau reset nguồn |
| `SOFT_RESET` | `key` | 7:0 | WO | `0x0` | ghi 0xA5 = kích reset mềm; giá trị khác bị bỏ qua; đọc ra 0 |
| `SCRATCH0` | `data` | 31:0 | RW | `0x0` | dữ liệu tùy ý của firmware |
| `SCRATCH1` | `data` | 31:0 | RW | `0x0` | dữ liệu tùy ý của firmware |
| `CPU_CTRL` | `hold` | 0 | RW | `0x0` | 1 = rst_cpu_no = 0 dù reset hệ thống đã nhả; 0 = rst_cpu_no theo rst_sys_no; xóa về 0 sau reset nguồn |
<!-- END GENERATED: regs -->

## Trình tự lập trình

1. **Khởi động:** đọc `ID` (kiểm tra `0x5359_5343`), `TARGET`, `BOOT_MODE`; đọc `RESET_CAUSE` rồi ghi lại đúng giá trị đó để xóa; `bit 0` (por) = 1 là khởi động nguội.
2. **Đợi PLL:** thăm dò `CLK_STATUS.pll_locked` = 1 trước khi tăng tần số hay bật khối cần clock nhanh.
3. **Tự khởi động lại:** ghi `0xA5` vào `SOFT_RESET`; reset bắt đầu một clock sau cạnh access của lệnh ghi và kéo dài `ResetCycles + 2` clock; mã sau lệnh ghi có thể vẫn chạy thêm vài lệnh trước khi Ibex bị reset, nên đặt vòng lặp chờ ngay sau.
4. **Truyền dữ liệu qua reset:** ghi `SCRATCH0/1` trước khi reset hệ thống; đọc lại sau khởi động. Cause `por` = 1 nghĩa là scratch đã bị xóa.
5. **Chẩn đoán:** `RESET_CAUSE` có thể nhiều bit; ví dụ `0x6` = watchdog và reset mềm cùng lúc.

## Kết nối thanh ghi với thiết kế

| Trường | Tín hiệu | Ghi chú |
|---|---|---|
| `RESET_CAUSE.por/wdt/sw/dm` | đặt bởi `hw2reg.reset_cause_*_set` ← (0, `wdt_rst_i`, `sw_rst_req`, `ndmreset_i`) | `por` không có nguồn đặt: reset nguồn của thanh ghi = 1 |
| `SOFT_RESET.key` / `_qe` | `reg2hw.soft_reset_key`, `_qe` → `sw_rst_req` → `rst_req` | Chỉ `qe` kèm khóa đúng mới kích (giá trị lưu `0xA5` không tái kích) |
| `CLK_STATUS.pll_locked` | `pll_sync_q[1]` | 2 FF |
| `BOOT_MODE.boot_sel` | `boot_sync_q[1]` | 2 FF |
| `ID`, `VERSION`, `TARGET` | hằng và tham số trong `sysctrl.sv` | `VERSION` phải khớp manifest |
| `SCRATCH0/1.data` | không nối vào đâu | Chỉ firmware dùng |

## Hành vi truy cập bus

0 wait state (`PREADY` = 1). `PSLVERR` = 1 khi địa chỉ không có thanh ghi (ví dụ `0x1C`, `0x28`), hoặc ghi với `PSTRB` khác `4'b1111`; giao dịch lỗi không đổi thanh ghi, đọc ra 0. Ghi vào thanh ghi `ro` bị bỏ qua, không lỗi. Ghi `SOFT_RESET` với khóa sai bị bỏ qua, không lỗi. Địa chỉ chỉ giải mã 8 bit thấp: bit cao hơn do crossbar quyết định.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | Truy cập địa chỉ không có thanh ghi | `PSLVERR` = 1, đọc ra 0, không đổi trạng thái | Không | Không cần | – |
| ERR-002 | Ghi với `PSTRB` ≠ `4'b1111` | `PSLVERR` = 1, không ghi (kể cả `SOFT_RESET`) | Không | Không cần | – |
| ERR-003 | Ghi `SOFT_RESET` khóa sai | Bị bỏ qua, không lỗi bus, không đặt cause | Không | Không cần | – |
| ERR-004 | Tham số ngoài dải (`SocTarget` > 1, `ResetCycles` ∉ [2, 255]) | `$error` lúc elaboration | Không | Sửa tham số | – |

# Hiệu năng, công suất và diện tích

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Độ dài reset | `ResetCycles + 2` = 18 clock = 360 ns @ 50 MHz | Cấu hình mặc định | cocotb, phép đo độc lập (TEST-SYSCTRL3) | 18 mẫu (xem `results/sim/sysctrl/summary.csv`) | Cứng |
| PPA-002 | LE / Fmax (FPGA) | Fmax ≥ 50 MHz (D27); LE nhỏ (khối thanh ghi + vài chục FF) | EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), Slow 85C | Quartus (phiên chính) | 152 LE, 89 FF, 264,90 MHz — đạt (`results/syn_fpga/ip_summary.csv`, cấu hình `sysctrl`) | Mục tiêu |

Đường tổ hợp dài nhất dự kiến: giải mã địa chỉ APB → `prdata` và `qe & (key == 0xA5)` → `rst_req` → bộ đếm; vài LUT, không phải điểm nghẽn Fmax.

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=sysctrl` sạch: Verilator `-Wall` (waiver trong `lint/sysctrl.vlt`, mỗi dòng có lý do), Icarus elaborate, Verible (luật lowRISC), định dạng. Top dùng Emacs AUTO (`util/vauto.sh`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `sysctrl` | Top: hằng, bộ đồng bộ, gộp yêu cầu, nối `hw2reg` | – | CLK-SYS / RST-POR | Cổng của IP |
| `sysctrl_reg_top` (sinh) | Thanh ghi APB | `sysctrl.u_reg_top` | CLK-SYS / RST-POR (`rst_ni` = `rst_por_ni`) | `apb_req_t/apb_rsp_t`, `reg2hw`, `hw2reg` |
| `sysctrl_reg_pkg` (sinh) | Kiểu `reg2hw`, `hw2reg`, offset | package | – | – |
| `sysctrl_rstctrl` | Bộ đếm, đồng bộ nhả | `sysctrl.u_rstctrl` | CLK-SYS / RST-POR | `rst_req_i` → `rst_sys_no` |

## Giả định tổng hợp

Không latch, reset bất đồng bộ đặt (`negedge rst_por_ni`), không primitive riêng của vendor; `$error` trong generate để chặn tham số sai. Bộ đồng bộ 2 FF nên được gắn thuộc tính tổng hợp chống tối ưu/chống nhân bản khi sang ASIC (TBD-004).

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Kiểm chứng bằng hai lớp độc lập (xem mục sau): scoreboard so từng cycle với mô hình Python, và các phép đo độ dài reset theo công thức ghi cứng của SPEC. Test viết theo nhóm nhỏ (quy tắc 12); cấu hình `n16` (mặc định), `n2` (nhỏ nhất, ASIC), `n255` (lớn nhất). Chạy `make sim IP=sysctrl SUITE=smoke|regress|full`.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-SYSCTRL1 `test_reset_values_and_id` | REQ-FUNC-001, REQ-IF-001 | Đọc mọi thanh ghi sau reset; ghi vào ro; địa chỉ lỗ trống; ghi một phần (kể cả `SOFT_RESET`) | Giá trị reset đúng, `PSLVERR` đúng chỗ, không reset | Có định hướng | CFG-FPGA/MIN/MAX |
| TEST-SYSCTRL2 `test_por_hold_and_release` | REQ-RST-001, 002, 005 | `rst_por_ni` thấp 1 và 4 clock; nhiễu por ngắn giữa hai sườn; đo thấp sau nhả | Thấp ngay; thấp đúng `hold + ResetCycles + 2`; nhiễu por xóa cause/scratch | Có định hướng | Cả ba |
| TEST-SYSCTRL3 `test_wdt_reset`, `test_ndmreset`, `test_soft_reset_key` (phần nguồn) | REQ-FUNC-003, REQ-RST-002, 003 | Xung 1 và 5 clock trên `wdt_rst_i`, 1 và 3 clock trên `ndmreset_i`; ghi khóa đúng | Cause đúng bit; thấp đúng `k − 1 + ResetCycles + 2`; hạ sau đúng một cạnh | Có định hướng, đo độc lập | Cả ba |
| TEST-SYSCTRL4 `test_soft_reset_key` | REQ-FUNC-004 | 10 khóa sai (`0x00, 0xA4, 0xA1, 0x05, 0xB5, 0xE5, 0x5A, 0xFF, 0x100, 0xFFFFFF00`); khóa đúng; `0x1A5` | Khóa sai: không reset, cause = 0; đúng: một đoạn reset `ResetCycles + 2`, cause `sw`; đọc `SOFT_RESET` = 0 | Có định hướng | Cả ba |
| TEST-SYSCTRL5 `test_multi_cause` | REQ-FUNC-003, REQ-RST-005 | wdt và ndm cùng cycle; wdt rồi ndm rồi sw lệch pha; ghi bus khi đang reset | Cause cộng dồn đúng bit, một đoạn reset | Có định hướng | Cả ba |
| TEST-SYSCTRL6 `test_cause_w1c` | REQ-FUNC-003 | Ghi 0, ghi bit chưa đặt, xóa lần lượt từng bit, xóa `por`; set cùng cycle xóa | Ghi 0 không đổi; xóa đúng bit; set thắng xóa | Có định hướng | Cả ba |
| TEST-SYSCTRL7 `test_scratch_retention` | REQ-FUNC-005, REQ-RST-005 | Ghi scratch; reset wdt, dm, sw; rồi reset nguồn | Còn nguyên sau reset hệ thống; 0 sau reset nguồn; cause = `por` | Có định hướng | Cả ba |
| TEST-SYSCTRL8 `test_boot_pll_sync` | REQ-FUNC-002 | Đổi chân sau `E` rồi đọc ngay và đọc sau; đổi ngẫu nhiên mỗi cycle | Chưa thấy sau 1 cạnh, thấy sau 2 cạnh; khớp mô hình | Có định hướng + ngẫu nhiên | Cả ba |
| TEST-SYSCTRL9 `test_source_during_reset`, `test_source_held_and_por_in_reset` | REQ-RST-003, 004 | Nguồn thứ hai sau `d` ∈ {1, 2, 3, N/2, N−1, N, N+1, N+2, N+3, N+4} (mọi `d` ≤ N + 5 nếu N ≤ 6); hai chiều wdt/ndm; nguồn giữ cao 7 clock; por đến lúc đang giữ reset | `d + N + 2` (một đoạn) khi `d ≤ N + 2`, hai đoạn `N + 2` khi lớn hơn; không có mẫu cao thừa | Có định hướng, đo độc lập | Cả ba |
| TEST-SYSCTRL10 `test_glitch_on_sources` | REQ-RST-005 | Xung 1, 3, 8 ns giữa hai sườn trên `wdt_rst_i`, `ndmreset_i`; rồi xung 1 clock | Nhiễu: không reset, cause = 0; xung 1 clock: reset đầy đủ | Có định hướng | Cả ba |
| TEST-SYSCTRL11 `test_random_vs_model` | Mọi REQ-FUNC, REQ-RST, REQ-IF-001 | 500 truy cập APB ngẫu nhiên (thanh ghi hợp lệ, lỗ trống, ghi một phần, khóa reset mềm), nguồn ngẫu nhiên, nhiễu por 1–3 cycle, đổi chân ngoài (seed cố định `0x5C7`) | Scoreboard khớp mô hình mọi cycle | Ngẫu nhiên có seed | Cả ba |
| TEST-SYSCTRL12 `test_cpu_hold` | REQ-CPU-001 | `hold` = 1 hạ `rst_cpu_no` không đụng `rst_sys_no`; reset mềm: `hold` sống qua, `rst_cpu_no` vẫn thấp sau khi `rst_sys_no` nhả; `hold` = 0 nhả CPU; reset nguồn xóa `hold` | Đúng giá trị từng bước | Có định hướng | n16 |

Lưu ý: scoreboard lấy mẫu ở sườn xuống nên mọi kích thích đổi ngay sau sườn lên (quy ước lái); nhiễu vắt qua sườn lên không dùng được với mô hình.

## Mô hình tham chiếu và vector chính thức

Không có chuẩn hay vector chính thức cho bộ điều khiển reset (rule 6: ghi rõ). Mô hình `Model` trong `dv/sysctrl/test_sysctrl.py` được viết độc lập với RTL, từ tài liệu này: nó mô hình hóa theo cycle bộ đếm, hai FF đồng bộ nhả, `RESET_CAUSE`, `SOFT_RESET` (qe, khóa), `SCRATCH`, hai bộ đồng bộ 2 FF và giải mã APB (lỗi địa chỉ, `PSTRB`). `Scoreboard` so mỗi cycle `rst_sys_no` và (ở pha access) `pready/pslverr/prdata`. Độc lập thứ hai: các phép đo độ dài reset dùng công thức ghi cứng (`ResetCycles + 2`, `d + ResetCycles + 2`), không đọc từ mô hình, để lỗi chung của mô hình và RTL không lọt. Khái niệm tham chiếu: OpenTitan `rstmgr` (REF-002).

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| SVA-001 | Assertion (chưa viết, TBD-002) | `rst_por_ni` = 0 ⇒ `rst_sys_no` = 0 | INV-001 |
| COV-001 | Coverage (chưa thu, TBD-002) | `d` quanh biên `ResetCycles + 2`, nhiều nguồn cùng lúc, por trong lúc giữ reset | REQ-RST-003 |

INV-001 hiện được kiểm bằng scoreboard (mỗi mẫu), chưa có SVA riêng.

## Mutation test

Nguồn: `dv/sysctrl/sysctrl_mutants.yml`; chạy `make mutate IP=sysctrl`. 28 mutant; mỗi mutant chạy bench `sysctrl` (cấu hình `n16`, rồi `n2`), dừng ở test FAIL đầu (D48).

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| MUT-001 (M1) | Bỏ một tầng đồng bộ nhả: nhả sớm 1 clock | Bench `sysctrl` (n16) |
| MUT-002 (M2) | Nạp `ResetCycles − 1` | n16 |
| MUT-003 (M3) | Nguồn lúc đang đếm bị bỏ qua | n16 |
| MUT-004 (M4) | Yêu cầu không xóa `sync2` | n16 |
| MUT-005 (M5) | Cause `wdt` đặt bởi `ndmreset_i` | n16 |
| MUT-006 (M6) | So khóa 4 bit thấp | n16 |
| MUT-007 (M7) | Bỏ `qe`: khóa lưu kích reset mãi | n16 |
| MUT-008 (M8) | `wdt_rst_i` không vào yêu cầu reset | n16 |
| MUT-009 (M9) | `ndmreset_i` không đặt cause `dm` | n16 |
| MUT-010 (M10) | Reset mềm không đặt cause `sw` | n16 |
| MUT-011 (M11) | Cause `por` có giá trị reset 0 | n16 |
| MUT-012 (M12) | Khối thanh ghi chạy trên `rst_sys_no` | n16 |
| MUT-013 (M13) | `boot_sel_i` chỉ 1 FF | n16 |
| MUT-014 (M14) | `CLK_STATUS` lấy tầng đồng bộ đầu | n16 |
| MUT-015 (M15) | `sync2` reset về 1 | n16 |
| MUT-016 (M16) | `TARGET.target` đảo | n16 |
| MUT-017 (M17) | `ID` sai một chữ số | n16 |
| MUT-018 (M18) | `TARGET.reset_cycles` = `ResetCycles − 1` | n16 |
| MUT-019 (M19) | Bộ đếm kẹt ở 1 | n16 |
| MUT-020 (M20) | `sync1` lên sớm (dùng `cnt_d`) | n16 |
| MUT-021 (M21) | `ndmreset_i` không vào yêu cầu reset | n16 |
| MUT-022 (M22) | Khóa sai cũng đặt cause `sw` | n16 |
| MUT-023 (M23) | `VERSION.major` = 0 | n16 |
| MUT-024 (M24) | Reset nguồn nạp bộ đếm = 0 | n16 |
| MUT-025 (M25) | `pll_locked_i` đồng bộ sai thứ tự | n16 |
| MUT-026 (M26) | `rst_cpu_no` bỏ qua `hold` (chỉ theo `rst_sys_no`) | n16 |
| MUT-027 (M27) | `rst_cpu_no` hold sai cực tính | n16 |
| MUT-028 (M28) | `rst_cpu_no` dùng OR thay vì AND | n16 |

**Mutant tương đương:** không có (mọi mutant bị bắt, không cần loại). Lần chạy đầu, M14 và M25 chỉ bị bắt ở cấu hình `n2` (bởi test ngẫu nhiên): điểm yếu của test. Đã thêm vào `test_boot_pll_sync` phép kiểm độ trễ chính xác 2 cạnh; nay cả hai bị bắt ở `n16`.

## Kết quả

Chạy ngày 2026-12-15 (v0.4) trên cây làm việc chưa commit (xem `results/sim/sysctrl/summary.csv`). Tool: Icarus Verilog 13.0, Verilator 5.054, cocotb 2.1.0.

| Lệnh | Kết quả |
|---|---|
| `make sim IP=sysctrl SUITE=full` (icarus + verilator × n16, n2, n255) | icarus/n16: 14 PASS, 0 FAIL; icarus/n2: 14 PASS, 0 FAIL; icarus/n255: 14 PASS, 0 FAIL; verilator/n16: 14 PASS, 0 FAIL; verilator/n2: 14 PASS, 0 FAIL; verilator/n255: 14 PASS, 0 FAIL |
| `make mutate IP=sysctrl` | 28/28 mutant bị bắt (25 mutant cũ đã bắt ở 2026-12-14; M26–M28 bắt ở 2026-12-15) |
| `make lint IP=sysctrl` | Verilator `-Wall`, Icarus elaborate, Verible lint + format: sạch (waiver trong `lint/sysctrl.vlt`) |
| Quartus (`fpga/de0-nano/synth_ip/run.sh sysctrl`) | 152 LE, 89 FF, 0 M9K, Fmax 264,90 MHz |

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Chưa có quyết định DFT cho SoC (D44: sau FPGA); IP chỉ gồm flop thường, không có latch hay clock gating nên scan được |
| Clock / reset khi test | `rst_por_ni` là reset gốc; khi quét, chip top phải ghi đè `rst_por_ni` (TBD-005); `rst_sys_no` là đầu ra thanh ghi |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz) | Theo SoC | Duy nhất | `.sdc` cấp SoC (chưa tạo) |

## Ngân sách timing giao tiếp

`rst_sys_no` ra từ thanh ghi, không qua logic; `wdt_rst_i`, `ndmreset_i` vào logic tổ hợp ngắn rồi tới flop; `apb_rsp_o` tổ hợp từ `apb_req_i` (giải mã địa chỉ).

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| EXC-001 | `set_false_path` | `pll_locked_i`, `boot_sel_i` | – | `pll_sync_q[0]`, `boot_sync_q[0]` | – | Mọi chế độ | Tín hiệu ngoài không đồng bộ, đã qua bộ đồng bộ 2 FF (TBD-006: viết `.sdc` ở cấp SoC) |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Bộ đồng bộ 2 FF nên đặt cạnh nhau; `rst_sys_no` NÊN đi qua mạng toàn cục (global buffer) khi fanout lớn (do chip top quyết định) |
| ASIC (SKY130, OpenLane2) | Cây reset do CTS/bộ đệm reset; bộ đồng bộ nhả (`sync1/2`) là ô chuẩn cạnh nhau; TBD-004 |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Reset mềm là điểm tấn công từ chối dịch vụ nếu mã độc ghi được vào bus; khóa 0xA5 chỉ chống ghi nhầm, không phải kiểm soát truy cập. Không có phân quyền ở đây (bus ngoại vi do CPU làm chủ) | TEST-SYSCTRL4 (khóa sai bị bỏ qua) |
| Xóa bí mật | `SCRATCH` không dành cho bí mật: nó cố ý sống qua reset hệ thống | TEST-SYSCTRL7 |
| An toàn reset | Reset không glitch, không nhả sớm hơn `ResetCycles + 2` clock, nguồn lúc đang nhả ghi đè | TEST-SYSCTRL9 |
| Treo | Nguồn giữ cao giữ SoC trong reset: TIMER, SYSDBG phải hạ nguồn khi chính chúng bị reset | Hợp đồng tích hợp |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `sysctrl.sv` (hw2reg) | TEST-SYSCTRL1; MUT-016, 017, 018, 023 | Mô phỏng | Cả ba | PASS (`results/sim/sysctrl/summary.csv`, 379960a-dirty) |
| REQ-FUNC-002 | `sysctrl.sv` (`pll_sync_q`, `boot_sync_q`) | TEST-SYSCTRL8, 11; MUT-013, 014, 025 | Mô phỏng | Cả ba | PASS (như trên) |
| REQ-FUNC-003 | `sysctrl.sv`, `sysctrl_reg_top.sv` | TEST-SYSCTRL3, 5, 6, 11; MUT-005, 009, 010, 011, 022 | Mô phỏng | Cả ba | PASS (như trên) |
| REQ-FUNC-004 | `sysctrl.sv` (`sw_rst_req`) | TEST-SYSCTRL3, 4; MUT-006, 007 | Mô phỏng | Cả ba | PASS (như trên) |
| REQ-FUNC-005 | `sysctrl.sv` (reg_top trên `rst_por_ni`) | TEST-SYSCTRL7; MUT-012 | Mô phỏng | Cả ba | PASS (như trên) |
| REQ-RST-001 | `sysctrl_rstctrl.sv` | TEST-SYSCTRL2; MUT-015 | Mô phỏng | Cả ba | PASS (như trên) |
| REQ-RST-002 | `sysctrl_rstctrl.sv` | TEST-SYSCTRL2, 3; MUT-001, 002, 019, 020, 024 | Mô phỏng, đo độc lập | Cả ba | PASS (như trên) |
| REQ-RST-003 | `sysctrl_rstctrl.sv` | TEST-SYSCTRL3, 9; MUT-003, 008, 021 | Mô phỏng, đo độc lập | Cả ba | PASS (như trên) |
| REQ-RST-004 | `sysctrl_rstctrl.sv` | TEST-SYSCTRL9; MUT-001, 004, 020 | Mô phỏng | Cả ba | PASS (như trên) |
| REQ-RST-005 | `sysctrl.sv`, `sysctrl_rstctrl.sv` | TEST-SYSCTRL5, 7, 10; MUT-012 | Mô phỏng | Cả ba | PASS (như trên) |
| REQ-IF-001 | `sysctrl_reg_top.sv` (sinh) | TEST-SYSCTRL1, 11 | Mô phỏng, scoreboard | Cả ba | PASS (như trên) |
| REQ-CFG-001 | `sysctrl_rstctrl.sv`, `sysctrl.sv` (`$error`) | Elaboration n2, n16, n255 | Elaboration | Cả ba | Ba cấu hình biên dịch được; `$error` kiểm tay bằng `iverilog -P` (`SocTarget=2`, `ResetCycles=1`, `ResetCycles=256` đều báo lỗi elaboration, 2026-12-14); chưa là test tự động |
| REQ-IMPL-001 | Toàn IP | `make lint IP=sysctrl` | Lint | – | Sạch |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Một clock `clk_sys` 50 MHz cho mọi miền (D27) | Không cần CDC cho nguồn reset | Đã xác nhận |
| ASM-002 | Giả định | `rst_por_ni` nhả đồng bộ với `clk_i` (chip top đồng bộ) | Bộ đếm và thanh ghi nối thẳng vào `rst_por_ni` | Mở; kiểm ở bước ghép SoC (D70) |
| ASM-003 | Giả định | `wdt_rst_i`, `ndmreset_i` là đầu ra thanh ghi cùng `clk_i`, không glitch; tự hạ khi nguồn bị reset | Không lọc nhiễu; nguồn giữ cao giữ reset | Mở; kiểm ở bước ghép SoC |
| DEP-001 | Phụ thuộc | `apb_pkg`, reggen (`util/reggen`) | Kiểu bus, khối thanh ghi | Đã có |
| D52 | Quyết định | SYSCTRL kèm bộ điều khiển reset, thanh ghi ở miền reset nguồn | Kiến trúc | Đã chốt |
| D69 | Quyết định | Thời gian reset `ResetCycles + 2`, nguồn mức, nạp lại bộ đếm | REQ-RST-002, 003 | Đã chốt |
| D70 | Quyết định | `rst_por_ni` nhả đồng bộ do chip top; `BOOT_MODE`/`CLK_STATUS` là giá trị hiện tại | ASM-002 | Đã chốt |
| D71 | Quyết định | Chi tiết thanh ghi: khóa 8 bit, VERSION theo manifest, bit tính năng | REQ-FUNC-001, 004 | Đã chốt |
| TBD-001 | Chưa quyết | Tổng hợp Quartus: LE, FF, Fmax | PPA-002 | Phiên chính làm một lượt cho 5 ngoại vi |
| TBD-002 | Chưa quyết | SVA và coverage chức năng | SVA-001, COV-001 | Cần quyết trước tape-out |
| TBD-003 | Chưa quyết | Waveform WaveDrom cho WF-001…004 | Tài liệu | Thấp |
| TBD-004 | Chưa quyết | Thuộc tính chống tối ưu bộ đồng bộ 2 FF (ASIC) | Giả định tổng hợp | Trước physical design |
| TBD-005 | Chưa quyết | DFT: ghi đè `rst_por_ni` khi quét | Mục DFT | Sau FPGA (D44) |
| TBD-006 | Chưa quyết | `.sdc` cấp SoC với false path của bộ đồng bộ | Timing | Bước ghép SoC |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| POR | Power-on reset, reset nguồn (`rst_por_ni`) |
| `rst_sys_no` | Reset hệ thống tích cực mức thấp cho toàn SoC, do `sysctrl` tạo |
| ndmreset | Non-debug-module reset: debugger yêu cầu reset toàn SoC trừ debug module |
| bite | Watchdog hết `WDT_BITE`: yêu cầu reset toàn SoC (`wdt_rst_o`) |
| w1c | Write-1-to-clear: ghi 1 để xóa bit |
| `qe` | Xung một cycle báo thanh ghi vừa được ghi |
| Cạnh lấy mẫu | Sườn lên của `clk_i` ở đó RTL thấy nguồn reset bằng 1 |
| Mẫu `Fk` | Giá trị `rst_sys_no` đọc ở sườn xuống ngay sau sườn lên thứ `k` |

# Tài liệu làm cơ sở cho template

1. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide (`docs/references/style_guides/lowrisc/`, commit `854db0b`).
2. Template đặc tả tham khảo của đồ án (`docs/templates/spec/`, D21).
3. Quyết định về manifest IP (D24) và mô tả thanh ghi (D25) trong `notes/decisions.md`.
