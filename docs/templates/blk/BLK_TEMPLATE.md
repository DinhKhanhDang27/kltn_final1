---
# ====================================================================
# KHUNG ĐẶC TẢ THIẾT KẾ KHỐI (BLK) — dùng cho IP CỦA ĐỒ ÁN (mã tài liệu BLK-*).
# Chép thành docs/ip/<ip>/<ip>_spec.md rồi điền. Sinh PDF: make docs
# Quy ước theo quyết định của đồ án: D22 (đặt tên), D24 (manifest), D25 (thanh ghi).
# Placeholder dùng «...». Trường để trống (xóa dòng) sẽ không hiện trên bìa.
# ====================================================================
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "«tên IP»"
subtitle: "«mô tả một dòng»"
doc_id: "BLK-«TÊN»-001"
version: "0.1"
date: "YYYY-MM-DD"
status: "Bản nháp"                     # Bản nháp / Đã review / Phát hành
author:
  - "«người soạn»"
ip_name: "«module top»"
ip_version: "«version trong manifest»"
ip_status: "«status trong manifest: draft / rtl_done / verified / signoff»"
manifest: "rtl/«ip»/«ip».yml"
landscape: true                        # khổ ngang: bảng cổng/yêu cầu rất rộng
revisions:
  - version: "0.1"
    date: "YYYY-MM-DD"
    author: "«người soạn»"
    change: "Tạo tài liệu"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng, DFT và tích hợp vật lý của IP này.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mỗi yêu cầu bắt buộc có mã `REQ-<NHÓM>-NNN` cố định và một phương pháp kiểm chứng.

**Mã định danh dùng trong tài liệu:** `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `WF` waveform · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST` test · `SVA` assertion · `COV` coverage · `MUT` mutant · `ASM` giả định · `DEP` phụ thuộc · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

*IP làm gì, cho ai, trong SoC nào. Liệt kê các hành vi quan sát được.*

**Bao gồm:** *…* **Không bao gồm:** *… (và ai sở hữu phần đó).*

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | *…* |
| Công nghệ / thư viện | *FPGA: EP4CE115F29C7 (D7); ASIC: SKY130 sky130_fd_sc_hd (D13)* |
| Chế độ hoạt động và tải | *…* |
| Bối cảnh bảo mật / đặc quyền | *…* |
| Phụ thuộc bên ngoài | *…* |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | *…* | Bắt buộc | Luôn có | REQ-FUNC-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | *…* | *…* | *…* | *…* | REQ-… | *Dxx / REF-…* |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | *NIST FIPS 180-4; `docs/references/standards/…`* | *§…* | *…* |

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (đúng phiên bản đã khai báo) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/<ip>/<ip>.yml` (D24). Bảng trong tài liệu phải khớp manifest.
5. Thanh ghi: nguồn duy nhất là `rtl/<ip>/<ip>_regs.yml` (D25). Không khai báo lại offset, trường, quyền truy cập hay giá trị reset trong tài liệu này.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`; không đoán, không nới lỏng yêu cầu.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| *AMBA AXI4-Stream* | *IHI0051* | *Subordinate (sink)* | *…* | *Không có* |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | *IP PHẢI …* | *REF-001 §… ; Dxx* | *Mọi cấu hình* | *Mô phỏng, TEST-001* |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-BASE | *FEAT-001…* | *Không có* | *…* | *…* | *Mô phỏng mức khối* |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| *`u_…`* | *…* | *…* | *CLK-SYS / RST-SYS* | *…* |

## Block diagram

*Hình sinh từ `<tên>.dgm.yml` (cạnh spec, docs/ip/<ip>/) bằng `make diagrams` (khung: `docs/templates/diagram/diagram_template.dgm.yml`, ràng buộc: `docs/templates/diagram/STYLE.md`, D82); nhúng bản SVG với đúng `{width=NN%}` do công cụ in ra. Không vẽ tay.*

![*Tên hình — nguồn (vẽ cho đồ án; nguồn `.dgm.yml` cạnh spec)*](../spec/diagram_placeholder.svg){width=75%}

## Giao dịch và luồng dữ liệu

*Một giao dịch đi qua các khối như thế nào, theo thứ tự.*

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | *…* | *SVA-001* |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-MSG | *AXI4-Stream (IHI0051)* | *Sink* | *Vào* | *CLK-SYS* | *Bắt buộc* | *Mọi cấu hình* |

## Danh sách cổng đầy đủ

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | *Clock hệ thống* | CLK-SYS | Clock | – | – | Mọi cấu hình |

## Hành vi giao thức

*Handshake, thứ tự byte, quy tắc giữ valid/data, beat cuối, điều kiện lỗi giao thức.*

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| *Không áp dụng: …* | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| *…* | *Bên tích hợp PHẢI …* | *Đã chốt / TBD-…* |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | *50 MHz (D27)* | *PLL0* | *–* | *Không gating* |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| *Không áp dụng: một miền clock* | | | | |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ đặt, đồng bộ nhả | *Toàn IP* | *Đồng bộ với CLK-SYS* | *…* |

