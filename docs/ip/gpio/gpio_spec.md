---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "gpio"
subtitle: "GPIO 32 vào / 32 ra: ghi đầu ra nguyên tử, ngắt theo sườn, lọc nảy nút bấm"
doc_id: "BLK-GPIO-001"
version: "0.3"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "gpio (top)"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/gpio/gpio.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo đặc tả theo template BLK: yêu cầu, giao tiếp, thanh ghi, hành vi theo cycle, kiểm chứng TEST-GPIO1…GPIO8 và 21 mutant (D50, D63, D64, D65)"
  - version: "0.2"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Đổi đường dẫn tham chiếu spec SoC từ docs/spec/soc_spec.md sang docs/spec/soc/SPEC.md (D81); không đổi nội dung kỹ thuật"
  - version: "0.3"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Vẽ lại sơ đồ khối bằng util/diagram (D82)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `gpio`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mỗi yêu cầu bắt buộc có mã `REQ-<NHÓM>-NNN` cố định và một phương pháp kiểm chứng.

**Mã định danh dùng trong tài liệu:** `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `WF` waveform · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST` test · `SVA` assertion · `COV` coverage · `MUT` mutant · `ASM` giả định · `DEP` phụ thuộc · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`gpio` là ngoại vi APB của SoC: cho CPU điều khiển đầu ra (LED của DE0-Nano) và đọc đầu vào (SW, KEY), kèm ngắt theo sườn có lọc nảy cho nút bấm (D50). Hành vi quan sát được:

- `NumOut` chân ra `gpio_out_o`, ghi nguyên tử bằng `DATA_OUT`, `OUT_SET`, `OUT_CLR`, `OUT_TGL`, đọc lại ở `DATA_OUT_RB`.
- `NumIn` chân vào `gpio_in_i` (bất đồng bộ với `clk_i`) qua đồng bộ hóa 2 FF, bộ lọc nảy bật theo từng chân, đọc ở `DATA_IN`.
- Phát hiện sườn lên/xuống theo từng chân, cờ `INTR_STATUS` (w1c), ngắt mức `irq_o` tới PLIC nguồn 2.

**Bao gồm:** các hành vi trên, khối thanh ghi APB4 (reggen), tham số `NumOut`, `NumIn`. **Không bao gồm:** chân hai chiều và `DATA_OE` (D50), ngắt theo mức, ghép pad (do `chip_de0nano`), PLIC (khối riêng, làm sau), phần mềm (driver).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + SHA-256, ngoại vi sau cầu AXI→APB, base `0x4000_1000`, cửa sổ 4 KB (giải mã 6 bit địa chỉ), PLIC nguồn 2 (`docs/system/soc_spec.md` §4.1) |
| Công nghệ / thư viện | FPGA: EP4CE22F17C6 (D7); ASIC: SKY130 sky130_fd_sc_hd (D13) |
| Chế độ hoạt động và tải | Một clock `clk_sys` 50 MHz (D27). Chân vào là nút/công tắc, thay đổi chậm; chân ra đi LED/HEX |
| Bối cảnh bảo mật / đặc quyền | Không có. Mọi thanh ghi truy cập được ở mọi mức đặc quyền (ghép SoC xử lý phân quyền) |
| Phụ thuộc bên ngoài | `apb_pkg` (kiểu `apb_req_t`, `apb_rsp_t`) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Ghi toàn bộ đầu ra (`DATA_OUT`) và đặt/xóa/đảo nguyên tử (`OUT_SET/CLR/TGL`), đọc lại (`DATA_OUT_RB`) | Bắt buộc | Luôn có | REQ-FUNC-001, REQ-FUNC-002, REQ-FUNC-003 |
| FEAT-002 | Đồng bộ đầu vào 2 FF, đọc `DATA_IN` | Bắt buộc | Luôn có | REQ-FUNC-004 |
| FEAT-003 | Ngắt theo sườn lên/xuống từng chân, `INTR_STATUS` w1c, `irq_o` mức | Bắt buộc | Luôn có | REQ-FUNC-005, REQ-FUNC-006, REQ-FUNC-007 |
| FEAT-004 | Lọc nảy theo chân, ngưỡng `FILTER_CYCLES` | Bắt buộc | Luôn có | REQ-FUNC-008, REQ-FUNC-009 |
| FEAT-005 | Tham số `NumOut`, `NumIn`, thanh ghi `CFG` | Bắt buộc | Mọi cấu hình | REQ-FUNC-010 |
| FEAT-006 | Khối thanh ghi APB4 0 wait state, lỗi bus | Bắt buộc | Luôn có | REQ-REG-001, REQ-REG-002, REQ-IF-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | Bật/tắt LED, quét HEX từ chương trình và từ ngắt cùng lúc | Ghi một bit mà không đọc-sửa-ghi | `OUT_SET`/`OUT_CLR`/`OUT_TGL` mỗi lần một giao dịch | Ngắt và chương trình chính ghi đè nhau, LED sai | REQ-FUNC-001 | D50 |
| FEAT-002 | Đọc công tắc SW (gồm `boot_sel` = SW[17], spec §10) | Chân bất đồng bộ không được làm CPU thấy trạng thái nửa vời | Hai FF đồng bộ | Metastability, đọc sai | REQ-FUNC-004 | D50, spec §8 |
| FEAT-003 | Ngắt khi nhấn nút KEY | Một ngắt cho cả nhóm chân, biết chân nào qua `INTR_STATUS` | Một cờ mỗi chân | Mất sự kiện nhấn, hoặc phải thăm dò | REQ-FUNC-005…007 | D50 |
| FEAT-004 | Chống nảy nút cơ học | Nút nảy vài ms, ngưỡng cấu hình được | `FILTER_CYCLES` ≈ 250 000 (5 ms @ 50 MHz) | Một lần nhấn thành nhiều ngắt | REQ-FUNC-008, REQ-FUNC-009 | D50, D64 |
| FEAT-005 | Dùng lại IP cho board khác | Số chân cấu hình được | `NumOut`, `NumIn` trong 1..32 | Phải sửa RTL | REQ-FUNC-010 | D50 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | AMBA APB Protocol Specification, ARM IHI 0024 Issue E; `docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf` | Giao thức APB4: PSEL, PENABLE, PREADY, PSLVERR, PSTRB | Hành vi bus của khối thanh ghi (do reggen sinh) |
| REF-002 | OpenTitan GPIO (`docs/references/opensource/opentitan_gpio/SPEC.md`, REF-OTGPIO-001) | Ý tưởng: ngắt theo sườn, lọc theo chân, ghi đầu ra không đọc-sửa-ghi | Chỉ tham khảo, **không phải chuẩn**; không chép mã |

