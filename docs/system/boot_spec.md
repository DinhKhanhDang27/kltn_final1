---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "Hệ thống con khởi động (BootROM, bootloader, nạp ảnh)"
subtitle: "Reset vector, ROM bootloader, nạp ảnh qua UART và JTAG, ứng dụng nhúng, phân loại bộ nhớ; chung cho FPGA và ASIC"
doc_id: "BLK-BOOT-001"
version: "0.5"
date: "2026-12-22"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "bootrom + bootloader (fw/boot)"
ip_version: "chưa có"
ip_status: "draft"
manifest: "rtl/bootrom/bootrom.yml (chưa có)"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu: nội dung mục 10 (Boot và phần mềm) của spec SoC v0.4 được viết lại và mở rộng theo D59, D77, D78, D80: ROM + UART + JTAG, không dùng flash NOR; khung nạp UART header + CRC32; ứng dụng nhúng tùy chọn; bảng phân loại bộ nhớ"
  - version: "0.2"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Thay sơ đồ ký tự bằng hai hình sinh từ mã (util/diagram, D82): các khối tham gia khởi động và luồng khởi động"
  - version: "0.3"
    date: "2026-12-19"
    author: "Phạm Chí Đạt"
    change: "Có firmware: bootloader, crt0, thư viện, ứng dụng selftest, romgen, boot_tool (D102). Đóng TBD-BOOT-005, 010 (một phần). Sửa BOOT_MAGIC (thứ tự byte trên dây), thêm quy ước cài đặt giao thức, APP_CODE_GAP của ứng dụng nhúng, mã lỗi và thứ tự kiểm header. Ghi kích thước đo thật và kết quả kiểm trên máy chủ (chưa có mô phỏng SoC)"
  - version: "0.4"
    date: "2026-12-19"
    author: "Phạm Chí Đạt"
    change: "Mở rộng ứng dụng selftest: DMA MEM2STREAM sang cluster (thăm dò và bằng ngắt), ngắt (irq_software, irq_timer 64 bit, nguồn intmap), GPIO đọc lại DATA_OUT_RB; cập nhật kích thước và danh sách mục kiểm (D103)"
  - version: "0.5"
    date: "2026-12-22"
    author: "Phạm Chí Đạt"
    change: "Đường nạp JTAG có RTL và công cụ (D109): sw/pc_app/jtag_tool.py load thực hiện bước 5 qua dmi_axi; đã kiểm chứng bằng mô phỏng mức SoC (TEST-TJ2: selftest nạp qua JTAG in SELFTEST PASS); console JTAG (bộ đệm vòng jcons trong SRAM, CONSOLE=jtag) thay UART trên DE0-Nano"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho quá trình khởi động của SoC: từ reset tới lúc chạy ứng dụng, gồm BootROM, bootloader, các nguồn nạp ảnh, tương tác với SYSCTRL, UART, TIMER và cầu JTAG, và chuỗi dựng firmware.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mỗi yêu cầu bắt buộc có mã `REQ-<NHÓM>-NNN` cố định và một phương pháp kiểm chứng.

**Mã định danh dùng trong tài liệu:** `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST` test · `ASM` giả định · `DEP` phụ thuộc · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

**Trạng thái (v0.3):** đã có firmware trong `fw/` (crt0, bootloader, thư viện, ứng dụng `selftest`), `util/romgen.py` và `sw/pc_app/boot_tool.py`, dựng bằng `make fw`. Bootloader FPGA 1928 byte (ASIC 1792 byte), đạt REQ-PPA-001 (mục 13). Logic bootloader được kiểm trên **máy chủ** (bootloader C thật với mô hình thanh ghi mềm và thời gian ảo, 135 test, 18/19 mutant bị bắt; mục 15): đây **chưa** phải mô phỏng SoC. Chưa có RTL `bootrom`, chưa chạy trên Ibex, chưa chạy `selftest` trên phần cứng hay mô phỏng; mọi mục đó vẫn ghi **Chưa chạy**.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

Sau reset, Ibex phải chạy được một chương trình tin cậy mà không cần PC đang kết nối, và phải nhận được chương trình mới mỗi lần bật nguồn khi phát triển. Vì SoC không có flash (D77) và SRAM mất dữ liệu khi tắt nguồn, chương trình lấy từ ba nơi: ứng dụng nhúng trong ROM, ảnh nạp qua UART, hoặc ảnh ghi qua cầu JTAG (D80).

**Bao gồm:** reset vector và bảng vector của Ibex; nội dung và bố cục BootROM; logic chọn nguồn khởi động; giao thức nạp ảnh qua UART; đường nạp qua JTAG (giao ước với SYSCTRL và cầu JTAG); ứng dụng nhúng; bảng phân loại bộ nhớ; chuỗi dựng firmware và sinh ROM; khác biệt FPGA và ASIC.

**Không bao gồm:** hành vi bên trong UART, SYSCTRL, TIMER, cầu JTAG (thuộc SPEC của từng khối, REF-004…REF-007); firmware ứng dụng chính (khởi tạo MAC, SHA, DMA, VGA, vòng lặp xử lý kết quả: thuộc spec SoC mục 11.2 và sẽ có spec riêng khi viết); nạp từ SPI flash của ASIC (hoãn theo D44, chỉ nêu giao diện `boot_read`).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | Secure Video Provenance SoC, một thiết kế hai đích (D59); BootROM nằm ở slave S0 trên crossbar AXI |
| Công nghệ / thư viện | FPGA: ROM suy ra khối M9K, khởi tạo từ `.hex`. ASIC: ROM tổng hợp từ cùng `.hex` thành logic, 2 KB |
| Chế độ hoạt động và tải | Khởi động một lần sau mỗi reset hệ thống; UART 115200 8N1 ở `clk_sys` 50 MHz |
| Bối cảnh bảo mật / đặc quyền | Bootloader chạy tin cậy; ảnh nạp qua UART hoặc JTAG chưa được xác thực (xác thực là tùy chọn, TBD-BOOT-004) |
| Phụ thuộc bên ngoài | Ibex (`boot_addr_i`), SYSCTRL, UART0, cầu JTAG → AXI (D80), toolchain RISC-V GCC, công cụ PC `sw/pc_app/boot_tool.py` |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Reset vector và bảng vector trong ROM | Bắt buộc | Mọi | REQ-BOOT-001 |
| FEAT-002 | Đọc và in lý do reset (`RESET_CAUSE`) | Bắt buộc | Mọi | REQ-BOOT-002 |
| FEAT-003 | Chọn nguồn khởi động (JTAG, UART, ứng dụng nhúng) | Bắt buộc | Mọi | REQ-BOOT-003 |
| FEAT-004 | Nạp ảnh qua UART (header + CRC32, ACK/NAK) | Bắt buộc | Mọi | REQ-BOOT-004, REQ-BOOT-005, REQ-BOOT-006 |
| FEAT-005 | Nạp ảnh qua JTAG (giữ CPU ở reset, bàn giao bằng `SCRATCH`) | Bắt buộc | Mọi | REQ-BOOT-008 |
| FEAT-006 | Ứng dụng nhúng trong ROM chạy tại chỗ | Tùy chọn | `RomBytes` đủ chứa ứng dụng | REQ-BOOT-010 |
| FEAT-007 | Xác thực ảnh bằng SHA-256/HMAC qua cluster | Tùy chọn | Có cluster | REQ-BOOT-014 |
| FEAT-008 | Khởi động từ SPI flash (`boot_read`) | Tùy chọn | ASIC, có SPI0 | REQ-BOOT-012 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-003, FEAT-004 | Vòng lặp phát triển firmware: sửa, dựng, nạp, chạy | Nạp ảnh không cần tổng hợp lại bitstream | nạp 64 KB trong khoảng 6 giây ở 115200 baud (tính toán, mục 13) | Mỗi lần sửa phải tổng hợp lại (hàng chục phút) | REQ-BOOT-004 | D77 |
| FEAT-006 | Demo độc lập: bật nguồn là chạy, không cần PC | Ứng dụng trong ROM | – | Phải cắm PC mới chạy | REQ-BOOT-010 | D77 |
| FEAT-005 | Bring-up khi UART hỏng hoặc chip mới | Ghi bộ nhớ qua JTAG | – | Không có đường nạp thứ hai | REQ-BOOT-008 | D80 |
| FEAT-002 | Phân biệt khởi động nguồn, watchdog, reset mềm | `RESET_CAUSE` | in ra UART | Khó chẩn đoán treo | REQ-BOOT-002 | D52 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | Spec SoC `docs/system/soc_spec.md` (BLK-SOC-001) | Bản đồ địa chỉ, tín hiệu liên khối, cấu hình FPGA/ASIC | Nguồn của bản đồ địa chỉ |
| REF-002 | Ibex Reference Guide, RTL `vendor/ibex` (VND SPEC) | `boot_addr_i`, bảng vector (`mtvec`), địa chỉ reset `boot_addr_i + 0x80` | Cấu hình `small` (D26) |
| REF-003 | RISC-V Unprivileged và Privileged ISA | `mtvec`, ngoại lệ, `fence.i` sau khi nạp mã | Chưa có trong repo (TBD-SOC-001 của BLK-SOC-001) |
| REF-004 | BLK-SYSCTRL-001 (`docs/ip/sysctrl/sysctrl_spec.md`) | `BOOT_MODE`, `RESET_CAUSE`, `SCRATCH0/1`, reset hệ thống | Nguồn của các thanh ghi dùng |
| REF-005 | BLK-UART-001 (`docs/ip/uart/uart_spec.md`) | `CTRL.nco`, `STATUS`, `RDATA`, `WDATA`, FIFO 16 byte | Nguồn của các thanh ghi UART |
| REF-006 | BLK-TIMER-001 (`docs/ip/timer/timer_spec.md`) | Watchdog mặc định tắt sau reset | Bootloader không bật |
| REF-007 | BLK-SYSDBG-001 (`docs/ip/sysdbg/sysdbg_spec.md`) và D80 | Cầu JTAG → AXI | Cầu còn phải bổ sung `dmi → AXI` |
| REF-008 | IEEE 802.3 CRC-32 (đa thức `0xEDB88320`, dạng phản chiếu), trùng `zlib.crc32` của Python | CRC32 của ảnh, header, khối | Đối chiếu bằng `zlib.crc32` (không có tài liệu chuẩn riêng trong repo) |
| REF-009 | Terasic DE0-Nano User Manual v1.9 | `SW[0]`, UART (header GPIO_0, cần USB-UART ngoài), bộ nhớ trên board, EPCS64 (cấu hình) | `docs/references/manuals/` |