## Power intent

*Không áp dụng / …*

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24). Tên tham số `UpperCamelCase` (D22).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| *`DoubleBuf`* | *…* | *1* | *0, 1* | *–* | *…* | *…* |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| *…* | *32 bit* | *Không dấu, big-endian* | *…* | *Modulo 2^32* |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

*FSM: bảng trạng thái (StIdle, …), điều kiện chuyển, đầu ra theo trạng thái; kèm hình nếu cần.*

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | *…* | *…* | *…* | *… cycle* |

## Hành vi theo cycle

Waveform viết bằng WaveDrom (JSON trong `docs/ip/<ip>/wf/`), sinh SVG để chèn vào tài liệu.

| Mã waveform | Chức năng / thao tác | Kịch bản (thành công / lỗi / biên) | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | *OP-001* | *thành công* | *…* | *`docs/ip/<ip>/wf/wf001.svg`* |

## Phân xử, đệm và thông lượng

*Back-pressure, độ sâu bộ đệm, thông lượng lý thuyết (cycle/đơn vị dữ liệu) và điều kiện đạt được.*

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| *Không áp dụng / …* | | | | | | | | |

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

*`rtl/<ip>/<ip>_regs.yml` (D25), sinh `<ip>_reg_pkg.sv`, `<ip>_reg_top.sv`, `<ip>_regs.h`. Hoặc: "Không áp dụng: IP không có thanh ghi; được cấu hình qua …".*

## Trình tự lập trình

*Khởi tạo, phục vụ ngắt, từng chế độ sử dụng: các bước cho firmware.*

## Kết nối thanh ghi với thiết kế

*Trường nào điều khiển/quan sát tín hiệu nào.*

## Hành vi truy cập bus

*Wait state, lỗi (`PSLVERR`/`SLVERR`), truy cập không thẳng hàng, ghi một phần.*

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | *…* | *…* | *…* | *…* | *…* |

# Hiệu năng, công suất và diện tích

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | *Thông lượng* | *…* | *…* | *cocotb* | *… (commit …)* | *Cứng* |
| PPA-002 | *LE / Fmax (FPGA)* | *…* | *EP4CE115F29C7, Slow 85C* | *Quartus* | *…* | *Mục tiêu* |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng. Wrapper/top dùng Emacs AUTO (`util/vauto.sh`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| *…* | *…* | *top / `u_…`* | *CLK-SYS* | *…* |

## Giả định tổng hợp

*Không latch, reset bất đồng bộ, không dùng primitive riêng của vendor, …*

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-001 | *REQ-FUNC-001* | *…* | *Khớp mô hình / vector chính thức* | *Có định hướng / ngẫu nhiên* | *CFG-BASE* |

## Mô hình tham chiếu và vector chính thức

*Mô hình (`dv/common/…`) và vector (NIST CAVP, RFC…) dùng để đối chiếu (CLAUDE.md, rule 6).*

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| SVA-001 | *Assertion* | *…* | *INV-001* |

## Mutation test

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| MUT-001 | *…* | *TEST-…* |

Nguồn: `dv/<ip>/<ip>_mutants.yml`; chạy `make mutate IP=<ip>`.

## Kết quả

*Chỉ ghi kết quả đã chạy thật (rule 6), lấy từ `results/sim/<ip>/summary.csv` kèm commit.*

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | *…* |
| Clock / reset khi test | *…* |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | *20 ns (50 MHz)* | *…* | *…* | *`syn/<ip>.sdc`* |

## Ngân sách timing giao tiếp

*Đường nào là thanh ghi ở biên, đường tổ hợp vào/ra, ngân sách input/output delay.*

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| *Không có* | | | | | | | |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| *FPGA* | *…* |
| *ASIC (SKY130, OpenLane2)* | *…* |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| *Ranh giới bảo mật, mô hình đe dọa* | *…* | *…* |
| *Xóa bí mật* | *…* | *…* |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | *…* | *TEST-001, SVA-001* | *Mô phỏng* | *CFG-BASE* | *PASS (commit …) / chưa chạy* |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | *…* | *…* | *Mở / đã xác nhận* |
| DEP-001 | Phụ thuộc | *…* | *…* | *…* |
| D«xx» | Quyết định | *(trích từ `notes/decisions.md`)* | *…* | *Đã chốt* |
| TBD-001 | Chưa quyết | *…* | *…* | *Cần quyết trước …* |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| *…* | *…* |

# Tài liệu làm cơ sở cho template

1. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide (`docs/references/style_guides/lowrisc/`, commit `854db0b`).
2. Template đặc tả tham khảo của đồ án (`docs/templates/spec/`, D21).
3. Quyết định về manifest IP (D24) và mô tả thanh ghi (D25) trong `notes/decisions.md`.