Không có chuẩn chính thức cho GPIO ngoài giao thức APB. Hành vi chức năng do chính tài liệu này và các quyết định D50, D63, D64, D65 quy định; kiểm chứng bằng mô hình Python viết độc lập (xem mục Kiểm chứng), không bằng vector chính thức.

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (APB, REF-001) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`: D50, D63, D64, D65) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/gpio/gpio.yml` (D24).
5. Thanh ghi: nguồn duy nhất là `rtl/gpio/gpio_regs.yml` (D25). Bảng thanh ghi trong tài liệu này sinh tự động.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA APB | IHI 0024E (APB4) | Completer (subordinate) | `PSTRB` có hỗ trợ: ghi một phần byte báo `PSLVERR`; không có wait state | Ghi một phần byte bị từ chối thay vì ghi theo byte (quy ước reggen, D33); `PPROT` bỏ qua |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | `DATA_OUT` PHẢI đặt `gpio_out_o[NumOut-1:0]` bằng giá trị ghi (bit trên `NumOut` bỏ qua). `OUT_SET` PHẢI đặt lên 1, `OUT_CLR` PHẢI xóa về 0 và `OUT_TGL` PHẢI đảo đúng các bit có mặt nạ 1, giữ nguyên bit còn lại, trong một giao dịch APB duy nhất (nguyên tử, không đọc-sửa-ghi của CPU) | D50, D65 | Mọi cấu hình | Mô phỏng, TEST-GPIO2, TEST-GPIO7, MUT-006…MUT-009 |
| REQ-FUNC-002 | Giá trị đầu ra mới PHẢI hiện ở `gpio_out_o` đúng 1 cạnh clock sau cạnh ACCESS của lệnh ghi (không sớm hơn, không muộn hơn). `DATA_OUT_RB` PHẢI trả về giá trị `gpio_out_o` hiện tại; `DATA_OUT`, `OUT_SET`, `OUT_CLR`, `OUT_TGL` đọc ra 0 | D63, D65 | Mọi cấu hình | Mô phỏng, TEST-GPIO2 (đo trực tiếp độ trễ), bảng điểm theo cycle |
| REQ-FUNC-003 | Nếu nhiều xung ghi đầu ra cùng cycle (không thể xảy ra qua APB vì giao dịch tuần tự) thì thứ tự ưu tiên PHẢI là `DATA_OUT` > `OUT_SET` > `OUT_CLR` > `OUT_TGL`, mỗi cycle chỉ một lệnh có hiệu lực | D65 | Mọi cấu hình | Kiểm tra mã (không quan sát được qua APB nên không có test và không có mutant, xem Mutation test) |
| REQ-FUNC-004 | Mỗi chân vào PHẢI qua đúng 2 flop đồng bộ trước mọi logic khác. Chân đổi sau cạnh P thì `DATA_IN` (lọc tắt) thấy giá trị mới ở giao dịch đọc có cạnh ACCESS là P+3 và chưa thấy ở P+2. `DATA_IN` bit từ `NumIn` trở lên PHẢI đọc 0 | D50, D65 | Mọi cấu hình | Mô phỏng, TEST-GPIO3, MUT-010, MUT-020 |
| REQ-FUNC-005 | Với giá trị `val` của chân (sau đồng bộ/lọc) và `val_q` là `val` trễ 1 cycle: sườn lên là `val & ~val_q`, sườn xuống là `~val & val_q`. Sườn lên PHẢI đặt `INTR_STATUS[i]` chỉ khi `INTR_RISE_EN[i] = 1`; sườn xuống chỉ khi `INTR_FALL_EN[i] = 1`; hai bit độc lập theo từng chân. Cờ xuất hiện ở cạnh P+3 (không lọc) khi chân đổi sau cạnh P | D50, D65 | Mọi cấu hình | Mô phỏng, TEST-GPIO3, TEST-GPIO4, MUT-001…MUT-003, MUT-017 |
| REQ-FUNC-006 | `INTR_STATUS` PHẢI là w1c theo từng bit: ghi 1 xóa bit đó, ghi 0 không đổi. Sự kiện sườn cùng cạnh với lệnh xóa PHẢI thắng (bit còn 1). Lệnh xóa đến sau sự kiện PHẢI xóa được | D50, D65 | Mọi cấu hình | Mô phỏng, TEST-GPIO4, TEST-GPIO6, MUT-005, MUT-021 |
| REQ-FUNC-007 | `irq_o` PHẢI bằng OR rút gọn của `INTR_STATUS & INTR_EN` (chỉ các bit < `NumIn`), là tín hiệu mức tổ hợp từ thanh ghi: giữ cho tới khi xóa cờ hoặc tắt `INTR_EN`, không phụ thuộc mức hiện tại của chân | D50 | Mọi cấu hình | Mô phỏng, TEST-GPIO4, MUT-004 |
| REQ-FUNC-008 | Chân có `FILTER_EN[i] = 1` PHẢI chấp nhận giá trị mới chỉ khi `sync2` khác giá trị đã chấp nhận liên tiếp `N = FILTER_CYCLES` cycle: xung dài M cycle (đã đồng bộ) PHẢI bị loại nếu M < N và PHẢI qua nếu M ≥ N; N = 0 hoặc 1 chấp nhận ngay; giá trị trở về mức đã chấp nhận PHẢI đếm lại từ 0 (xung ngắn lặp lại không cộng dồn). Độ trễ chân → cờ PHẢI là 3 + max(N, 1) cạnh. Bộ đếm 20 bit PHẢI đếm đúng tới N = 1 048 575 | D50, D64 | Mọi cấu hình | Mô phỏng, TEST-GPIO5, MUT-011…MUT-014 |
| REQ-FUNC-009 | Chân có `FILTER_EN[i] = 0` PHẢI đi thẳng sau đồng bộ (không thêm trễ). Bật hoặc tắt lọc giữa chừng, khi chân đang ổn định, PHẢI không tạo sườn giả. `FILTER_EN` và ngưỡng có tác dụng theo từng chân độc lập | D64 | Mọi cấu hình | Mô phỏng, TEST-GPIO5, MUT-015, MUT-016 |
| REQ-FUNC-010 | `NumOut`, `NumIn` PHẢI trong 1..32. `CFG.num_out`, `CFG.num_in` PHẢI đọc đúng giá trị tham số. Bit thanh ghi ở trên dải chân PHẢI không có tác dụng (không tạo cờ, không ra chân) | D50, D65 | Cấu hình `small` (8, 5) và `n32` | Mô phỏng, TEST-GPIO1, TEST-GPIO8, MUT-019 |
| REQ-REG-001 | Mọi thanh ghi PHẢI có giá trị reset 0 (`gpio_out_o`, cờ, mặt nạ, ngưỡng). `rw` đọc lại đúng giá trị ghi (`FILTER_CYCLES` chỉ 20 bit thấp); `wo` đọc ra 0; ghi vào `ro` bị bỏ qua không lỗi | D25, D63 | Mọi cấu hình | Mô phỏng, TEST-GPIO1, MUT-018 |
| REQ-REG-002 | Truy cập tới địa chỉ không có thanh ghi (`0x34`…`0x3C`), địa chỉ lệch hàng (`PADDR[1:0] != 0`) hoặc ghi với `PSTRB != 4'b1111` PHẢI trả `PSLVERR = 1`, không đổi trạng thái, đọc ra 0 | REF-001, D33 | Mọi cấu hình | Mô phỏng, TEST-GPIO1 |
| REQ-IF-001 | Cổng APB PHẢI hoàn thành mọi giao dịch không wait state (`PREADY = 1`); giao dịch APB liên tiếp không có cycle nghỉ PHẢI được xử lý đúng | REF-001, D33 | Mọi cấu hình | Mô phỏng, TEST-GPIO7 (giao dịch liên tiếp), bảng điểm kiểm `pready` mỗi cạnh |
| REQ-RST-001 | `rst_ni` bất đồng bộ, mức thấp PHẢI đưa mọi trạng thái (đầu ra, đồng bộ, bộ lọc, `val_q`, cờ, mặt nạ) về 0 kể cả giữa chừng hoạt động | D22 | Mọi cấu hình | Mô phỏng, TEST-GPIO1, MUT-018 |
| REQ-PERF-001 | Độ trễ cố định (REQ-FUNC-002, REQ-FUNC-004, REQ-FUNC-005, REQ-FUNC-008) PHẢI đúng như đặc tả; mỗi cạnh clock PHẢI so khớp mô hình theo cycle | D65 | Mọi cấu hình | Mô phỏng, bảng điểm mọi test |
| REQ-PPA-001 | Diện tích FPGA NÊN nhỏ: ước tính < 1500 LE ở cấu hình `n32` (chủ yếu 32 × 20 FF bộ đếm lọc, D64) | D64 | `n32` | Quartus (phiên tổng hợp chung); chưa đo |
| REQ-RTL-001 | RTL PHẢI sạch Verilator `-Wall` và Verible, đặt tên theo guide (D22); top viết bằng Emacs AUTO | CLAUDE.md quy tắc 4, 5 | Mọi cấu hình | `make lint IP=gpio` |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-N32 (`n32`) | FEAT-001…006 | Không có | `NumOut = 32`, `NumIn = 32` | Cấu hình SoC (D50): LED ra, SW/KEY vào | Mô phỏng mức khối, mọi test |
| CFG-SMALL (`small`) | FEAT-001…006 | Không có | `NumOut = 8`, `NumIn = 5` | Kiểm mặt nạ theo tham số, bit ngoài dải | Mô phỏng mức khối, mọi test (TEST-GPIO8) |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `gpio_reg_top` (`u_reg_top`, sinh bởi reggen) | Giải mã APB4, thanh ghi `rw`/`wo`/`w1c`/`ro`, xung `qe` cho `wo`, lỗi bus | `apb_req_i`/`apb_rsp_o`, `reg2hw`, `hw2reg` | CLK-SYS / RST-SYS | Thanh ghi rw/wo 32 bit, `FILTER_CYCLES` 20 bit, cờ w1c 32 bit, 4 xung `qe` |
| `gpio_filter` (`u_filter`) | Đồng bộ 2 FF, lọc nảy theo chân, chọn `val` | `gpio_in_i`, `FILTER_EN`, `FILTER_CYCLES` → `val` | CLK-SYS / RST-SYS | `sync1_q`, `sync2_q`, `acc_q` (`NumIn` bit mỗi loại) + `NumIn` bộ đếm 20 bit |
| Phát hiện sườn (trong `gpio`) | `val_q`, sườn lên/xuống, mặt nạ → `hw2reg.intr_status_events_set` | `val` | CLK-SYS / RST-SYS | `in_val_q` (`NumIn` bit) |
| Đầu ra (trong `gpio`) | Áp dụng lệnh DATA_OUT/SET/CLR/TGL theo ưu tiên, `out_q` | `qe` và giá trị của `reg2hw` | CLK-SYS / RST-SYS | `out_q` (`NumOut` bit) |
| `gpio` (top) | Nối các khối, `irq_o`, `CFG` | Mọi cổng | CLK-SYS / RST-SYS | – |