## Nguồn sự thật và xử lý mâu thuẫn

1. Hành vi từng khối: SPEC của khối đó (REF-004…REF-007) và chuẩn ngoài (REF-002, REF-003).
2. Quyết định đã chốt (`notes/decisions.md`) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của hệ thống con khởi động và **PHẢI** nhất quán với (1), (2) và với BLK-SOC-001; bản đồ địa chỉ thuộc BLK-SOC-001.
4. Thanh ghi: `rtl/<ip>/<ip>_regs.yml` của SYSCTRL và UART (D25); tài liệu này chỉ nêu trường nào được dùng, không khai báo lại offset hay giá trị reset.
5. Hằng số giao thức nạp ảnh (magic, mã lệnh, mã lỗi) khai báo một lần ở mục 9 và sinh vào `fw/common/boot_proto.h` và `sw/pc_app/boot_proto.py` (TBD-BOOT-005); không nhân bản bằng tay.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| RISC-V RV32IMC + Zicsr | Ibex `small` (D26) | Phần mềm bootloader | `-march=rv32imc_zicsr -mabi=ilp32` | Không có Zbb |
| AMBA AXI4 | IHI0022 Issue H.c (D31) | ROM là subordinate (chỉ đọc) | Single-beat và burst INCR | Ghi vào ROM trả `SLVERR` (TBD-BOOT-006) |

# Yêu cầu và truy vết

Nhóm: `BOOT` hành vi khởi động · `PPA` kích thước và thời gian · `SEC` bảo mật · `VER` kiểm chứng.

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-BOOT-001 | Sau reset hệ thống Ibex **PHẢI** lấy lệnh đầu tại `0x0000_0080` (`boot_addr_i = 0x0000_0000`) từ BootROM; ROM **PHẢI** chứa bảng vector ở `0x0000_0000`–`0x0000_007C` trỏ tới trình xử lý (mặc định: lặp vô hạn sau khi in mã ngoại lệ ra UART) | REF-002; D26 | Mọi cấu hình | TEST-BOOT-001 |
| REQ-BOOT-002 | Bootloader **PHẢI** đọc `RESET_CAUSE` và in ra UART trước khi xóa; chỉ xóa các cờ đã in (w1c) sau khi in xong | REF-004; D52 | Mọi cấu hình | TEST-BOOT-001 |
| REQ-BOOT-003 | Bootloader **PHẢI** chọn nguồn theo thứ tự ưu tiên: (1) `SCRATCH0 == JTAG_HANDOFF` thì nhảy tới `SCRATCH1`; (2) ở lại bộ nạp UART nếu `BOOT_MODE.boot_sel = 1`, hoặc `SCRATCH0 == STAY_LOADER`, hoặc ROM không có ứng dụng nhúng hợp lệ; (3) ngược lại chạy ứng dụng nhúng. `SCRATCH0` **PHẢI** được xóa ngay sau khi đọc để không lặp | REF-004; D77, D80 | Mọi cấu hình | TEST-BOOT-002, TEST-BOOT-003, TEST-BOOT-010 |
| REQ-BOOT-004 | Bộ nạp UART **PHẢI** cấu hình UART 115200 8N1 (`nco` = 2416 ở 50 MHz) và nhận ảnh theo giao thức mục 9.3 (header 24 byte có CRC32, các khối có CRC32, ACK/NAK từng khối, CRC32 toàn ảnh) | REF-005, REF-008 | Mọi cấu hình | TEST-BOOT-004 |
| REQ-BOOT-005 | Bootloader **PHẢI** từ chối ảnh và **PHẢI KHÔNG** nhảy khi: magic sai, CRC header sai, `length` bằng 0 hoặc vượt cửa sổ, đoạn nạp nằm ngoài cửa sổ cho phép hoặc chồng lên `BootRam`, `entry` ngoài ảnh hoặc không căn 4 byte, CRC32 toàn ảnh sai; báo mã lỗi và ở lại bộ nạp | D77 | Mọi cấu hình | TEST-BOOT-005, TEST-BOOT-006 |
| REQ-BOOT-006 | Khi một khối sai CRC hoặc sai số thứ tự, bộ nạp **PHẢI** trả NAK và nhận lại khối đó; quá 8 lần liên tiếp hoặc quá thời gian chờ 2 giây giữa hai byte thì hủy phiên và quay lại chờ header. Khi `boot_sel = 1`, bộ nạp **PHẢI KHÔNG** tự thoát sang ứng dụng vì hết thời gian | D77 | Mọi cấu hình | TEST-BOOT-007 |
| REQ-BOOT-007 | Bootloader **PHẢI KHÔNG** bật watchdog; nếu thấy `WDT_CTRL.active` thì **PHẢI** nạp lại (pet) trong mọi vòng chờ để không bị reset giữa chừng | REF-006; D51 | Mọi cấu hình | TEST-BOOT-008 |
| REQ-BOOT-008 | Nạp qua JTAG: SYSCTRL **PHẢI** có cơ chế giữ CPU ở reset do thanh ghi điều khiển (`TBD-BOOT-001`); debugger ghi ảnh vào cửa sổ nạp qua cầu JTAG → AXI, ghi `SCRATCH1 = entry` và `SCRATCH0 = JTAG_HANDOFF`, rồi thả CPU; bootloader **PHẢI** kiểm `entry` nằm trong cửa sổ cho phép trước khi nhảy | D80; REF-004, REF-007 | Mọi cấu hình | TEST-BOOT-009 |
| REQ-BOOT-009 | Ngăn xếp và dữ liệu của bootloader **PHẢI** nằm trong vùng `BootRam` (đỉnh SRAM, `BootRamBytes`); ảnh nạp **PHẢI KHÔNG** ghi đè vùng này | D59 | Mọi cấu hình | TEST-BOOT-005 |
| REQ-BOOT-010 | ROM **PHẢI** có bố cục (mục 9.4): bảng vector và bootloader ở đầu, ứng dụng nhúng (nếu có) có header riêng ở `AppOffset` và mã bắt đầu ở `AppOffset + APP_CODE_GAP` (256 byte, để bảng vector của ứng dụng căn 256 byte); ứng dụng nhúng chạy tại chỗ trong ROM, `.data` chép sang SRAM, `.bss` xóa bằng crt0 | D77 | Mọi cấu hình | TEST-BOOT-003 |
| REQ-BOOT-011 | Bootloader **NÊN** phát lệnh `fence.i` trước khi nhảy tới mã vừa nạp vào bộ nhớ | REF-003 | Mọi cấu hình | Rà soát mã |
| REQ-BOOT-012 | Với ASIC có SPI0, bootloader **CÓ THỂ** nạp ảnh từ SPI flash qua hàm đọc chung `boot_read(offset, buf, len)`; nguồn ASIC nếu chưa có SPI0 là UART | D44; BLK-SOC-001 | ASIC | Chưa làm (TBD-BOOT-003) |
| REQ-BOOT-013 | Ảnh ROM **PHẢI** sinh bằng một script duy nhất từ cùng file `.hex` cho cả ROM FPGA (khởi tạo M9K) và ROM ASIC (logic tổng hợp); sinh lại từ cùng nguồn **PHẢI** cho kết quả giống nhau từng byte | CLAUDE.md quy tắc 2; D59 | Mọi cấu hình | TEST-BOOT-011 |
| REQ-BOOT-014 | Bootloader **NÊN** có tùy chọn xác thực ảnh bằng SHA-256 (hoặc HMAC) tính qua cluster và so với giá trị trong header mở rộng; nếu bật, ảnh sai **PHẢI KHÔNG** được nhảy tới | D34 | Cấu hình có cluster | Chưa làm (TBD-BOOT-004) |
| REQ-PPA-001 | Mã bootloader (gồm bảng vector, crt0, UART, CRC32, nạp ảnh) **PHẢI** ≤ 2 KB trên ASIC (ROM 2 KB) và ≤ `BootMaxBytes` (mặc định 4 KB) trên FPGA | D59; BLK-SOC-001 | Mọi cấu hình | Dựng và đo kích thước (mục 13) |
| REQ-SEC-001 | Ảnh nạp qua UART hoặc JTAG **PHẢI** chỉ chạy sau khi vượt kiểm tra REQ-BOOT-005; cổng nạp JTAG trên ASIC **PHẢI** khóa được cùng cổng JTAG → AXI | BLK-SOC-001 REQ-SEC-001 | ASIC | Rà soát; TBD-SOC-005 |
| REQ-VER-001 | Mọi `REQ-BOOT-*` **PHẢI** có test mô phỏng SoC tối thiểu (Verilator hoặc Icarus) với mô hình UART phía PC; kết quả chỉ ghi vào `results/` khi đã chạy | CLAUDE.md quy tắc 6, 7 | Mọi cấu hình | Mục 15 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-FPGA-DEV | FEAT-001…005 (ROM chỉ bootloader) | FEAT-006, 007, 008 | UART, JTAG qua `sld_virtual_jtag` | Phát triển: luôn nạp qua UART hoặc JTAG | Mô phỏng, nạp board |
| CFG-FPGA-DEMO | FEAT-001…006 (ROM có ứng dụng nhúng) | FEAT-007, 008 | UART, JTAG | Demo độc lập, `SW[0] = 0` chạy ngay | Mô phỏng, nạp board |
| CFG-ASIC | FEAT-001…005; FEAT-008 khi có SPI0 | FEAT-006 (ROM 2 KB không đủ cho ứng dụng) | UART, JTAG 5 chân, SPI0 | Bring-up chip | Mô phỏng; PD sau D44 |