## Block diagram

![IP gpio — tổng quan: thanh ghi APB4, đầu ra out_q, đường vào, ngắt (từ RTL rtl/gpio; nguồn docs/ip/gpio/gpio_block.dgm.yml)](gpio_block.svg){width=81%}

Đường vào, bộ lọc nảy, phát hiện sườn và ngắt được vẽ chi tiết ở hình sau.

![IP gpio — đường vào và ngắt: u_filter, phát hiện sườn, INTR_STATUS, irq_o (từ RTL rtl/gpio; nguồn docs/ip/gpio/gpio_in.dgm.yml)](gpio_in.svg){width=100%}

## Giao dịch và luồng dữ liệu

1. **Ghi đầu ra:** giao dịch APB ghi vào `DATA_OUT`/`OUT_SET`/`OUT_CLR`/`OUT_TGL`; `reg_top` lưu giá trị và phát xung `qe` 1 cạnh sau ACCESS; `out_q` cập nhật ở cạnh kế tiếp và đi thẳng ra `gpio_out_o` (từ flop, không có đường tổ hợp từ APB).
2. **Đầu vào:** `gpio_in_i` → `sync1_q` → `sync2_q` → (lọc, nếu bật) → `val` → `DATA_IN` (đọc, tổ hợp) và → `val_q`.
3. **Sườn và ngắt:** `val` so với `val_q` ra `rise`/`fall`; ghép với `INTR_RISE_EN`/`INTR_FALL_EN` thành `set`, đưa vào trường w1c `INTR_STATUS`; `irq_o` là OR của `INTR_STATUS & INTR_EN`.
4. **Xóa cờ:** ghi 1 vào bit của `INTR_STATUS` xóa bit đó ở cạnh ACCESS, trừ khi cùng cạnh có sự kiện mới (sự kiện thắng).

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | `gpio_out_o` chỉ đổi ngay sau cạnh clock có `qe` ở cycle trước (đầu ra là flop, không glitch từ APB) | Bảng điểm theo cycle, mọi test; kiểm tra mã |
| INV-002 | Bit `i` của `INTR_STATUS` chỉ lên 1 do sự kiện sườn đã bật của chân `i`, không bao giờ do ghi phần mềm | TEST-GPIO4, TEST-GPIO7 |
| INV-003 | Các bit từ `NumIn` trở lên của `INTR_STATUS` luôn 0 | TEST-GPIO8 (đọc `INTR_STATUS` ở `small`, bảng điểm) |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-APB | AMBA APB4 (IHI0024E), `apb_pkg::apb_req_t`/`apb_rsp_t` | Completer | Vào/ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-PINS | Chân GPIO (tùy biến) | Nguồn (ra) và đích (vào) | `gpio_in_i` vào, `gpio_out_o` ra | `gpio_in_i` bất đồng bộ | Bắt buộc | Mọi cấu hình |
| IF-IRQ | Ngắt mức | Nguồn | Ra | CLK-SYS | Bắt buộc | Mọi cấu hình |

## Danh sách cổng đầy đủ

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock hệ thống 50 MHz | CLK-SYS | Clock | – | – | Mọi cấu hình |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, mức thấp | RST-SYS | Reset | – | Bất đồng bộ | Mọi cấu hình |
| `apb_req_i` | vào | 74 (struct) | Yêu cầu APB4: `psel`, `penable`, `pwrite`, `paddr`, `pwdata`, `pstrb`, `pprot` | CLK-SYS | Dữ liệu | 0 | Lấy mẫu ở cạnh lên, pha ACCESS | Mọi cấu hình |
| `apb_rsp_o` | ra | 34 (struct) | Phản hồi APB4: `pready`, `prdata`, `pslverr` | CLK-SYS | Dữ liệu | `pready` = 1 | Tổ hợp từ `apb_req_i` và thanh ghi | Mọi cấu hình |
| `gpio_in_i` | vào | `NumIn` | Chân vào (SW, KEY) | Bất đồng bộ | Dữ liệu | – | Đồng bộ 2 FF trong IP | Mọi cấu hình |
| `gpio_out_o` | ra | `NumOut` | Chân ra (LED) | CLK-SYS | Dữ liệu (từ flop) | 0 | Đổi sau cạnh clock | Mọi cấu hình |
| `irq_o` | ra | 1 | Ngắt mức tới PLIC nguồn 2 | CLK-SYS | Ngắt | 0 | Tổ hợp từ `INTR_STATUS`, `INTR_EN` | Mọi cấu hình |

## Hành vi giao thức

APB4 chuẩn: SETUP (`psel = 1`, `penable = 0`) rồi ACCESS (`psel = 1`, `penable = 1`); khối thanh ghi chỉ lấy mẫu ở cạnh clock cuối pha ACCESS, `pready = 1` luôn. Ghi hợp lệ phải có `pstrb = 4'b1111`. Đọc là tổ hợp từ trạng thái hiện tại; `DATA_IN` đọc giá trị `val` đang có trong cycle ACCESS.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `irq_o` | Mức cao | Có bit `i` với `INTR_STATUS[i] = 1` và `INTR_EN[i] = 1` | Xóa hết cờ được bật trong `INTR_EN` (ghi `INTR_STATUS`) hoặc tắt `INTR_EN` | `INTR_EN` theo từng chân; không có ưu tiên giữa các chân | Không (cùng CLK-SYS; `gpio_in_i` đã đồng bộ) | 0 |
| `INTR_STATUS[i]` | Mức cao, dính | Sườn lên (nếu `INTR_RISE_EN[i]`) hoặc sườn xuống (nếu `INTR_FALL_EN[i]`) của chân `i` sau đồng bộ/lọc | Ghi 1 vào bit `i`; sự kiện cùng cạnh thắng | Sự kiện thắng lệnh xóa | Không | 0 |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Nối PLIC | Bên tích hợp PHẢI nối `irq_o` vào nguồn PLIC số 2 (ngắt mức) | Đã chốt (spec §4.1) |
| Nối pad | Bên tích hợp PHẢI nối `gpio_in_i` tới SW/KEY và `gpio_out_o` tới LED; `gpio_in_i` không cần đồng bộ ngoài | Đã chốt |
| Bus | Bên tích hợp PHẢI giữ `pstrb = 4'b1111` cho ghi 32 bit (cầu AXI→APB) | Đã chốt |
| Mức sau reset | Chân vào đang ở mức cao ngay sau reset sẽ tạo một sườn lên nếu `INTR_RISE_EN` đã bật; vì `INTR_RISE_EN` reset về 0, phần mềm nên xóa `INTR_STATUS` sau khi cấu hình | Đã chốt (D65) |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 | Không có miền khác; `gpio_in_i` bất đồng bộ nên có CDC | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| CDC-001 | Chân ngoài → CLK-SYS | `gpio_in_i[NumIn-1:0]` | Hai flop liên tiếp `sync1_q`, `sync2_q` (REQ-FUNC-004); mỗi chân độc lập (không cần đồng bộ nhiều bit vì các chân không liên quan nhau) | TEST-GPIO3 (độ trễ); metastability không mô phỏng được ở mức RTL, kiểm tra mã |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-SYS | `rst_ni` | Mức thấp | Bất đồng bộ đặt; nhả không qua bộ đồng bộ trong IP (SYSCTRL nhả đồng bộ, D52) | Toàn IP | Đồng bộ với CLK-SYS (do SYSCTRL cấp) | Mọi flop về 0 |

## Power intent

Không áp dụng: một miền nguồn, không clock gating, không retention.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24). Tên tham số `UpperCamelCase` (D22).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `NumOut` | Số chân ra | 32 | 1..32 (kiểm: 8, 32) | chân | – | Độ rộng `gpio_out_o`, `CFG.num_out`, `DATA_OUT_RB` |
| `NumIn` | Số chân vào | 32 | 1..32 (kiểm: 5, 32) | chân | – | Độ rộng `gpio_in_i`, số bộ lọc/đếm, `CFG.num_in`, `DATA_IN`, `INTR_STATUS` |

Hằng nội bộ: `FilterCntWidth = 20` (độ rộng bộ đếm lọc và `FILTER_CYCLES`, D64). Ngoài dải 1..32 thì `$error` khi elaborate.

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| Thanh ghi dữ liệu (`DATA_OUT`, `OUT_*`, `DATA_IN`, `INTR_*`, `FILTER_EN`) | 32 bit | Bit `i` ↔ chân `i` | Ghi: lấy `[NumOut-1:0]` hoặc `[NumIn-1:0]` thấp; đọc `ro`: mở rộng 0 | Không có |
| `FILTER_CYCLES` | 20 bit | Số nguyên không dấu, 0..1 048 575 | Ghi: bit 31:20 bỏ; đọc: mở rộng 0 | Bộ đếm không tràn: đếm tối đa N−1 rồi chấp nhận |
| `CFG` | 16 bit | `num_out` 7:0, `num_in` 15:8 | Mở rộng 0 | Không có |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Không có FSM. Trạng thái mỗi chân vào gồm `acc` (giá trị đã chấp nhận) và bộ đếm `cnt` (số cycle liên tiếp `sync2` khác `acc`, trừ một).

**Quy tắc lọc nảy (REQ-FUNC-008, D64)**, mỗi chân, mỗi cạnh clock, theo giá trị thanh ghi trước cạnh:

| Điều kiện | `acc` kế tiếp | `cnt` kế tiếp |
|---|---|---|
| `FILTER_EN[i] = 0` | `sync2` | 0 |
| `FILTER_EN[i] = 1`, `sync2 != acc`, `cnt + 1 >= N` | `sync2` | 0 |
| `FILTER_EN[i] = 1`, `sync2 != acc`, `cnt + 1 < N` | giữ | `cnt + 1` |
| `FILTER_EN[i] = 1`, `sync2 == acc` | giữ | 0 |

Giá trị chân đưa vào phần còn lại: `val = FILTER_EN[i] ? acc : sync2`. Hệ quả: xung M cycle (M mẫu liên tiếp ở `sync2`) qua khi M ≥ max(N, 1).

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Ghi `DATA_OUT` = v | `out = v[NumOut-1:0]` | `gpio_out_o` = v | 1 cạnh sau ACCESS |
| OP-002 | Ghi `OUT_SET` = m | `out = out OR m` | Bit mặt nạ lên 1 | 1 cạnh sau ACCESS |
| OP-003 | Ghi `OUT_CLR` = m | `out = out AND NOT m` | Bit mặt nạ về 0 | 1 cạnh sau ACCESS |
| OP-004 | Ghi `OUT_TGL` = m | `out = out XOR m` | Bit mặt nạ đảo | 1 cạnh sau ACCESS |
| OP-005 | Đọc `DATA_IN` | Trả `val` của cycle ACCESS | Giá trị chân | Chân đổi sau cạnh P thấy ở ACCESS = P+3 |
| OP-006 | Sườn đã bật ở chân i | `INTR_STATUS[i] = 1` | `irq_o` lên nếu `INTR_EN[i]` | Cạnh P+3 (không lọc), P+3+max(N,1) (lọc) |
| OP-007 | Ghi `INTR_STATUS` = m | Xóa các bit m, trừ bit có sự kiện cùng cạnh | Cờ xóa | Hiệu lực ngay ở cạnh ACCESS |

## Hành vi theo cycle

Quy ước cạnh: chân đặt ngay sau cạnh `P`; giao dịch APB bắt đầu ngay sau cạnh `A` có SETUP lấy mẫu ở `A+1` và ACCESS (cạnh có hiệu lực) ở `A+2`.

| Mã waveform | Chức năng / thao tác | Kịch bản (thành công / lỗi / biên) | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-006 không lọc | Chân lên sau P: `sync1` ở P+1, `sync2` ở P+2, sườn tính ở P+3, cờ và `irq_o` sau P+3 | `gpio_in_i`, `sync1_q`, `sync2_q`, `INTR_STATUS`, `irq_o` | Sơ đồ chữ bên dưới (WaveDrom: TBD-002) |
| WF-002 | OP-007 cùng cạnh sự kiện | Chân đổi sau P, lệnh xóa bắt đầu sau P+1 (ACCESS ở P+3): cờ còn | `INTR_STATUS` | Mô tả bên dưới |