Tùy chọn FEAT-007 bật khi `HasSecureBoot` (TBD-BOOT-004).

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `bootrom` (`prim_rom` + giao diện AXI) | ROM chỉ đọc ở S0, nội dung từ `.hex` | AXI slave | CLK-SYS / `rst_sys_no` | `RomBytes` byte |
| Bootloader (phần mềm, `fw/boot`) | Chọn nguồn, nạp ảnh, nhảy | Bus qua Ibex | – | Dữ liệu trong `BootRam` |
| `sysctrl` | Cung cấp `BOOT_MODE`, `RESET_CAUSE`, `SCRATCH0/1`, giữ CPU ở reset (TBD-BOOT-001) | APB | `rst_por_ni` | Thanh ghi sống qua reset hệ thống |
| `uart` | Kênh nạp ảnh và log | APB, chân | CLK-SYS | FIFO 16 byte |
| `sysdbg` (cầu JTAG → AXI) | Đường nạp JTAG | JTAG, AXI master M3 | `clk_tck` + CLK-SYS | – |
| `sram` | Cửa sổ nạp ảnh, `BootRam` ở đỉnh | AXI slave S1 | CLK-SYS | `SramBytes` |
| Công cụ PC `boot_tool.py` | Gửi ảnh theo giao thức mục 9 | UART PC | – | – |

## Block diagram

Hình vẽ các khối tham gia khởi động. Ibex lấy lệnh từ BootROM (S0); bootloader nhận ảnh từ PC qua UART0 hoặc để cầu JTAG → AXI ghi ảnh vào SRAM (S1) qua master M3; SYSCTRL cho biết chế độ khởi động và lý do reset. Chân UART và chân JTAG nằm ở biên SoC.

![Các khối tham gia khởi động (nguồn docs/system/boot_arch.dgm.yml)](boot_arch.svg){width=49%}

## Giao dịch và luồng dữ liệu

1. Reset hệ thống → Ibex lấy lệnh tại `0x0000_0080` qua M0 từ ROM.
2. crt0 đặt `sp` ở đỉnh `BootRam`, gọi `main`.
3. Bootloader in banner và lý do reset, rồi chọn nguồn theo REQ-BOOT-003.
4. Nạp UART: nhận header, kiểm, nhận khối, ghi thẳng vào bộ nhớ đích (SRAM, hoặc SDRAM nếu có), kiểm CRC32 toàn ảnh, `fence.i`, nhảy tới `entry`.
5. Nạp JTAG: debugger giữ CPU ở reset, ghi ảnh vào SRAM qua M3, ghi `SCRATCH1`, `SCRATCH0`, thả CPU; bootloader thấy `JTAG_HANDOFF`, kiểm `entry`, nhảy. Trình tự cụ thể do `sw/pc_app/jtag_tool.py load` thực hiện: `dmactive = 1` → `CPU_CTRL.hold = 1` → `ndmreset` → ghi ảnh (SBA tự tăng) → đọc lại kiểm → `SCRATCH1 = entry`, `SCRATCH0 = JTAG_HANDOFF` → `hold = 0` (BLK-DMIAXI-001). Đã kiểm chứng bằng mô phỏng mức SoC (TEST-TJ2) và trên board DE0-Nano (2026-12-22, `results/board/`).
6. Ứng dụng nhúng: crt0 của ứng dụng chép `.data`, xóa `.bss`, gọi `main` của ứng dụng; ứng dụng sở hữu watchdog và ngắt.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Không bao giờ nhảy tới ảnh chưa vượt đủ kiểm tra của REQ-BOOT-005 (trừ ứng dụng nhúng và bàn giao JTAG đã kiểm `entry`) | TEST-BOOT-005, TEST-BOOT-006 |
| INV-002 | `SCRATCH0` được xóa sau khi bootloader đọc, nên một `STAY_LOADER` hay `JTAG_HANDOFF` chỉ có tác dụng một lần | TEST-BOOT-010 |
| INV-003 | Ảnh nạp không ghi đè `BootRam` | TEST-BOOT-005 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-ROM | AXI4 (IHI0022 Issue H.c), chỉ đọc | Subordinate | Vào | CLK-SYS | Bắt buộc | Mọi |
| IF-UART | UART 8N1 (qua `uart`) | Thiết bị | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-SYSCTRL | APB (thanh ghi SYSCTRL) | Requester là Ibex | Ra | CLK-SYS | Bắt buộc | Mọi |
| IF-JTAG | Qua cầu JTAG → AXI (M3) | Debugger là master | Vào | `clk_tck` | Bắt buộc | Mọi |
| IF-BOOTSEL | Chân `SW[0]` | Đầu vào | Vào | Qua 2 FF của SYSCTRL | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