```text
cạnh:               P     P+1    P+2    P+3     P+4
gpio_in_i[0]  : ___/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾       (đặt sau cạnh P)
sync1_q[0]    : _______/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
sync2_q[0]    : _____________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
INTR_STATUS[0]: ___________________/‾‾‾‾‾‾‾‾‾‾‾‾‾   (lên sau cạnh P+3)
irq_o         : ___________________/‾‾‾‾‾‾‾‾‾‾‾‾‾   (nếu INTR_EN[0] = 1)
```

Ghi đầu ra: SETUP lấy mẫu ở `A+1`, ACCESS ở `A+2` (reggen đặt `qe_q` và `value_q`), `out_q` đổi ở `A+3`, tức `gpio_out_o` đổi 1 cạnh sau cạnh ACCESS.

## Phân xử, đệm và thông lượng

Không có phân xử hay bộ đệm. Giao dịch APB mất tối thiểu 2 cạnh clock; hai lệnh ghi đầu ra liên tiếp cách nhau tối thiểu 2 cạnh nên các xung `qe` không bao giờ trùng cycle hay liền nhau.

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| Không áp dụng: chỉ có flop (`out_q`, đồng bộ, bộ lọc, thanh ghi), không có RAM/ROM | | | | | | | | |

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

`rtl/gpio/gpio_regs.yml` (D25), sinh `rtl/gpio/gpio_reg_pkg.sv`, `rtl/gpio/gpio_reg_top.sv`, `sw/include/gpio_regs.h` và bảng dưới đây (không sửa tay). Base `0x4000_1000`. Các địa chỉ dưới là offset trong cửa sổ.

<!-- BEGIN GENERATED: regs -->
*Bảng sinh tự động từ `rtl/gpio/gpio_regs.yml` bởi `util/reggen/reggen.py` — không sửa tay.*

| Offset | Thanh ghi | Mô tả |
|---|---|---|
| `0x000` | `DATA_OUT` | Ghi toàn bộ giá trị đầu ra (đọc ra 0; đọc giá trị hiện tại ở DATA_OUT_RB) |
| `0x004` | `OUT_SET` | Đặt các bit đầu ra (nguyên tử): out |= mask |
| `0x008` | `OUT_CLR` | Xóa các bit đầu ra (nguyên tử): out &= ~mask |
| `0x00c` | `OUT_TGL` | Đảo các bit đầu ra (nguyên tử): out ^= mask |
| `0x010` | `DATA_OUT_RB` | Giá trị đầu ra hiện tại (đọc lại gpio_out_o) |
| `0x014` | `DATA_IN` | Giá trị đầu vào sau đồng bộ 2 FF và (nếu bật) lọc nảy |
| `0x018` | `INTR_RISE_EN` | Cho phép ghi nhận sườn lên của từng chân vào INTR_STATUS |
| `0x01c` | `INTR_FALL_EN` | Cho phép ghi nhận sườn xuống của từng chân vào INTR_STATUS |
| `0x020` | `INTR_STATUS` | Cờ sự kiện sườn theo từng chân (w1c); irq_o = OR rút gọn của (INTR_STATUS AND INTR_EN) |
| `0x024` | `INTR_EN` | Mặt nạ ngắt theo từng chân |
| `0x028` | `FILTER_EN` | Bật bộ lọc nảy theo từng chân vào |
| `0x02c` | `FILTER_CYCLES` | Số cycle clk_i liên tiếp một giá trị mới phải ổn định để được chấp nhận |
| `0x030` | `CFG` | Cấu hình đã elaborate |

| Thanh ghi | Field | Bit | Quyền | Reset | Mô tả |
|---|---|---|---|---|---|
| `DATA_OUT` | `value` | 31:0 | WO | `0x0` | ghi: gpio_out_o[NumOut-1:0] nhận giá trị này |
| `OUT_SET` | `mask` | 31:0 | WO | `0x0` | bit = 1: đặt bit đầu ra tương ứng lên 1; bit = 0: giữ nguyên |
| `OUT_CLR` | `mask` | 31:0 | WO | `0x0` | bit = 1: xóa bit đầu ra tương ứng về 0; bit = 0: giữ nguyên |
| `OUT_TGL` | `mask` | 31:0 | WO | `0x0` | bit = 1: đảo bit đầu ra tương ứng; bit = 0: giữ nguyên |
| `DATA_OUT_RB` | `value` | 31:0 | RO | `0x0` | gpio_out_o[NumOut-1:0], bit từ NumOut trở lên đọc ra 0 |
| `DATA_IN` | `value` | 31:0 | RO | `0x0` | gpio_in_i đã đồng bộ/lọc, bit từ NumIn trở lên đọc ra 0 |
| `INTR_RISE_EN` | `mask` | 31:0 | RW | `0x0` | bit i = 1: sườn lên của chân vào i đặt INTR_STATUS[i] |
| `INTR_FALL_EN` | `mask` | 31:0 | RW | `0x0` | bit i = 1: sườn xuống của chân vào i đặt INTR_STATUS[i] |
| `INTR_STATUS` | `events` | 31:0 | W1C | `0x0` | bit i = 1: có sườn đã bật ở chân i kể từ lần xóa; ghi 1 để xóa; sự kiện cùng cycle với lệnh xóa thì sự kiện thắng |
| `INTR_EN` | `mask` | 31:0 | RW | `0x0` | bit i = 1: INTR_STATUS[i] được đưa tới irq_o |
| `FILTER_EN` | `mask` | 31:0 | RW | `0x0` | bit i = 1: chân i đi qua bộ lọc nảy; 0: đi thẳng sau đồng bộ |
| `FILTER_CYCLES` | `cycles` | 19:0 | RW | `0x0` | N; xung ngắn hơn N cycle bị loại, từ N cycle trở lên được chấp nhận; N = 0 hoặc 1: chấp nhận ngay |
| `CFG` | `num_in` | 15:8 | RO | `0x0` | NumIn |
| `CFG` | `num_out` | 7:0 | RO | `0x0` | NumOut |
<!-- END GENERATED: regs -->

## Trình tự lập trình

1. **Khởi tạo đầu ra:** ghi `DATA_OUT` giá trị ban đầu (ví dụ tắt hết LED = 0). Sau đó chỉ dùng `OUT_SET`/`OUT_CLR`/`OUT_TGL` ở cả chương trình chính lẫn trình phục vụ ngắt.
2. **Cấu hình nút bấm:** ghi `FILTER_CYCLES` (ví dụ 250 000 cho 5 ms @ 50 MHz), `FILTER_EN` (bit của KEY), `INTR_FALL_EN` (nhấn = sườn xuống nếu KEY tích cực mức thấp), rồi ghi `INTR_STATUS` = 0xFFFF_FFFF để xóa cờ sinh ra khi cấu hình, cuối cùng ghi `INTR_EN`.
3. **Phục vụ ngắt:** đọc `INTR_STATUS`, xử lý, ghi lại đúng các bit đã xử lý vào `INTR_STATUS` (w1c). Không ghi 0xFFFF_FFFF khi chưa đọc (có thể xóa sự kiện mới). Sự kiện đến cùng cạnh với lệnh xóa không bị mất.
4. **Đọc công tắc:** đọc `DATA_IN` (chân SW có thể cần `FILTER_EN` nếu công tắc nảy).

## Kết nối thanh ghi với thiết kế

| Trường | Tín hiệu | Ghi chú |
|---|---|---|
| `DATA_OUT.value`, `OUT_SET/CLR/TGL.mask` | `reg2hw.data_out_value`, `…_qe`… → `out_d` | Mỗi lần ghi một xung `qe` |
| `DATA_OUT_RB.value` | `hw2reg.data_out_rb_value` = `out_q` | |
| `DATA_IN.value` | `hw2reg.data_in_value` = `val` | |
| `INTR_RISE_EN`, `INTR_FALL_EN` | `reg2hw.intr_rise_en_mask`, `intr_fall_en_mask` → `ev_set` | |
| `INTR_STATUS.events` | `reg2hw.intr_status_events` (giá trị), `hw2reg.intr_status_events_set` (= `ev_set`) | w1c do reggen, set thắng |
| `INTR_EN.mask` | `reg2hw.intr_en_mask` → `irq_o` | |
| `FILTER_EN.mask`, `FILTER_CYCLES.cycles` | `filter_en_i`, `cycles_i` của `u_filter` | |
| `CFG.*` | `hw2reg.cfg_num_out`, `cfg_num_in` | Hằng theo tham số |

## Hành vi truy cập bus

0 wait state (`pready = 1`). `PSLVERR = 1` cho địa chỉ không có thanh ghi, lệch hàng, hoặc ghi với `pstrb != 4'b1111`; giao dịch lỗi không đổi thanh ghi và đọc ra 0 (REQ-REG-002). Ghi vào thanh ghi `ro` bị bỏ qua, không lỗi. **Lưu ý D63:** `DATA_OUT` là thanh ghi chỉ ghi; muốn đọc đầu ra hiện tại đọc `DATA_OUT_RB`.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | Địa chỉ không có thanh ghi, lệch hàng, hoặc ghi với `pstrb != 4'b1111` | `PSLVERR = 1`, không đổi trạng thái, đọc ra 0 | Không | Không cần | Không có cờ lỗi lưu |