BootROM là một slave AXI nhỏ; danh sách cổng đầy đủ sẽ nằm trong manifest `rtl/bootrom/bootrom.yml` khi có (TBD-BOOT-007).

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i`, `rst_ni` | vào | 1 | Clock và reset hệ thống (`rst_sys_no`) | CLK-SYS | Clock, reset | – | – | Mọi |
| `axi_req_i`, `axi_rsp_o` | vào, ra | struct AXI | Cổng slave S0 | CLK-SYS | AXI | Không xin | Sẵn sàng sau reset | Mọi |

## Hành vi giao thức

- ROM chỉ đọc; đọc ngoài `RomBytes` hoặc ghi vào ROM trả lỗi (`SLVERR`, TBD-BOOT-006).
- Giao thức nạp UART: mục 9.3.
- Tương tác với SYSCTRL: đọc `BOOT_MODE`, `RESET_CAUSE`; đọc rồi ghi `SCRATCH0/1`; w1c `RESET_CAUSE`.

## Ngắt và sự kiện

Không áp dụng: bootloader dùng thăm dò (polling), tắt ngắt toàn cục (`mstatus.MIE = 0`) cho tới khi ứng dụng bật.

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Bản đồ địa chỉ | ROM ở `0x0000_0000`, SRAM ở `0x1000_0000`, SDRAM ở `0x8000_0000` (FPGA); cửa sổ nạp cho phép lấy từ bản đồ của BLK-SOC-001 | Đã chốt |
| Giữ CPU ở reset | SYSCTRL **PHẢI** xuất tín hiệu reset riêng cho CPU (`rst_cpu_no`) điều khiển bằng thanh ghi, tách khỏi `rst_sys_no` | TBD-BOOT-001 (sửa IP SYSCTRL) |
| Ghi `SCRATCH` qua cầu JTAG | Cầu JTAG → AXI **PHẢI** truy cập được APB của SYSCTRL khi CPU đang ở reset | Đã chốt (cầu thấy toàn bản đồ) |
| Bootloader dùng UART | Không ai khác dùng UART0 trong lúc khởi động | Đã chốt |
| Watchdog | Watchdog tắt sau reset; ứng dụng sở hữu | Đã chốt (BLK-TIMER-001) |
| Khởi tạo bộ nhớ | SRAM không xóa sau reset; bootloader không giả định nội dung SRAM | Đã chốt |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 (FPGA) hoặc chân clock (ASIC) | – | Không gating |

## Tín hiệu đi qua miền clock (CDC)

Không áp dụng cho BootROM (một miền). Đường nạp JTAG đi qua CDC của cầu JTAG (BLK-SYSDBG-001).

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-SYS | `rst_ni` (`rst_sys_no`) | Tích cực mức thấp | Bất đồng bộ đặt, đồng bộ nhả | BootROM, Ibex, UART, SRAM | Đồng bộ với CLK-SYS | ROM không có trạng thái |
| RST-CPU (TBD-BOOT-001) | `rst_cpu_no` | Tích cực mức thấp | Bất đồng bộ đặt, đồng bộ nhả | Chỉ Ibex | Khi `hold` bằng 0 | – |

Trình tự: nguồn reset (nút, watchdog, reset mềm) → SYSCTRL ghi `RESET_CAUSE`, giữ `rst_sys_no` đủ `ResetCycles` + 2 chu kỳ → nhả đồng bộ → Ibex lấy lệnh tại `0x0000_0080`.

## Power intent

Không áp dụng.

# Tham số và cấu hình elaboration

Nguồn duy nhất sau này: `parameters` trong manifest `bootrom.yml` và `top_*` (chưa có). Tên theo D22.

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng |
|---|---|---|---|---|---|---|
| `RomBytes` | Kích thước ROM | 16 KB (CFG-FPGA-DEV), đủ ứng dụng (CFG-FPGA-DEMO), 2 KB (ASIC) | 2 KB…64 KB, lũy thừa của 2 | byte | `SocTarget` | Số M9K, ngân sách LE |
| `BootMaxBytes` | Phần ROM dành cho bootloader | 4 KB (FPGA), 2 KB (ASIC) | ≤ `RomBytes` | byte | `RomBytes` | `AppOffset` |
| `AppOffset` | Vị trí ứng dụng nhúng trong ROM | `BootMaxBytes` | bội số của 4 | byte | `BootMaxBytes` | Bố cục ROM |
| `BootRamBytes` | Vùng dành cho bootloader ở đỉnh SRAM | 2 KB | 1 KB…`SramBytes`/2 | byte | `SramBytes` | Cửa sổ nạp = `SramBytes` − `BootRamBytes` |
| `UartBaudNco` | NCO của UART lúc khởi động | 2416 (115200 @ 50 MHz); tính bằng `UART_NCO = round(2^20 · BAUD / SYS_CLK_HZ)` lúc biên dịch (40 MHz cho 3020) | 16 bit | – | `SYS_CLK_HZ`, `BAUD` | Baud mặc định |
| `HasSecureBoot` | Xác thực ảnh bằng cluster | 0 | 0, 1 | – | Có cluster | FEAT-007 |

# Biểu diễn dữ liệu và số học

## Hằng số

| Tên | Giá trị | Ý nghĩa |
|---|---|---|
| `BOOT_MAGIC` | `0x5442_5653` (word little-endian; trên dây là các byte `S` `V` `B` `T`) | Nhận dạng header ảnh nạp. v0.1 ghi `0x5356_4254` kèm "byte đầu S trên dây": hai điều đó mâu thuẫn với quy ước little-endian; v0.3 giữ thứ tự byte trên dây (đọc được khi soi đường UART) |
| `STAY_LOADER` | `0x4C4F_4144` ("LOAD") | Ghi vào `SCRATCH0` để lần reset sau ở lại bộ nạp |
| `JTAG_HANDOFF` | `0x4A54_4147` ("JTAG") | Ghi vào `SCRATCH0` khi ảnh đã nạp qua JTAG; `SCRATCH1` giữ `entry` |
| `APP_MAGIC` | `0x5356_4150` ("SVAP") | Nhận dạng header ứng dụng nhúng trong ROM |
| CRC32 | CRC-32/ISO-HDLC: đa thức `0xEDB88320` phản chiếu, khởi tạo `0xFFFF_FFFF`, xor cuối `0xFFFF_FFFF` | Trùng `zlib.crc32` |

Số nhiều byte trong header và khối là **little-endian** (khớp RISC-V).

## Header ảnh nạp UART (24 byte)

| Byte | Trường | Mô tả |
|---|---|---|
| 0–3 | `magic` | `BOOT_MAGIC` |
| 4–7 | `load_addr` | Địa chỉ nạp, căn 4 byte |
| 8–11 | `entry` | Địa chỉ nhảy tới, căn 4 byte, phải nằm trong `[load_addr, load_addr + length)` |
| 12–15 | `length` | Độ dài ảnh (byte), bội số của 1, 1 đến kích thước cửa sổ |
| 16–19 | `image_crc32` | CRC32 của `length` byte ảnh |
| 20–23 | `header_crc32` | CRC32 của 20 byte đầu của header |

Cửa sổ nạp cho phép: `[SRAM_BASE, SRAM_BASE + SramBytes − BootRamBytes)` và, nếu có SDRAM, `[SDRAM_BASE, SDRAM_BASE + SDRAM_SIZE)`.

## Giao thức nạp UART

Mọi phản hồi của board là một byte (kèm số thứ tự hoặc mã lỗi khi nêu).

| Phía | Dữ liệu | Ý nghĩa |
|---|---|---|
| Board → PC | Dòng chữ banner và lý do reset (văn bản, không phân tích) | Thông tin |
| Board → PC | `0x43` ("C"), lặp mỗi 250 ms | Sẵn sàng nhận header |
| PC → Board | Header 24 byte | Bắt đầu phiên |
| Board → PC | `0x06` (ACK) hoặc `0x18` (CAN) + mã lỗi (1 byte) | Header hợp lệ hoặc từ chối |
| PC → Board | Khối: `0x02` · `seq` (1 byte, từ 0, modulo 256) · `len` (2 byte, 1 đến 256) · dữ liệu · `block_crc32` (4 byte, CRC32 của `seq`, `len`, dữ liệu) | Một khối |
| Board → PC | `0x06` · `seq` (ACK) hoặc `0x15` · `seq` (NAK) | Phản hồi khối |
| PC → Board | `0x04` (END) sau khối cuối | Hết ảnh |
| Board → PC | `0x06` rồi chữ "GO" (ảnh đúng, sắp nhảy), hoặc `0x18` + mã lỗi | Kết quả CRC toàn ảnh |

Mã lỗi: 1 magic sai · 2 CRC header sai · 3 đoạn nạp ngoài cửa sổ hoặc chồng `BootRam` · 4 độ dài không hợp lệ · 5 `entry` không hợp lệ · 6 CRC ảnh sai · 7 hết thời gian · 8 sai số thứ tự.

**Quy ước cài đặt** (bootloader C `fw/boot/bootloader.c` và mô hình Python `sw/pc_app/boot_model.py` cùng tuân theo; hằng số ở `fw/common/boot_proto.yml`):

- Board gửi `C` ngay khi vào bộ nạp rồi mỗi 250 ms. Văn bản của board **PHẢI KHÔNG** chứa byte `0x43` (chữ `C` hoa), vì PC coi nó là tín hiệu sẵn sàng. Bộ nạp không bao giờ tự thoát vì hết thời gian.
- Thứ tự kiểm header và mã lỗi: magic (1) → CRC header (2) → `length` bằng 0 hoặc lớn hơn cửa sổ (4) → `load_addr` không căn 4 hoặc đoạn nạp không nằm trọn trong cửa sổ nạp (3, kể cả tràn số học 32 bit) → `entry` không căn 4 hoặc ngoài `[load_addr, load_addr + length)` (5). Khi từ chối, board xả đầu vào tới khi im lặng 5 ms rồi gửi `0x18` + mã; thiếu byte header sau 2 giây thì gửi `0x18 0x07` (không xả) và quay lại chờ.
- Khối lỗi (sai CRC, sai `seq`, `len` ngoài 1..256, vượt `length`): `len` ngoài dải thì xả đầu vào trước; board gửi `NAK seq`. Sau 8 lần lỗi liên tiếp, lần thứ 8 board gửi `0x18 0x08` thay cho NAK và quay lại chờ header. Khối đúng nhưng `seq` bằng `seq` của khối vừa nhận (PC mất ACK) được ACK lại và không ghi lại. Byte khác `STX` và `END` giữa hai khối bị bỏ qua.
- `END` khi chưa đủ `length`: `0x18 0x04`. Sau `END`, board tính lại CRC32 trên bộ nhớ đã ghi (không dùng CRC cộng dồn) rồi trả ACK + `GO`, hoặc `0x18 0x06`.
- Thời gian chờ 2 giây tính giữa hai byte liên tiếp của phiên; PC nên chờ phản hồi lâu hơn (boot_tool dùng 3 giây) để thấy `0x18 0x07` trước.
- Bootloader dùng `FW_MEM8` (ghi từng byte, qua cầu OBI→AXI thành giao dịch hẹp có `wstrb`); đây là điều kiện cần kiểm khi có SoC.

## Bố cục ROM

| Offset | Nội dung |
|---|---|
| `0x0000`–`0x007C` | Bảng vector (32 mục, mỗi mục một lệnh nhảy) |
| `0x0080` | Điểm vào reset: `crt0` của bootloader |
| `0x0080`… `BootMaxBytes` | Mã và hằng số bootloader |
| `AppOffset` | Header ứng dụng nhúng 16 byte: `APP_MAGIC`, `entry`, `length`, `crc32` của ứng dụng (little-endian); do `util/romgen.py` thêm |
| `AppOffset + 0x100` (`APP_CODE_GAP`) | Mã ứng dụng (bảng vector căn 256 byte, `_start` ở +0x80, rồi mã, `.rodata`, ảnh `.data`); chạy tại chỗ. `length` và `crc32` tính trên đoạn này (đệm tới bội của 4 byte) |

Ứng dụng nhúng hợp lệ khi `APP_MAGIC` khớp, `length` vừa ROM, `entry` căn 4 byte nằm trong ảnh, và CRC32 của `length` byte khớp (kiểm khi khởi động; tắt bằng `-DAPP_CHECK_CRC=0` nếu chậm). Ibex `small` có `mtvec` ghi được, nên crt0 của mỗi ảnh (bootloader, ứng dụng ROM, ứng dụng SRAM) đặt `mtvec` về bảng vector của chính nó. Ảnh nạp vào SRAM có bảng vector ở `load_addr` (căn 256 byte) và `entry = load_addr + 0x80`.

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

![Luồng khởi động của bootloader (nguồn docs/system/boot_flow.dgm.yml)](boot_flow.svg){width=75%}

| Trạng thái | Mô tả | Chuyển đi |
|---|---|---|
| `StReset` | Giữ reset hệ thống | → `StEarly` khi nhả |
| `StEarly` | crt0: đặt `sp`, tắt ngắt, khởi tạo UART | → `StDecide` |
| `StDecide` | Đọc `RESET_CAUSE`, `BOOT_MODE`, `SCRATCH0/1`; in banner; xóa `SCRATCH0` | → `StJtag` nếu `JTAG_HANDOFF`; → `StLoader` nếu ở lại bộ nạp; → `StApp` nếu ứng dụng nhúng hợp lệ |
| `StJtag` | Kiểm `entry` trong cửa sổ cho phép | → `StRun` hoặc `StLoader` nếu không hợp lệ |
| `StLoader` | Gửi `C`, nhận header, nhận khối, kiểm CRC | → `StRun` khi ảnh đúng; tự lặp khi sai |
| `StApp` | Nhảy tới ứng dụng nhúng | → ứng dụng |
| `StRun` | `fence.i`, nhảy tới `entry` | – (rời bootloader) |

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Reset hệ thống | Mục 10.1, REQ-BOOT-001…003 | Ở một trong `StJtag`, `StLoader`, `StApp` | Vài trăm chu kỳ (không đo) |
| OP-002 | PC chạy `boot_tool.py` | Gửi header và khối theo mục 9.3 | Nhảy tới `entry` | Mục 13 |
| OP-003 | Debugger nạp qua JTAG | Giữ CPU, ghi SRAM và `SCRATCH`, thả CPU | Bootloader nhảy tới `entry` | Phụ thuộc tốc độ TCK |
| OP-004 | Ứng dụng cần vào lại bộ nạp | Ứng dụng ghi `SCRATCH0 = STAY_LOADER` rồi reset mềm | Bootloader ở lại bộ nạp một lần | Một reset |
| OP-005 | `SW[0] = 0`, ROM có ứng dụng nhúng | Kiểm `APP_MAGIC` và CRC, nhảy | Ứng dụng chạy | Một lần quét ROM nếu bật kiểm CRC |

## Hành vi theo cycle

Không áp dụng: không có logic phần cứng riêng ngoài ROM; hành vi theo thời gian là của phần mềm và UART (BLK-UART-001).

## Phân xử, đệm và thông lượng

Nạp UART có thông lượng lý thuyết 11 520 byte/giây ở 115200 baud (10 bit mỗi byte); thêm thời gian phản hồi ACK từng khối. Tốc độ có thể tăng bằng cách đổi `nco` sau khi đồng bộ (TBD-BOOT-002). FIFO UART 16 byte yêu cầu bootloader thăm dò đủ nhanh: một byte đến mỗi 86,8 µs ở 115200 baud tương ứng khoảng 4340 chu kỳ 50 MHz, rộng rãi cho mã thăm dò.

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| MEM-ROM | ROM | `RomBytes` | AXI slave S0 | TBD-SOC-009 | Không ghi được | Khởi tạo từ `.hex` | Không | FPGA: M9K; ASIC: logic tổng hợp |
| MEM-BOOTRAM | Vùng của SRAM | `BootRamBytes` ở đỉnh SRAM | S1 | – | Byte | Không (bootloader tự khởi tạo) | Không | Một phần của SRAM |

**Phân loại bộ nhớ trong hệ thống (để tránh nhầm lẫn):**

| Loại | Mất dữ liệu khi tắt nguồn | Ghi được lúc chạy | Dùng làm gì trong SoC | FPGA | ASIC |
|---|---|---|---|---|---|
| SRAM / RAM | Có (volatile) | Có | SRAM 64/8 KB, FIFO, bộ đệm | Khối M9K trong chip | Macro OpenRAM hoặc flop (D28) |
| ROM | Không | Không | BootROM | M9K khởi tạo từ `.hex` | ROM tổng hợp thành logic từ `.hex` |
| SDRAM | Có | Có | Frame buffer, ảnh lớn | Chip trên board (chỉ FPGA) | Không có |
| Flash | Không | Chậm, xóa theo khối | Không dùng trên FPGA (D77); ASIC: SPI flash ngoài chip qua SPI0, khi có (D44) | Flash NOR 8 MB và EPCS64 trên board (không dùng) | Chip ngoài |
| Bitstream FPGA | – | – | Cấu hình FPGA: FPGA là SRAM nên mất cấu hình khi tắt nguồn, phải nạp lại từ EPCS64 hoặc USB-Blaster | EPCS64 / USB-Blaster | Không có |

Flash **không** thay bằng macro SRAM khi làm ASIC, vì SRAM mất dữ liệu khi tắt nguồn.

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

BootROM không có thanh ghi. Bootloader dùng thanh ghi của khối khác (nguồn: `rtl/<ip>/<ip>_regs.yml`, D25; không khai báo lại ở đây):

| Khối | Trường dùng | Mục đích |
|---|---|---|
| SYSCTRL | `BOOT_MODE.boot_sel` (ro) | Trạng thái `SW[0]` |
| SYSCTRL | `RESET_CAUSE` (`por`, `wdt`, `sw`, `dm`; w1c) | In rồi xóa các cờ đã in |
| SYSCTRL | `SCRATCH0`, `SCRATCH1` (rw, sống qua reset hệ thống) | Cờ bàn giao và `entry` |
| SYSCTRL | Thanh ghi giữ CPU ở reset (**chưa có**, TBD-BOOT-001) | Nạp qua JTAG |
| UART | `CTRL` (`nco`, `tx_en`, `rx_en`), `STATUS`, `RDATA`, `WDATA`, `FIFO_CTRL` | Kênh nạp ảnh và log |
| TIMER | `WDT_CTRL.active` (ro) | REQ-BOOT-007 |

## Trình tự lập trình

Trình tự phần mềm của bootloader: (1) crt0: `sp`, vector, tắt ngắt; (2) UART: ghi `CTRL.nco = UartBaudNco`, bật `tx_en`, `rx_en`; (3) đọc `RESET_CAUSE`, in, w1c; (4) đọc `BOOT_MODE`, `SCRATCH0`, `SCRATCH1`; xóa `SCRATCH0`; (5) chọn nguồn theo REQ-BOOT-003; (6) nạp hoặc nhảy.

## Kết nối thanh ghi với thiết kế

Không áp dụng (không có thanh ghi riêng).

## Hành vi truy cập bus

Truy cập ROM ngoài kích thước hoặc ghi ROM trả lỗi AXI (TBD-BOOT-006). Bootloader chỉ truy cập từng word cho thanh ghi APB (căn 4 byte, `PSTRB` đầy đủ).

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | Magic hoặc CRC header sai | CAN + mã 1 hoặc 2; ở lại bộ nạp | Không | PC gửi lại | – |
| ERR-002 | Đoạn nạp ngoài cửa sổ, chồng `BootRam`, độ dài hoặc `entry` không hợp lệ | CAN + mã 3, 4 hoặc 5 | Không | PC sửa ảnh | – |
| ERR-003 | Khối sai CRC hoặc sai `seq` | NAK; sau 8 lần hủy phiên (mã 8) | Không | PC gửi lại khối | – |
| ERR-004 | CRC32 toàn ảnh sai | CAN + mã 6, không nhảy | Không | Nạp lại | – |
| ERR-005 | Hết thời gian chờ byte 2 giây | Hủy phiên, mã 7, quay lại gửi `C` | Không | PC bắt đầu lại | – |
| ERR-006 | `JTAG_HANDOFF` nhưng `entry` không hợp lệ | In lỗi, vào bộ nạp UART | Không | Debugger nạp lại | `SCRATCH0` đã xóa |
| ERR-007 | Ngoại lệ CPU trong bootloader | Bảng vector in mã ngoại lệ ra UART rồi lặp | Không | Reset (nút hoặc watchdog nếu bật) | – |
| ERR-008 | Ứng dụng nhúng sai `APP_MAGIC` hoặc CRC | Bỏ qua, vào bộ nạp UART và in cảnh báo | Không | Nạp ảnh khác | – |

# Hiệu năng, công suất và diện tích

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Kích thước mã bootloader | ≤ 2 KB (ASIC), ≤ `BootMaxBytes` (FPGA) | `-Os`, `rv32imc_zicsr` | `riscv-none-elf-size` | **1928** byte mã (+256 byte `.bss`) cấu hình FPGA (giới hạn 4096); **1792** byte cấu hình ASIC (giới hạn 2048); `results/fw/summary.csv` | Cứng (REQ-PPA-001): đạt |
| PPA-002 | Thời gian nạp 64 KB qua UART | ≈ 5,7 s ở 115200 baud (tính: 65 536 / 11 520), chưa kể phản hồi ACK | `boot_tool.py` | Đồng hồ trong test | Chưa đo (số tính từ tốc độ baud) | Mục tiêu |
| PPA-003 | Số M9K cho ROM | ≤ ngân sách trong BLK-SOC-001 | `RomBytes` | Quartus | Chưa có | Mục tiêu |
| PPA-004 | Diện tích ROM ASIC | TBD | SKY130 | OpenLane2 | Chưa đo (D44) | – |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

RTL (BootROM): guide `docs/guidelines/naming_and_coding.md` (D22), `make lint` sạch. Phần mềm: C99 và một ít assembly RISC-V, biên dịch `riscv-none-elf-gcc` 15.2 với `-march=rv32imc_zicsr -mabi=ilp32 -Os -ffreestanding -nostdlib`, không dùng thư viện chuẩn, không cấp phát động, không đệ quy. Quy tắc đặt tên và kiểu mã C thống nhất với `sw/sha256_sw` (TBD-BOOT-008).

## Phân cấp RTL

| Module / mã | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `bootrom` (AXI) | Giao diện AXI slave cho ROM | `top_*` / `u_rom` | CLK-SYS | AXI |
| `prim_rom` | ROM đồng bộ khởi tạo từ file (M9K trên FPGA, logic trên ASIC) | `bootrom` | CLK-SYS | Địa chỉ, dữ liệu |
| `fw/common/crt0.S`, `link_rom.ld`, `link_app_rom.ld`, `link_sram.ld`, `soc_map.h` | Khởi động, bảng vector, bố cục bộ nhớ của bootloader, ứng dụng nhúng, ứng dụng SRAM; địa chỉ (xem TBD-BOOT-011) | – | – | – |
| `fw/boot/bootloader.c` | Chọn nguồn, nạp ảnh | – | – | UART, SYSCTRL |
| `fw/lib/{uart,crc32,timer,trap}.c`, `mmio.h` | Thư viện nhỏ dùng chung với ứng dụng | – | – | – |
| `fw/apps/selftest/main.c` | Ứng dụng thử SoC: `SYSCTRL.ID`, SRAM, TIMER, cluster SHA-256 đường CPU | – | – | UART |
| `fw/boot/test/host_harness.c`, `sw/pc_app/{boot_model,host_board}.py` | Kiểm trên máy chủ: bootloader C với mô hình thanh ghi mềm; mô hình Python của bên nhận | – | – | – |
| `util/romgen.py` | Sinh file khởi tạo ROM FPGA và ROM ASIC từ `.hex` (REQ-BOOT-013) | – | – | – |
| `sw/pc_app/boot_tool.py` | Công cụ PC gửi ảnh | – | – | Cổng nối tiếp |

## Giả định tổng hợp

`prim_rom` không dùng primitive riêng của Intel: Quartus suy ra M9K từ mảng có khởi tạo (`$readmemh` hoặc file MIF; cách chính xác và việc cập nhật nội dung M9K không cần tổng hợp lại là TBD-BOOT-009, chưa kiểm ở Quartus 24.1). ROM ASIC tổng hợp thành logic từ cùng nội dung. Không có latch.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Kiểm bằng mô phỏng SoC tối thiểu (Ibex + `bootrom` + SRAM + UART + SYSCTRL, thêm cầu JTAG khi có) với mô hình UART phía PC viết bằng Python độc lập với bootloader, và firmware thật biên dịch từ `fw/`. Chưa có SoC tối thiểu nên chưa chạy test nào.

**Hiện trạng (v0.3):** chưa có SoC tối thiểu nên chưa chạy test nào ở mức SoC. Thay vào đó đã có kiểm trên **máy chủ** để bắt lỗi logic sớm: bootloader C thật (`bootloader.c`, `uart.c`, `crc32.c`) biên dịch bằng gcc của máy chủ, nối với mô hình mềm mức thanh ghi của UART, SYSCTRL, TIMER và hai mảng ROM, SRAM; thời gian là ảo và tất định; công cụ `boot_tool.py` thật và mô hình Python độc lập chạy cùng bộ test. Phương pháp này **không** kiểm: mã máy RISC-V, Ibex, `crt0`, vector, cầu OBI→AXI, timing UART thật, FIFO RX 16 byte (mô hình nhận cả khung một lúc), hay `selftest`.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-BOOT-001 | REQ-BOOT-001, REQ-BOOT-002 | Reset; theo dõi địa chỉ lấy lệnh đầu; gây ngoại lệ; đọc banner UART với từng `RESET_CAUSE` | Lệnh đầu tại `0x80`; cause in đúng và được xóa sau khi in; ngoại lệ in mã | Có định hướng | Mọi |
| TEST-BOOT-002 | REQ-BOOT-003 | `boot_sel = 1`; `SCRATCH0 = STAY_LOADER`; ROM không ứng dụng | Vào bộ nạp UART; `SCRATCH0` bị xóa | Có định hướng | CFG-FPGA-DEV |
| TEST-BOOT-003 | REQ-BOOT-003, REQ-BOOT-010 | `boot_sel = 0`, ROM có ứng dụng hợp lệ | Ứng dụng chạy, `.data` chép, `.bss` xóa | Có định hướng | CFG-FPGA-DEMO |
| TEST-BOOT-004 | REQ-BOOT-004 | PC mô hình nạp ảnh tốt (nhiều cỡ: 1 byte, 255, 256, 257, nhiều khối, ngẫu nhiên) | Ảnh trong SRAM đúng từng byte; nhảy tới `entry`; chương trình in chuỗi dự kiến | Ngẫu nhiên + có định hướng | Mọi |
| TEST-BOOT-005 | REQ-BOOT-005, REQ-BOOT-009, INV-001, INV-003 | Header sai magic, CRC, độ dài 0, ngoài cửa sổ, chồng `BootRam`, `entry` ngoài ảnh, `entry` không căn | CAN + đúng mã lỗi; không nhảy; `BootRam` nguyên vẹn | Có định hướng | Mọi |
| TEST-BOOT-006 | REQ-BOOT-005 | Khối đúng nhưng `image_crc32` sai | Mã 6, không nhảy | Có định hướng | Mọi |
| TEST-BOOT-007 | REQ-BOOT-006 | Khối sai CRC, sai `seq`, mất byte, ngừng gửi | NAK rồi nhận lại; sau 8 lần hoặc 2 giây thì hủy; `boot_sel = 1` không tự thoát | Có định hướng | Mọi |
| TEST-BOOT-008 | REQ-BOOT-007 | Bật watchdog trước khi vào bộ nạp (qua cầu JTAG hoặc test) | Bootloader pet đều; không bị reset | Có định hướng | Mọi |
| TEST-BOOT-009 | REQ-BOOT-008 | Giữ CPU ở reset, ghi ảnh qua cầu, `SCRATCH`, thả; thử `entry` ngoài cửa sổ | Nhảy đúng; `entry` sai thì vào bộ nạp UART | Có định hướng | Mọi |
| TEST-BOOT-010 | REQ-BOOT-003, INV-002 | `STAY_LOADER` và `JTAG_HANDOFF` rồi reset hai lần | Chỉ có tác dụng một lần | Có định hướng | Mọi |
| TEST-BOOT-011 | REQ-BOOT-013 | Sinh ROM hai lần từ cùng `.hex`; so file FPGA và ASIC | Giống từng byte; ROM ASIC và FPGA cùng nội dung | Tĩnh | Mọi |
| TEST-BOOT-012 | REQ-PPA-001 | Dựng bootloader cho FPGA và ASIC; đo kích thước | Đạt giới hạn | Đo | Mọi |

## Mô hình tham chiếu và vector chính thức

Mô hình UART bit-level của `dv/uart`, `zlib.crc32` cho CRC32 (REF-008), mô hình phía PC của giao thức mục 9.3 viết riêng. Không có vector chính thức cho giao thức nạp (giao thức do đồ án định nghĩa); SPEC ghi rõ điều này.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| COV-001 | Coverage | Mỗi mã lỗi 1 đến 8 xảy ra ít nhất một lần | REQ-BOOT-005, REQ-BOOT-006 |
| COV-002 | Coverage | Cả ba nguồn (JTAG, UART, ứng dụng nhúng) được chọn | REQ-BOOT-003 |

## Mutation test

Mutation cho bootloader: `util/fw_mutate.py` (`make fw-mutate`) cài từng lỗi trong `fw/boot/test/mutants.yml` vào bản sao của `bootloader.c` (đổi biên cửa sổ, bỏ kiểm tràn, bỏ kiểm CRC header/ảnh/ứng dụng, bỏ kiểm `seq`, bỏ ACK lại khối trùng, lệch `RETRY_MAX`, không pet watchdog, không xóa `SCRATCH0`, đổi thứ tự ưu tiên nguồn, đổi mã lỗi...), dựng lại harness và chạy lại `sw/pc_app`. Công cụ chỉ chạy trên harness máy chủ, chưa trên SoC (TBD-BOOT-010 còn phần mô phỏng SoC).

## Kết quả

Số liệu nằm trong `results/fw/` (commit, phiên bản tool và lệnh ở từng dòng). Nguồn: commit `96d02b4-dirty`, Python 3.12.16, pytest 9.2.0, gcc 15.2.0 của máy chủ, `riscv-none-elf-gcc` 15.2.0.

| Mục | Kết quả thật | Nguồn |
|---|---|---|
| Dựng `make fw` (FPGA: ROM 16 KB, BootMax 4 KB, SRAM 64 KB, 50 MHz) | `boot.elf` 1928 byte mã, 256 byte `.bss`; `selftest.elf` 4796 byte mã, 4116 byte `.bss`; `selftest_rom.elf` 4668 byte; `selftest.img` 4796 byte (vừa cửa sổ nạp 63 488 byte); `rom_dev.hex` và `rom_demo.hex` 4096 word | `results/fw/summary.csv` |
| Dựng cấu hình ASIC (ROM 2 KB, BootMax 2 KB, SRAM 8 KB, BootRam 1 KB) | `boot.elf` 1792 byte mã | `results/fw/summary.csv` |
| pytest `util/test_romgen.py` | 27 pass, 0 fail | `results/fw/tests.csv` |
| pytest `util/test_bootprotogen.py` | 8 pass, 0 fail | `results/fw/tests.csv` |
| pytest `sw/pc_app` (mô hình Python và bootloader C trên máy chủ) | 135 pass, 0 fail | `results/fw/tests.csv` |
| Mutation bootloader (`make fw-mutate`) | 18 trong 19 mutant bị bắt; M13 sống vì tương đương (điều kiện `entry < load` thừa so với `entry - load >= length` không dấu) | `results/fw/mutation.csv` |
| Mô phỏng SoC (Ibex + ROM + SRAM + UART + SYSCTRL), chạy `selftest`, nạp thật qua UART | Bản `selftest` cũ (SYSCTRL, SRAM, TIMER, cluster đường CPU) được người dùng báo PASS trên `top_fpga/dv` (Verilator); chưa có kết quả trong `results/`. Bản mở rộng v0.4 (DMA, ngắt, GPIO) **chưa có kết quả** | – |

Phạm vi các test máy chủ theo yêu cầu: TEST-BOOT-001 (một phần: banner, lý do reset; chưa kiểm địa chỉ lấy lệnh đầu và ngoại lệ), TEST-BOOT-002 và 003 (logic chọn nguồn; chưa kiểm `.data` và `.bss` của ứng dụng), TEST-BOOT-004 đến 008 (giao thức), TEST-BOOT-010 (một phần), TEST-BOOT-011 (romgen xác định, hex khớp byte), TEST-BOOT-012 (kích thước). TEST-BOOT-009 (JTAG thật) chưa làm.

**Các mục của `selftest` (v0.4)**, mỗi mục in một dòng `<tên>: ok` hoặc `<tên>: FAIL`; `SELFTEST PASS` chỉ khi mọi mục ok (dựng được, bản mở rộng chưa có kết quả chạy):

| Mục | Kiểm gì | Căn cứ |
|---|---|---|
| `sysctrl_id`, `sram`, `timer` | `SYSCTRL.ID`; SRAM word, byte, nửa word; TIMER one-shot 1 ms đo bằng `mcycle` | BLK-SYSCTRL-001, BLK-TIMER-001 |
| `cluster_id`, `sha256_abc`, `sha256_448bit` | Cluster, đường CPU: "abc" và chuỗi 56 byte của NIST | BLK-SHA256CL-001, FIPS 180-4 |
| `dma_abc`, `dma_301`, `dma_1001` | DMA MEM2STREAM đọc SRAM, đẩy vào cluster (nguồn AXIS), độ dài 3, 301, 1001 byte (301 và 1001 cắt ngang biên word), chờ bằng thăm dò `STATUS.done`; kiểm `err = 0`, `busy = 0`, `BYTES_DONE = LEN`, `INTR_STATE.done` đặt rồi xóa w1c; digest, `len`, `frame_id`, `stream_id`, `mode` ở FIFO kết quả khớp `hashlib` | `docs/ip/dma/dma_spec.md` |
| `dma_irq` | Như trên cho "abc", chờ bằng ngắt: `DMA.INTR_ENABLE.done`, `INTMAP.ENABLE` bit 6, `mie[22]`, `mcause = 0x80000016`; trình xử lý thấy cờ done, xóa w1c, `INTMAP.RAW` bit 6 về 0 | Bản đồ ngắt của BLK-SOC-001 |
| `irq_soft` | `INTMAP.SW_IRQ.set = 1`, `mie.MSIE`, `mcause = 0x80000003`; trình xử lý ghi 0 vào `SW_IRQ` | `intmap_regs.yml` |
| `irq_timer64` | TIMER chế độ 64 bit (D91), tick 1 µs, `CMP64 = COUNT64 + 500`, `mie.MTIE`, `mcause = 0x80000007`; trình xử lý tăng `CMP64` để hạ mức | D91, D99 |
| `irq_intmap_timer` | TIMER0 one-shot, `INTR_STATE.timer0`, `INTMAP` nguồn 2, ngắt nhanh 2, `mie[18]`, `mcause = 0x80000012`; `INTMAP.STATUS` thấy nguồn; w1c ở TIMER hạ `INTMAP.RAW` | `intmap_regs.yml` |
| `gpio` | Ghi `DATA_OUT`, `OUT_SET`, `OUT_CLR`, `OUT_TGL`, đọc lại `DATA_OUT_RB` (mặt nạ theo `CFG.num_out`); không kiểm `gpio_in` | `gpio_regs.yml` |

Mỗi mục ngắt yêu cầu đúng một lần vào trình xử lý với đúng `mcause`; nếu cờ không xóa được (bão ngắt) trình xử lý tắt `mie` sau lần thứ 5 để chương trình vẫn kết thúc và báo FAIL.

# DFT và khả năng kiểm tra

Không áp dụng ở mức này: ROM ASIC là logic tổng hợp nên đi theo scan chung của SoC (TBD của BLK-SOC-001). BIST ROM: TBD.

# Tích hợp physical design và timing

## Ràng buộc timing

Không áp dụng riêng: ROM theo CLK-SYS 50 MHz của SoC. Đường đọc ROM đồng bộ một chu kỳ; nếu trên ASIC ROM tổng hợp quá chậm thì thêm chu kỳ chờ (TBD-SOC-009).

## Ngân sách timing giao tiếp

Không áp dụng.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| Không có | | | | | | | |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | ROM dùng M9K, khởi tạo bằng `.hex` lúc tổng hợp |
| ASIC (SKY130, OpenLane2) | ROM 2 KB là logic tổng hợp; diện tích đo sau (D44) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật | Bootloader chạy tin cậy; ảnh nạp qua UART và JTAG không được xác thực trừ khi bật FEAT-007; ai có UART hoặc JTAG đều chạy được mã bất kỳ | Chấp nhận cho giai đoạn phát triển; ASIC cần khóa (REQ-SEC-001) |
| Kiểm tra đầu vào | Mọi trường header được kiểm trước khi ghi bộ nhớ (REQ-BOOT-005) | TEST-BOOT-005 |
| Bảo vệ vùng bootloader | Ảnh nạp không ghi đè `BootRam` | TEST-BOOT-005 |
| Xác thực ảnh (tùy chọn) | SHA-256 hoặc HMAC qua cluster; khóa nằm trong keyring | TBD-BOOT-004 |
| Khóa JTAG trên ASIC | Cùng cơ chế với cổng JTAG → AXI | TBD-SOC-005 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-BOOT-001 | `bootrom`, `crt0` | TEST-BOOT-001 | Mô phỏng | Mọi | Chưa có RTL, chưa chạy |
| REQ-BOOT-002 | `bootloader.c` | TEST-BOOT-001 | Mô phỏng | Mọi | Logic đã kiểm trên máy chủ (mục 15); chưa chạy SoC |
| REQ-BOOT-003 | `bootloader.c` | TEST-BOOT-002, 003, 010 | Mô phỏng | Mọi | Logic đã kiểm trên máy chủ (mục 15); chưa chạy SoC |
| REQ-BOOT-004 | `bootloader.c`, `boot_tool.py` | TEST-BOOT-004 | Mô phỏng | Mọi | Logic đã kiểm trên máy chủ (mục 15); chưa chạy SoC |
| REQ-BOOT-005 | `bootloader.c` | TEST-BOOT-005, 006 | Mô phỏng | Mọi | Logic đã kiểm trên máy chủ (mục 15); chưa chạy SoC |
| REQ-BOOT-006 | `bootloader.c` | TEST-BOOT-007 | Mô phỏng | Mọi | Logic đã kiểm trên máy chủ (mục 15); chưa chạy SoC |
| REQ-BOOT-007 | `bootloader.c` | TEST-BOOT-008 | Mô phỏng | Mọi | Logic đã kiểm trên máy chủ (mục 15); chưa chạy SoC |
| REQ-BOOT-008 | `bootloader.c`, `sysctrl` (TBD-BOOT-001), cầu JTAG | TEST-BOOT-009 | Mô phỏng | Mọi | Chưa có RTL cầu và SYSCTRL mới |
| REQ-BOOT-009 | `link_sram.ld`, `bootloader.c` | TEST-BOOT-005 | Mô phỏng | Mọi | Logic đã kiểm trên máy chủ (mục 15); chưa chạy SoC; `link_sram.ld` có ASSERT ảnh không chồng BootRam |
| REQ-BOOT-010 | `link_app_rom.ld`, `crt0.S`, `romgen.py` | TEST-BOOT-003 | Mô phỏng | CFG-FPGA-DEMO | Logic chọn và kiểm ứng dụng nhúng, `romgen`: đã kiểm trên máy chủ; `.data`, `.bss`, chạy trên Ibex: chưa chạy |
| REQ-BOOT-011 | `bootloader.c` | Rà soát mã | Rà soát | Mọi | Đã cài (`.word 0x0000100f` vì `-march` không có `zifencei`); chưa rà soát độc lập |
| REQ-BOOT-012 | `boot_read` | – | – | ASIC | Chưa làm (D44) |
| REQ-BOOT-013 | `util/romgen.py` | TEST-BOOT-011 | Tĩnh | Mọi | Đạt: `util/test_romgen.py` 27/27, đầu ra xác định (`results/fw/tests.csv`) |
| REQ-BOOT-014 | `bootloader.c`, cluster | – | – | Có cluster | Chưa làm |
| REQ-PPA-001 | `bootloader.c` | TEST-BOOT-012 | Đo | Mọi | Đạt: 1928 byte (FPGA), 1792 byte (ASIC) (`results/fw/summary.csv`) |
| REQ-SEC-001 | `bootloader.c`, cầu JTAG | Rà soát; TBD-SOC-005 | Rà soát | ASIC | Chưa chốt |
| REQ-VER-001 | Bench boot | Mục 15.1 | Mô phỏng | Mọi | Chưa có bench |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Ibex `small` lấy lệnh đầu tại `boot_addr_i + 0x80` với `boot_addr_i = 0x0000_0000` | REQ-BOOT-001 | Cần kiểm bằng mô phỏng (TEST-BOOT-001) |
| ASM-002 | Giả định | SRAM không bị xóa sau reset hệ thống | Bàn giao JTAG, nạp lại | Đã chốt |
| ASM-003 | Giả định | PC nạp ảnh qua cổng nối tiếp ổn định ở 115200 baud, lệch baud trong ±2% (BLK-UART-001) | REQ-BOOT-004 | Đã chốt |
| DEP-001 | Phụ thuộc | SYSCTRL có `rst_cpu_no` và thanh ghi giữ CPU (hiện chưa có) | REQ-BOOT-008 | TBD-BOOT-001 |
| DEP-002 | Phụ thuộc | Cầu JTAG → AXI (chưa có `dmi → AXI`) | REQ-BOOT-008 | D80 |
| DEP-003 | Phụ thuộc | Toolchain `riscv-none-elf-gcc` 15.2 (`tools/versions.yml`), pandoc + typst | Dựng firmware, PDF | Đã cố định |
| D26 | Quyết định | Ibex `small` | Cấu hình CPU | Đã chốt |
| D52 | Quyết định | SYSCTRL (reset, `RESET_CAUSE`, `SCRATCH`) | Khởi động | Đã chốt |
| D59 | Quyết định | Một SoC cho FPGA và ASIC | Tách lớp `prim_rom` | Đã chốt |
| D77 | Quyết định | Không flash NOR trên FPGA; ROM + UART | Nguồn khởi động | Đã chốt |
| D78 | Quyết định | Mục tiêu chạy board trước; hai mạng bus | Tích hợp | Đã chốt |
| D80 | Quyết định | Debug bằng cầu JTAG → AXI master | Đường nạp JTAG | Đã chốt |
| D81 | Quyết định | Khung nạp UART header 24 byte + CRC32; ROM bootloader + ứng dụng nhúng tùy chọn; bàn giao JTAG qua `SCRATCH` (ghi cùng đợt với tài liệu này) | Toàn tài liệu | Đã chốt |
| D102 | Quyết định | Bố cục `fw/`, `BOOT_MAGIC` theo thứ tự byte trên dây, quy ước cài đặt giao thức, ứng dụng nhúng ở `AppOffset + 0x100`, kiểm trên máy chủ | Toàn tài liệu | Đã chốt |
| D103 | Quyết định | Mở rộng `selftest`: DMA, ngắt, GPIO; tiêu chí kiểm | Mục 15 | Đã chốt |
| TBD-BOOT-001 | Chưa quyết | Sửa SYSCTRL: thanh ghi giữ CPU và `rst_cpu_no` | REQ-BOOT-008 | Trước khi làm đường JTAG |
| TBD-BOOT-002 | Chưa quyết | Đổi baud sau khi đồng bộ để tăng tốc nạp | PPA-002 | Sau lần chạy board đầu |
| TBD-BOOT-003 | Chưa quyết | Nạp từ SPI flash (`boot_read`) cho ASIC | REQ-BOOT-012 | Khi làm SPI0 (D44) |
| TBD-BOOT-004 | Chưa quyết | Xác thực ảnh bằng cluster: định dạng header mở rộng và khóa | REQ-BOOT-014 | Sau khi chạy board |
| TBD-BOOT-005 | Đã chốt (D102) | `util/bootprotogen.py` sinh `boot_proto.h` và `boot_proto.py` từ `fw/common/boot_proto.yml`; có test và kiểm khớp trong `make check` (qua `util/test_bootprotogen.py`) | Một nguồn duy nhất | Đóng |
| TBD-BOOT-006 | Chưa quyết | Phản hồi của ROM với ghi và địa chỉ ngoài vùng (`SLVERR`) | Hợp đồng ROM | Khi viết `bootrom` |
| TBD-BOOT-007 | Chưa quyết | Manifest `bootrom.yml` và danh sách cổng | Một nguồn duy nhất | Khi viết `bootrom` |
| TBD-BOOT-008 | Chưa quyết | Guide kiểu mã C cho `fw/`. Hiện tuân theo: C11, `-Wall -Wextra -Werror`, tên `snake_case`, macro `UPPER_CASE`, hằng giao thức trong `boot_proto.h`, không chép tay địa chỉ thanh ghi | Chuẩn mã | Khi chốt guide |
| TBD-BOOT-009 | Chưa quyết | Khởi tạo M9K bằng `$readmemh` hay MIF, và cập nhật nội dung không tổng hợp lại (`quartus_cdb --update_mif`) chưa kiểm ở 24.1 | Tốc độ vòng lặp phát triển | Kiểm ở lần tổng hợp SoC đầu |
| TBD-BOOT-010 | Đã chốt một phần (D102) | `util/fw_mutate.py` chạy mutant trên harness máy chủ (19 mutant, 18 bị bắt, 1 tương đương); chưa có mutation ở mức mô phỏng SoC | Kiểm chứng | Khi có bench SoC |
| TBD-BOOT-011 | Chưa quyết | `fw/common/soc_map.h` viết tay theo bản đồ địa chỉ của BLK-SOC-001 (TBD-SOC-002); phải sinh từ `top_*.yml` khi có | Một nguồn duy nhất | Khi có `top_*.yml` |
| TBD-BOOT-012 | Chưa quyết | Chưa kiểm trên SoC: `selftest` (cluster đường CPU, TIMER, `mcycle`), `crt0` (ghi `mtvec`, `mcountinhibit`), byte store của bootloader qua OBI→AXI, FIFO RX 16 byte ở 115200 baud | Kết quả mục 15 | Khi có mô phỏng SoC |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| BootROM | Bộ nhớ chỉ đọc chứa mã chạy đầu tiên sau reset |
| Bootloader | Chương trình trong ROM chọn nguồn và nạp ảnh |
| Ảnh (image) | Nhị phân chương trình kèm header để nạp |
| Ứng dụng nhúng | Chương trình đặt sẵn trong ROM, chạy tại chỗ |
| XIP | Execute In Place, chạy mã trực tiếp từ ROM |
| `BootRam` | Vùng đỉnh SRAM dành cho stack và dữ liệu bootloader |
| Bàn giao JTAG | Debugger ghi `SCRATCH0 = JTAG_HANDOFF` và `SCRATCH1 = entry` để bootloader nhảy tới ảnh đã ghi |
| CRC32 | CRC-32/ISO-HDLC, trùng `zlib.crc32` |
| `SCRATCH0/1` | Hai thanh ghi của SYSCTRL sống qua reset hệ thống |

# Tài liệu làm cơ sở cho template

1. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide (`docs/references/style_guides/lowrisc/`, commit `854db0b`).
2. Template đặc tả tham khảo của đồ án (`docs/templates/spec/`, D21) và khung BLK (`docs/templates/blk/BLK_TEMPLATE.md`).
3. Quyết định về manifest IP (D24) và mô tả thanh ghi (D25) trong `notes/decisions.md`.