IP không có lỗi dữ liệu nào khác (mọi tổ hợp giá trị thanh ghi đều hợp lệ).

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA (khi đo): sv2v 0.0.13 → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 100 MHz, virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/`. Đợt này không chạy Quartus (phiên chính tổng hợp một lượt).

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | LE (FPGA) | < 1500 LE (ước tính: 32 × 20 FF đếm + 32 × 3 FF đồng bộ/cờ + thanh ghi) | `n32` | Quartus fit | Chưa đo (TBD-001) | Mục tiêu (REQ-PPA-001) |
| PPA-002 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C | Quartus STA | Chưa đo (TBD-001) | Cứng |
| PPA-003 | Độ trễ chân → `irq_o` | 3 cạnh (không lọc), 3 + max(N,1) (lọc) | – | cocotb | Đo trong TEST-GPIO3 và TEST-GPIO5 (xem Kết quả) | Cứng (REQ-PERF-001) |
| PPA-004 | Diện tích / tần số ASIC | TBD | SKY130, OpenLane2 | OpenLane2 | Chưa đo: hoãn sang physical design (D44) | – |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng. Top viết bằng Emacs AUTO (`util/vauto.sh`); waiver trong `lint/gpio.vlt` có lý do (`rd_ok` của reggen khi IP không dùng `hw_re`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `gpio` | Top: nối, đầu ra, phát hiện sườn, `irq_o` | – | CLK-SYS / RST-SYS | IF-APB, IF-PINS, IF-IRQ |
| `gpio_reg_top` | Khối thanh ghi (sinh tự động) | `u_reg_top` | CLK-SYS / RST-SYS | IF-APB, `reg2hw`/`hw2reg` |
| `gpio_filter` | Đồng bộ 2 FF và lọc nảy | `u_filter` | CLK-SYS / RST-SYS | `gpio_in_i`, thanh ghi |
| `gpio_reg_pkg` | Kiểu và hằng của khối thanh ghi (sinh tự động) | – | – | – |

## Giả định tổng hợp

Không latch, reset bất đồng bộ, không dùng primitive riêng của vendor. `$error` trong `generate` kiểm tham số khi elaborate. Bộ lọc: một bộ đếm 20 bit mỗi chân, tổng hợp thành flop thường; so sánh `cnt + 1 >= N` 21 bit.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Hai lớp (xem docstring `dv/gpio/test_gpio.py`): (1) bảng điểm theo cycle so `gpio_out_o`, `irq_o`, `prdata`, `pslverr` với mô hình Python độc lập ở **mỗi cạnh clock**; (2) khẳng định trực tiếp bằng giá trị lấy từ đặc tả. Chạy ở hai cấu hình `n32` và `small` (TEST-GPIO8).

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-GPIO1 | REQ-REG-001, REQ-REG-002, REQ-RST-001, REQ-FUNC-010 | `test_reset_and_cfg`: reset value mọi thanh ghi, `CFG`, ghi/đọc mẫu đi bit cho `rw`, `wo` đọc 0, ghi vào `ro` bỏ qua, lỗi bus (địa chỉ, lệch hàng, `pstrb`); `test_reset_clears_state`: reset giữa chừng | Khớp đặc tả và mô hình | Có định hướng | n32, small |
| TEST-GPIO2 | REQ-FUNC-001, REQ-FUNC-002 | `test_output_ops_directed`: từng thao tác, từng bit, mặt nạ 0, bit trên `NumOut`, độ trễ đầu ra đo trực tiếp (không đổi ở cạnh ACCESS, đổi ở cạnh kế); `test_output_ops_random`: 600 lệnh ngẫu nhiên | `DATA_OUT_RB` và `gpio_out_o` bằng phép tính Python tại chỗ | Có định hướng, ngẫu nhiên | n32, small |
| TEST-GPIO3 | REQ-FUNC-004, REQ-FUNC-005, REQ-PERF-001 | `test_input_sync_latency`: độ trễ chân → `irq_o` = 3 cạnh; `DATA_IN` chưa đổi ở ACCESS P+2, đổi ở P+3; xung 1 cycle không lọc vẫn được ghi nhận | Độ trễ đúng đặc tả | Có định hướng | n32, small |
| TEST-GPIO4 | REQ-FUNC-005, REQ-FUNC-006, REQ-FUNC-007 | `test_edges_and_irq`: sườn lên/xuống/cả hai, mặt nạ từng chân, nhiều chân cùng lúc, w1c từng bit, `irq_o` theo `INTR_EN`; `test_irq_level_semantics`: mức ngắt giữ khi chân về 0 | Khớp đặc tả | Có định hướng | n32, small |
| TEST-GPIO5 | REQ-FUNC-008, REQ-FUNC-009 | `test_filter_threshold`: N ∈ {0,1,2,3,5,8}, xung M = 1…N+2 ở cả hai mức: qua khi M ≥ N; `test_filter_latency_and_large_n`: độ trễ 3 + max(N,1), N = 700 tại 699/700; `test_filter_glitch_train`: xung ngắn lặp lại không cộng dồn; `test_filter_per_bit_and_enable`: lọc theo chân, bật/tắt lọc giữa chừng không sườn giả | Qua/loại đúng ngưỡng | Có định hướng | n32, small |
| TEST-GPIO6 | REQ-FUNC-006 | `test_w1c_race`: quét độ lệch k = 0…5 cạnh giữa sự kiện và lệnh xóa, cờ có sẵn hoặc chưa; bit thứ hai đã có cờ phải bị xóa | k ≤ 1: cờ còn (sự kiện thắng); k ≥ 2: cờ xóa | Có định hướng | n32, small |
| TEST-GPIO7 | Mọi REQ-FUNC, REQ-IF-001 | `test_random_vs_model`: 8 pha APB ngẫu nhiên (thanh ghi, đọc, lỗi bus) cùng chân vào có nhiễu 3 mức, ngưỡng lọc ngẫu nhiên; `test_random_back_to_back_apb`: giao dịch liên tiếp không cycle nghỉ | Bảng điểm khớp mỗi cạnh | Ngẫu nhiên (hạt giống `GPIO_SEED`, mặc định 1) | n32, small |
| TEST-GPIO8 | REQ-FUNC-010 | Toàn bộ test trên ở cấu hình `small` (`NumOut = 8`, `NumIn = 5`): `CFG`, mặt nạ theo tham số, bit ngoài dải | Khớp đặc tả và mô hình | Cấu hình | small |

## Mô hình tham chiếu và vector chính thức

Không có chuẩn hay vector chính thức cho GPIO (REF-002 chỉ để tham khảo ý tưởng). Mô hình tham chiếu `dv/gpio/gpio_model.py` mô tả đúng bản đặc tả này theo cycle, **viết độc lập với RTL** (không dùng chung hằng hay mã với `rtl/`): đồng bộ 2 FF, lọc nảy theo chân, phát hiện sườn, w1c set-thắng, trễ lệnh ghi đầu ra, giải mã địa chỉ và lỗi bus. Vì mô hình do cùng tác giả viết nên các hành vi then chốt (độ trễ, quy tắc ngưỡng, set thắng) còn được khẳng định bằng giá trị cụ thể trong test; ngoài ra mutation test chứng minh test bắt được lỗi.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| SVA-001 | Assertion (bảng điểm cocotb, mỗi cạnh) | `gpio_out_o`, `irq_o`, `pready`, `pslverr`, `prdata` khớp mô hình | INV-001, REQ-PERF-001 |
| COV-001 | Coverage | Chưa có coverage chức năng/code tự động (TBD-003); độ bao phủ được chứng minh qua mutation | – |

## Mutation test

Nguồn: `dv/gpio/gpio_mutants.yml`; chạy `make mutate IP=gpio`. Mutant 5 và 21 sửa file sinh `gpio_reg_top.sv` (tạm thời, simflow khôi phục).

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| MUT-001 (M1) | Sườn lên và xuống đổi chỗ | TEST-GPIO3, GPIO4, GPIO7 |
| MUT-002 (M2) | Sườn xuống dùng mặt nạ `INTR_RISE_EN` | TEST-GPIO4, GPIO7 |
| MUT-003 (M3) | Sườn lên bỏ qua `INTR_RISE_EN` | TEST-GPIO4, GPIO7 |
| MUT-004 (M4) | `irq_o` dùng OR thay vì AND với `INTR_EN` | TEST-GPIO4 và hầu hết test |
| MUT-005 (M5) | Lệnh xóa w1c thắng sự kiện cùng cycle | TEST-GPIO6 |
| MUT-006 (M6) | `OUT_SET` xóa bit thay vì đặt | TEST-GPIO2 |
| MUT-007 (M7) | `OUT_CLR` thiếu phép đảo mặt nạ | TEST-GPIO2 |
| MUT-008 (M8) | `OUT_TGL` dùng OR thay vì XOR | TEST-GPIO2 |
| MUT-009 (M9) | `DATA_OUT` không xóa bit 1 → 0 (trộn với giá trị cũ) | TEST-GPIO2 |
| MUT-010 (M10) | Chỉ đồng bộ 1 FF | TEST-GPIO3 |
| MUT-011 (M11) | Bộ lọc cần N+1 cycle (`>` thay vì `>=`) | TEST-GPIO5 |
| MUT-012 (M12) | Bộ lọc chấp nhận sớm 1 cycle | TEST-GPIO5 |
| MUT-013 (M13) | Bộ đếm lọc không về 0 khi giá trị trở về (xung ngắn cộng dồn) | TEST-GPIO5 |
| MUT-014 (M14) | Bộ đếm lọc chỉ rộng 8 bit | TEST-GPIO5 (N = 700) |
| MUT-015 (M15) | Giá trị đã chấp nhận không bám theo chân khi lọc tắt | TEST-GPIO5 |
| MUT-016 (M16) | Chân tắt lọc vẫn qua giá trị đã chấp nhận (thêm trễ) | TEST-GPIO3, GPIO5 |
| MUT-017 (M17) | `val_q` kẹt ở 0 | TEST-GPIO3, GPIO4 |
| MUT-018 (M18) | Reset đầu ra về 1 | TEST-GPIO1 |
| MUT-019 (M19) | `CFG.num_out` đọc ra `NumIn` | TEST-GPIO1 ở cấu hình `small` |
| MUT-020 (M20) | `DATA_IN` đọc giá trị trễ thêm 1 cycle | TEST-GPIO3 |
| MUT-021 (M21) | Bit 31 của `INTR_STATUS` không xóa được | TEST-GPIO4, GPIO6 |

Không có mutant tương đương trong danh sách. Thứ tự ưu tiên của REQ-FUNC-003 không quan sát được qua APB (hai xung `qe` không bao giờ cùng cycle) nên không có mutant cho nó; được kiểm bằng đọc mã.

## Kết quả

Nguồn: `results/sim/gpio/summary.csv` (cây làm việc `379960a-dirty`, RTL chưa commit lúc chạy; simulator Icarus Verilog 13.0 và Verilator 5.054). Lệnh: `make sim IP=gpio SUITE=full`, `make mutate IP=gpio`, `make lint IP=gpio`.

| Suite | Simulator | Cấu hình | Kết quả |
|---|---|---|---|
| `full` | Icarus | n32, small | 14/14 PASS mỗi cấu hình |
| `full` | Verilator (`-Wall`) | n32, small | 14/14 PASS mỗi cấu hình |
| mutation | Icarus | n32 (small dự phòng) | 21/21 mutant bị bắt |
| lint | Verilator `-Wall`, Icarus, Verible, định dạng | `n32` | Sạch (1 waiver có lý do: `rd_ok` của reggen) |

Độ trễ do test khẳng định (đạt): chân → `irq_o` 3 cạnh (không lọc); 3 + max(N,1) với N = 0, 1, 4, 9 (lọc); `DATA_IN` thấy giá trị mới ở ACCESS P+3 và chưa thấy ở P+2; `gpio_out_o` đổi đúng 1 cạnh sau cạnh ACCESS; xung 699 cycle bị loại và 700 cycle qua khi N = 700; sự kiện cùng cạnh với lệnh xóa thắng.

Chưa có: SVA tách rời, coverage tự động (TBD-003), kiểm bằng formal, số LE/Fmax FPGA (TBD-001), số ASIC. Ngoài IP này: `make check` còn một lỗi ở `util/reggen/test_reggen.py::test_generated_rtl` cho `gpio_regs.yml` do bộ test reggen đòi mọi file thanh ghi có ít nhất một thanh ghi `hw_re` (`util/reggen/tb/test_reg_top.py::test_hw_re_pulse`); `gpio` không có thanh ghi `hw_re` nên đã báo lại, không sửa `util/**` trong đợt này.

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | TBD-004: chèn scan ở mức chip (OpenLane2) nếu làm; IP không có cổng DFT riêng |
| Clock / reset khi test | `rst_ni` phải điều khiển được trực tiếp ở chế độ test |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz, D27) | `derive_clock_uncertainty` | Một nhóm | `syn/gpio.sdc`: TBD-005 |

## Ngân sách timing giao tiếp

`gpio_out_o` lấy trực tiếp từ flop `out_q` (đường ra chỉ có độ trễ clock-to-q, thích hợp ra pad). `irq_o` là OR rút gọn tổ hợp từ hai thanh ghi (không có đường tổ hợp từ đầu vào). `gpio_in_i` đi vào flop `sync1_q` ngay ở biên.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| EXC-001 | `set_false_path` (đề xuất, TBD-005) | `gpio_in_i[*]` | – | `sync1_q[*]` | – | Mọi chế độ | Đầu vào bất đồng bộ, đã có đồng bộ 2 FF (CDC-001); chân ngoài không có quan hệ pha với `clk_i` |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | `gpio_in_i` nối thẳng tới chân SW/KEY; không cần ràng buộc input delay chính xác do có đồng bộ 2 FF |
| ASIC (SKY130, OpenLane2) | Chân ra có thể cần buffer pad; không có RAM; 32 × 20 FF bộ đếm lọc là phần chính của diện tích (D64) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | IP không giữ bí mật nào; quyền truy cập thanh ghi do bên tích hợp phân (không có thanh ghi khóa trong IP) | Không áp dụng |
| Xóa bí mật | Không có dữ liệu nhạy cảm | Không áp dụng |
| Độ tin cậy đầu vào | Đồng bộ 2 FF chống metastability; bộ lọc chống nhiễu cơ học | REQ-FUNC-004, REQ-FUNC-008 |

# Ma trận truy vết yêu cầu → kiểm chứng

Trạng thái lấy từ `results/sim/gpio/summary.csv` (xem mục Kết quả).

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `gpio.sv` (`out_d`) | TEST-GPIO2, GPIO7; MUT-006…009 | Mô phỏng, mutation | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-FUNC-002 | `gpio.sv`, `gpio_reg_top.sv` | TEST-GPIO2 (độ trễ đo trực tiếp), SVA-001 | Mô phỏng | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-FUNC-003 | `gpio.sv` (`out_d`) | Kiểm tra mã | Review | Mọi cấu hình | Đã review; không quan sát được (xem Mutation test) |
| REQ-FUNC-004 | `gpio_filter.sv` | TEST-GPIO3; MUT-010, MUT-020 | Mô phỏng, mutation | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-FUNC-005 | `gpio.sv` (`rise`, `fall`, `ev_set`) | TEST-GPIO3, GPIO4; MUT-001…003, MUT-017 | Mô phỏng, mutation | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-FUNC-006 | `gpio_reg_top.sv` (w1c), `gpio.sv` | TEST-GPIO4, GPIO6; MUT-005, MUT-021 | Mô phỏng, mutation | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-FUNC-007 | `gpio.sv` (`irq_o`) | TEST-GPIO4; MUT-004 | Mô phỏng, mutation | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-FUNC-008 | `gpio_filter.sv` | TEST-GPIO5; MUT-011…014 | Mô phỏng, mutation | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-FUNC-009 | `gpio_filter.sv` | TEST-GPIO5; MUT-015, MUT-016 | Mô phỏng, mutation | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-FUNC-010 | `gpio.sv`, `gpio_reg_top.sv` | TEST-GPIO1, GPIO8; MUT-019 | Mô phỏng, mutation | small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-REG-001 | `gpio_reg_top.sv` | TEST-GPIO1; MUT-018 | Mô phỏng, mutation | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-REG-002 | `gpio_reg_top.sv` | TEST-GPIO1, GPIO7 | Mô phỏng | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-IF-001 | `gpio_reg_top.sv` | TEST-GPIO7, SVA-001 | Mô phỏng | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-RST-001 | Mọi module | TEST-GPIO1; MUT-018 | Mô phỏng, mutation | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-PERF-001 | `gpio.sv`, `gpio_filter.sv` | TEST-GPIO2, GPIO3, GPIO5, SVA-001 | Mô phỏng | n32, small | PASS (full, 4 tổ hợp; mutation 21/21) |
| REQ-PPA-001 | – | – | Quartus | n32 | Chưa chạy (TBD-001) |
| REQ-RTL-001 | Toàn bộ RTL | `make lint IP=gpio` | Lint | – | Sạch (`make lint IP=gpio`) |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Nút bấm/công tắc thay đổi chậm hơn nhiều so với 50 MHz; xung ngắn không lọc (1 cycle) vẫn ghi nhận nhưng ngoài mục đích dùng | Không cần bộ lọc tắt mặc định | Đã xác nhận (D50) |
| ASM-002 | Giả định | Cầu AXI→APB giữ `pstrb = 4'b1111` cho truy cập 32 bit | Ghi bình thường không báo lỗi | Mở (kiểm khi ghép SoC) |
| DEP-001 | Phụ thuộc | `apb_pkg` (kiểu `apb_req_t`, `apb_rsp_t`) | Biên dịch | Đã chốt |
| DEP-002 | Phụ thuộc | `util/reggen` (sinh khối thanh ghi) | `make gen` | Đã chốt |
| D50 | Quyết định | GPIO 32 vào / 32 ra tách riêng, ghi nguyên tử, ngắt theo sườn, lọc nảy | Toàn IP | Đã chốt |
| D63 | Quyết định | `DATA_OUT` (wo) và `DATA_OUT_RB` (ro) tách hai thanh ghi vì reggen thiếu trường rw do phần cứng sửa | Bản đồ thanh ghi | Đã chốt |
| D64 | Quyết định | Quy tắc lọc nảy theo chân, bộ đếm 20 bit | REQ-FUNC-008, REQ-FUNC-009 | Đã chốt |
| D65 | Quyết định | Ngữ nghĩa sự kiện, ưu tiên ghi đầu ra, set thắng, độ trễ | REQ-FUNC-002…006 | Đã chốt |
| TBD-001 | Chưa quyết | LE/Fmax FPGA của `gpio` (phiên tổng hợp chung) | REQ-PPA-001, PPA-001, PPA-002 | Cần đo sau khi gộp |
| TBD-002 | Chưa quyết | Waveform WaveDrom cho WF-001, WF-002 | Tài liệu | Mở |
| TBD-003 | Chưa quyết | Coverage chức năng/code tự động | COV-001 | Mở |
| TBD-004 | Chưa quyết | DFT / scan | Chip | Mở |
| TBD-005 | Chưa quyết | File SDC của IP (`syn/gpio.sdc`) và exception EXC-001 | Timing | Mở |
| TBD-006 | Chưa quyết | Gộp `DATA_OUT` và `DATA_OUT_RB` về một thanh ghi `rw` khi reggen có trường do phần cứng sửa (`hwext`) | Bản đồ thanh ghi, driver | Đề xuất cho đợt sau (D63) |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| w1c | Write-1-to-clear: ghi 1 xóa bit, ghi 0 không đổi |
| `qe` | Xung 1 cycle báo thanh ghi `wo` vừa được ghi (reggen) |
| Đồng bộ 2 FF | Hai flop nối tiếp đưa tín hiệu bất đồng bộ vào miền clock |
| Lọc nảy (debounce) | Chỉ chấp nhận giá trị mới khi giữ ổn định đủ N cycle |
| ACCESS | Pha thứ hai của giao dịch APB (`psel` và `penable` cùng lên), cạnh clock cuối pha là cạnh có hiệu lực |

# Tài liệu làm cơ sở cho template

1. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide (`docs/references/style_guides/lowrisc/`, commit `854db0b`).
2. Template đặc tả tham khảo của đồ án (`docs/templates/spec/`, D21).
3. Quyết định về manifest IP (D24) và mô tả thanh ghi (D25) trong `notes/decisions.md`.
