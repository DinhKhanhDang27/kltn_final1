---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "sysdbg"
subtitle: "Debug CPU qua JTAG: DTM của đồ án + Debug Module riscv-dbg, cổng slave và SBA master"
doc_id: "BLK-SYSDBG-001"
version: "0.2"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "sysdbg_dtm (top trong manifest); sysdbg (top đầy đủ, ngoài manifest, xem TBD-001)"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/sysdbg/sysdbg.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo đặc tả theo template BLK (D47, D53, D54, D72-D76): DTM, top, bộ bọc FPGA, kiểm chứng DTM trong flow (11 test x 2 cấu hình x 2 simulator, mutation 23/23), kiểm chứng DM/SBA và đường vjtag ngoài flow"
  - version: "0.2"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Vẽ lại sơ đồ khối bằng util/diagram (D82)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `sysdbg`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mỗi yêu cầu bắt buộc có mã `REQ-<NHÓM>-NNN` cố định và một phương pháp kiểm chứng.

**Mã định danh dùng trong tài liệu:** `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `WF` waveform · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST` test · `SVA` assertion · `COV` coverage · `MUT` mutant · `ASM` giả định · `DEP` phụ thuộc · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

**Phạm vi đợt này (D54):** RTL, mô phỏng, đủ tài liệu. **Chưa** nối Ibex và crossbar (slave `0x1A11_0000`, master SBA M3: cần adapter AXI↔mem của pulp `axi`, phụ thuộc bước vendor AXI), **chưa** thử OpenOCD/gdb, **chưa** chạy Quartus (phiên chính tổng hợp một lượt sau khi gộp các ngoại vi).

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

SYSDBG cho phép debug chương trình trên Ibex bằng gdb/OpenOCD khi bring-up (D47): dừng/chạy CPU, đọc ghi thanh ghi, đọc ghi bộ nhớ hệ thống khi CPU đang chạy. Cấu hình ASIC bỏ khối này. Hành vi quan sát được: (1) debugger quét IDCODE/DTMCS/DMI theo Debug Spec 0.13.2 mục 6.1; (2) `dmcontrol.haltreq` đưa `debug_req_o` lên và hart báo đã dừng qua cổng slave; (3) `resumereq` cho hart chạy lại; (4) `ndmreset` phát `ndmreset_o` tới SYSCTRL mà không reset DM; (5) System Bus Access đọc/ghi từng word/half/byte qua cổng master.

**Bao gồm:** `sysdbg_dtm` (DTM di động, RTL của đồ án); top `sysdbg` (DTM + `dm_top` vendor, cổng slave, cổng SBA); bộ bọc FPGA `sysdbg_vjtag_altera` và mô hình mô phỏng `sld_virtual_jtag`. **Không bao gồm:** Debug Module (mã vendor `riscv-dbg`, D72), TAP JTAG đầy đủ (dự phòng, dùng `dmi_jtag_tap` của upstream), mã nối vào Ibex, crossbar, adapter AXI (ghép SoC), CLINT/PLIC, hỗ trợ trigger module/authentication (upstream không có).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | Secure Video Provenance SoC, cấu hình FPGA (DE2-115). ASIC bỏ khối này (D47) |
| Công nghệ / thư viện | FPGA: EP4CE115F29C7 (D7), `sld_virtual_jtag` của Quartus 24.1. ASIC: không có |
| Chế độ hoạt động và tải | Tốc độ TCK vài MHz (USB-Blaster), `clk_i` = `clk_sys` 50 MHz (D27); TCK chậm hơn `clk_i` |
| Bối cảnh bảo mật / đặc quyền | Cổng debug truy cập toàn bộ bộ nhớ hệ thống, không có authentication (xem mục Bảo mật) |
| Phụ thuộc bên ngoài | `vendor/riscv_dbg` (riscv-dbg `643607e`, common_cells `fifo_v3`), primitive `sld_virtual_jtag` (Quartus) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | JTAG DTM theo Debug Spec 6.1: IDCODE, DTMCS, DMI, BYPASS | Bắt buộc | Luôn có | REQ-FUNC-001…008 |
| FEAT-002 | Giao diện quét di động (không TAP) và CDC TCK↔`clk_i` | Bắt buộc | Luôn có | REQ-IF-001, REQ-NFR-001 |
| FEAT-003 | Run-control: halt, resume, `ndmreset`, `dmactive` | Bắt buộc | Top `sysdbg` | REQ-FUNC-009…011 |
| FEAT-004 | Abstract command, data0/1, program buffer, debug ROM qua cổng slave | Bắt buộc | Top `sysdbg` | REQ-FUNC-012, 013 |
| FEAT-005 | System Bus Access 8/16/32 bit (readonaddr, readondata, autoincrement, lỗi) | Bắt buộc | Top `sysdbg` | REQ-FUNC-014…017 |
| FEAT-006 | Đường FPGA: `sld_virtual_jtag` qua USB-Blaster | Bắt buộc (FPGA) | Chỉ FPGA | REQ-FUNC-018 |
| FEAT-007 | Phương án dự phòng: `dmi_jtag_tap` upstream ra header GPIO | Tùy chọn | Chưa làm | TBD-004 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | OpenOCD nói chuyện với DM | IDCODE/DTMCS/DMI đúng chuẩn, `idle`, `dmistat` đúng để OpenOCD tự chỉnh số chu kỳ nghỉ | `abits = 7`, `idle = 1`, `version = 1` | OpenOCD không nhận ra hoặc lặp lỗi "busy" | REQ-FUNC-001…006 | REF-001 §6.1 |
| FEAT-003 | gdb: `halt`, `continue`, breakpoint, `monitor reset` | `debug_req_o` mức, trạng thái halted/resumeack đúng | halt < 1 ms | Không dừng được CPU | REQ-FUNC-010, 011 | REF-001 §3.5, §3.12 |
| FEAT-005 | Đọc/ghi SDRAM, UART bằng debugger khi CPU chạy | SBA 32 bit liên tục, autoincrement | tới vài trăm KB/s qua JTAG | Phải dừng CPU mới xem được bộ nhớ | REQ-FUNC-014…017 | REF-001 §3.10 |
| FEAT-006 | Debug không tốn chân GPIO | `sld_virtual_jtag` qua cáp nạp có sẵn | – | Cần đầu dò ngoài | REQ-FUNC-018 | D47, D53 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | RISC-V External Debug Support 0.13.2, `docs/references/specs/riscv-debug-spec-0.13.2.pdf` (tải 2026-12-14 từ riscv.org; file ghi "0.13.2, 2019-03-22, commit d5029366"; SHA-256 `f203abb9…8ede1`) | §3 (DM), §6.1 (JTAG DTM), phụ lục A.2 (execution-based) | Thẩm quyền cho DTM và hành vi DM |
| REF-002 | `pulp-platform/riscv-dbg` `643607e`, `docs/references/opensource/riscv_dbg/SPEC.md` (VND-RISCVDBG-001) | `dm_top` | Hiện thực DM; không sửa |
| REF-003 | Quartus Prime Lite 24.1: `libraries/megafunctions/sld_virtual_jtag.v` | Danh sách cổng, tham số | Cơ sở cho bộ bọc và mô hình mô phỏng |
| REF-004 | IEEE 1149.1-2013 (không có trong repo; chỉ tham chiếu qua REF-001 §6.1.1) | TAP, Capture/Shift/Update-DR | Không tải được tài liệu trả phí; chỉ dùng các khái niệm đã được REF-001 nhắc lại |

## Nguồn sự thật và xử lý mâu thuẫn

1. REF-001 quy định hành vi DTM/DM; mô hình trong test viết theo REF-001, không theo RTL.
2. Quyết định đã chốt: D47, D53, D54, D72–D76 trong `notes/decisions.md`.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: manifest `rtl/sysdbg/sysdbg.yml` (D24). Hiện manifest chỉ có `sysdbg_dtm`; bảng cổng của top `sysdbg` ở mục dưới lấy từ `rtl/sysdbg/sysdbg.sv`.
5. Thanh ghi: IP không có thanh ghi APB; thanh ghi DM/DTM do chuẩn REF-001 quy định, không khai báo lại.
6. Mâu thuẫn được giải bằng một quyết định ghi vào `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| RISC-V Debug Spec | 0.13.2, "with JTAG DTM" | DTM (`sysdbg_dtm`) + DM (vendor) | System Bus Access có; abstract command Access Register có; progbuf 8 từ | DTM không có TAP bên trong: nhận trạng thái quét từ bên ngoài (REF-001 §6.1 vẫn thỏa ở mức thanh ghi và giao thức DR); chưa kiểm trên board, chưa kiểm bằng OpenOCD. Vendor DM không hỗ trợ trigger, quick access, authentication (theo upstream) |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | DTM **PHẢI** trả IDCODE cấu hình được (mặc định `0x15D17DB3`, bit 0 = 1) khi quét IR 0x01, nạp lại ở mỗi Capture-DR | REF-001 §6.1.3 | `sysdbg_dtm` | Mô phỏng, TEST-SYSDBG1.1 |
| REQ-FUNC-002 | DTMCS **PHẢI** có `version = 1`, `abits = AbitsWidth`, `idle = IdleCycles`, `dmistat` = trạng thái dính, các bit còn lại đọc 0; ghi `dmireset` (bit 16) xóa trạng thái dính; ghi bit khác không có tác dụng phụ | REF-001 §6.1.4 | `sysdbg_dtm` | TEST-SYSDBG1.1, 1.4, 1.6 |
| REQ-FUNC-003 | IR 0x1F và mọi IR chưa hiện thực (kể cả 0x00, 0x12…0x17) **PHẢI** chọn BYPASS 1 bit (TDO = TDI trễ 1 nhịp, nạp 0 khi Capture-DR) | REF-001 §6.1.2, §6.1.6 | `sysdbg_dtm` | TEST-SYSDBG1.1 |
| REQ-FUNC-004 | DMI **PHẢI** có bố cục `address[abits+33:34]`, `data[33:2]`, `op[1:0]`; Update-DR với op 1 (đọc) hoặc 2 (ghi) **PHẢI** phát đúng một yêu cầu tới DM (`op`, `addr`, `data`); Capture-DR **PHẢI** trả địa chỉ lệnh trước, dữ liệu kết quả (với lệnh đọc) và trạng thái op | REF-001 §6.1.5 | `sysdbg_dtm` | TEST-SYSDBG1.2, 1.10, 1.11 |
| REQ-FUNC-005 | op 0 (nop) và op 3 (dành riêng) **KHÔNG ĐƯỢC** gửi gì lên DM và **không bao giờ** gây trạng thái bận hay lỗi, kể cả khi còn giao dịch đang bay | REF-001 §6.1.5 | `sysdbg_dtm` | TEST-SYSDBG1.3 |
| REQ-FUNC-006 | Trạng thái op 2 (DM trả lỗi) và 3 (bận) **PHẢI** dính tới `dmireset`; trong khi dính, lệnh DMI mới **PHẢI** bị bỏ qua (không gửi tới DM); bận được ghi nhận khi Capture-DR gặp lệnh đọc chưa xong, hoặc Update-DR với lệnh đọc/ghi khi còn giao dịch đang bay (lệnh mới bị bỏ); lỗi đầu tiên được giữ; sau `dmireset` Capture-DR **PHẢI** trả kết quả của giao dịch trước | REF-001 §6.1.4, §6.1.5 | `sysdbg_dtm` | TEST-SYSDBG1.4, 1.5, 1.6, 1.10 |
| REQ-FUNC-007 | Ghi `dmihardreset` (bit 17) **PHẢI** hủy giao dịch đang bay, xóa trạng thái dính, phát đúng một xung `dmi_rst_no` (1 chu kỳ `clk_i`) và để DTM dùng lại được; phản hồi của DM đến sát lúc hủy **KHÔNG ĐƯỢC** làm lệch bắt tay; ghi cả hai bit thì hard reset thắng | REF-001 §6.1.4 | `sysdbg_dtm` | TEST-SYSDBG1.7, 1.8 |
| REQ-FUNC-008 | Reset nguồn đồng thời hai miền **PHẢI** đưa DTM về trạng thái sạch (IDCODE chọn lại được, không giao dịch, dmistat 0) kể cả khi đang giữa giao dịch | D73 | `sysdbg_dtm` | TEST-SYSDBG1.9 |
| REQ-FUNC-009 | Top `sysdbg` **PHẢI** nối DTM với `dm_top` (`abits = 7`) sao cho IDCODE, DTMCS và các thanh ghi DM đọc/ghi được qua quét; `dmactive_o` phản ánh `dmcontrol.dmactive`; `hartinfo` = {nscratch 2, dataaccess 1, datasize 2, dataaddr 0x380} | REF-001 §3.12.2; D76 | `sysdbg` | TEST-SYSDBG2.1 |
| REQ-FUNC-010 | `dmcontrol.haltreq` **PHẢI** đặt `debug_req_o`; khi hart báo halted qua cổng slave (ghi địa chỉ HALTED), `dmstatus.allhalted/anyhalted` **PHẢI** lên; `resumereq` **PHẢI** đặt cờ RESUME, hart ghi RESUMING thì `allresumeack` lên và `allrunning` lên; `debug_req_o` **PHẢI** xuống khi bỏ haltreq | REF-001 §3.5, §3.12.2, §3.12.3 | `sysdbg` + `dm_top` | TEST-SYSDBG2.2, 2.5 |
| REQ-FUNC-011 | `dmcontrol.ndmreset` **PHẢI** đặt `ndmreset_o` mà không làm `dmactive_o` xuống và không làm mất DTM/DM; `havereset` đặt ở reset nguồn và khi `ndmreset_ack_i` có xung, xóa bằng `ackhavereset` | REF-001 §3.12.3 | `sysdbg` | TEST-SYSDBG2.3 |
| REQ-FUNC-012 | Abstract command khi hart đang chạy **PHẢI** báo `cmderr = 4`; khi hart halted: cờ GO đặt, hart ghi GOING rồi HALTED thì `busy` xuống và `cmderr = 0`; loại lệnh không hỗ trợ báo `cmderr = 2`; exception báo `cmderr = 3`; `data0/1` và progbuf **PHẢI** nhìn thấy được từ cổng slave (hart đọc), và hart ghi `data` (kể cả byte-enable) **PHẢI** đọc lại được qua DMI | REF-001 §3.7, §3.12.6 | `sysdbg` | TEST-SYSDBG2.4 |
| REQ-FUNC-013 | Cổng slave **PHẢI** cấp `slv_gnt_o = 1` cho mọi yêu cầu, `slv_rvalid_o` là xung đúng 1 chu kỳ sau yêu cầu, dữ liệu đọc hợp lệ cùng chu kỳ rvalid; vùng ROM ở `DmBaseAddr + 0x800` **PHẢI** khớp nội dung `debug_rom.sv` (hai scratch); ghi HALTED với mã hart không tồn tại **PHẢI** bị bỏ qua | D76; upstream | `sysdbg` | TEST-SYSDBG2.5 |
| REQ-FUNC-014 | SBA ghi 32 bit: ghi `sbaddress0` rồi `sbdata0` **PHẢI** sinh đúng một giao dịch ghi (`sba_we_o = 1`, địa chỉ, byte-enable `0xF`, dữ liệu) trên cổng master, `sbbusy` xuống khi xong | REF-001 §3.10 | `sysdbg` | TEST-SYSDBG3.1, 3.4 |
| REQ-FUNC-015 | SBA đọc: `sbreadonaddr` đọc khi ghi `sbaddress0`; `sbreadondata` đọc tiếp khi đọc `sbdata0`; dữ liệu đọc đúng với mọi `gnt`/`rvalid` trễ 0…3 chu kỳ | REF-001 §3.10 | `sysdbg` | TEST-SYSDBG3.1, 3.2, 3.4 |
| REQ-FUNC-016 | SBA cỡ 8/16/32 bit **PHẢI** đặt byte-enable và dịch dữ liệu đúng lane; `sbautoincrement` tăng địa chỉ đúng 1/2/4 byte sau mỗi truy cập; `sbcs` đọc ra `sbversion = 1`, `sbasize = 32`, hỗ trợ 8/16/32, không hỗ trợ 64/128 | REF-001 §3.12.18 | `sysdbg` | TEST-SYSDBG3.1, 3.2, 3.4 |
| REQ-FUNC-017 | SBA **PHẢI** báo `sberror = 2` khi bus trả lỗi, `3` khi lệch địa chỉ, `4` khi cỡ không hỗ trợ, `sbbusyerror` khi truy cập lúc đang bận (DM trả DTM_BUSY); trong khi `sberror` khác 0, truy cập mới **KHÔNG ĐƯỢC** được thực hiện cho tới khi xóa bằng ghi 1 | REF-001 §3.12.18 | `sysdbg` | TEST-SYSDBG3.3 |
| REQ-FUNC-018 | Bộ bọc `sysdbg_vjtag_altera` **PHẢI** ánh xạ `tck`, `ir_in`, `tdi`, `virtual_state_cdr/sdr/udr` sang giao diện quét của DTM và `tdo` ngược lại, và nhả reset miền tck đồng bộ với tck | D53, D75 | FPGA | TEST-SYSDBG4.1 (mô hình); biên dịch Quartus chưa chạy (TBD-003) |
| REQ-IF-001 | Giao diện quét `ir_i[4:0]`, `capture_i`, `shift_i`, `update_i`, `tdi_i`, `tdo_o` **PHẢI** theo quy ước: capture/update là xung 1 chu kỳ `clk_tck_i`, `shift_i` mức cao suốt Shift-DR, LSB ra trước | D73 | `sysdbg_dtm` | TEST-SYSDBG1.x (mô hình quét `jtag_scan.py`) |
| REQ-NFR-001 | Yêu cầu, phản hồi và hủy giao dịch **PHẢI** đi qua CDC bắt tay hai pha (toggle + 2 FF); dữ liệu đa bit chỉ đọc khi đã ổn định theo giao thức; **PHẢI** đúng với tỉ lệ chu kỳ TCK / `clk_i` từ 2 tới 11 và pha lệch tùy ý | D73 | `sysdbg_dtm` | TEST-SYSDBG1.11, 1.10 |
| REQ-VND-001 | Mã vendor **PHẢI** giữ nguyên bản upstream (commit ghi trong VND-RISCVDBG-001); mọi tùy biến làm ở `sysdbg.sv` | CLAUDE.md quy tắc 2.3; D72 | `vendor/riscv_dbg` | Kiểm commit/hash; mutation không áp lên vendor |
| REQ-PPA-001 | Fmax của `sysdbg` (miền `clk_i`) **NÊN** ≥ 50 MHz; số LE ghi vào `results/syn_fpga/` | D27 | FPGA | Quartus (TBD-003), chưa đo |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-A7 | FEAT-001, 002 (DTM) | – | `AbitsWidth = 7`, DMI 41 bit | Cấu hình thật (khớp `dm_top`) | Flow: bench `dtm`, config `a7` (Icarus, Verilator) |
| CFG-A5 | FEAT-001, 002 | – | `AbitsWidth = 5`, DMI 39 bit | Kiểm tham số hóa thanh ghi dịch | Flow: bench `dtm`, config `a5` |
| CFG-TOP | FEAT-003, 004, 005 | – | `NrHarts = 1`, `BusWidth = 32` | Top đầy đủ với DM vendor | Ngoài flow: `run_dm_adhoc.py` (Verilator) |
| CFG-FPGA | FEAT-006 | – | `IrWidth = 5`, `InstanceIndex = 0` | Đường USB-Blaster | Ngoài flow: `run_dm_adhoc.py --bench vjtag` |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `u_dtm` (`sysdbg_dtm`) | IDCODE, DTMCS, DMI; trạng thái dính; CDC bắt tay hai pha | Giao diện quét; DMI phẳng valid/ready | `clk_tck_i`/`rst_tck_ni` và `clk_i`/`rst_ni` | Thanh ghi dịch 32/32/(abits+34)/1 bit, addr, data, op, err, 6 toggle/đồng bộ |
| `u_dm` (`dm_top`, vendor) | Debug Module: dmcontrol, abstract command, progbuf, SBA, debug ROM | DMI (`dm::dmi_req_t`), cổng slave, SBA master | `clk_i`/`rst_por_ni` | CSR, progbuf 8 từ, data 2 từ, hàng đợi phản hồi |
| `slv_rvalid_q` (trong `sysdbg`) | Tạo `rvalid` trễ 1 chu kỳ cho cổng slave | `slv_req_i` | `clk_i`/`rst_por_ni` | 1 FF |
| `sysdbg_vjtag_altera` | Bọc primitive `sld_virtual_jtag`, nhả reset tck đồng bộ | `tck`, `ir_in`, `tdi`, cdr/sdr/udr, `tdo` | `clk_tck_o` | 2 FF |

## Block diagram

![SYSDBG — vẽ cho đồ án từ `rtl/sysdbg/sysdbg.sv` và `rtl/sysdbg/sysdbg_dtm.sv` (nguồn docs/ip/sysdbg/sysdbg_block.dgm.yml)](sysdbg_block.svg){width=100%}

## Giao dịch và luồng dữ liệu

1. Debugger (qua USB-Blaster) ghi IR ảo, quét DR. `sld_virtual_jtag` phát `cdr/sdr/udr` và `tck`; DTM dịch dữ liệu LSB trước.
2. Update-DR của DMI với op đọc/ghi: DTM chốt `addr/data/op`, đảo `req_tog`; miền `clk_i` thấy toggle sau 2 FF, giữ `dmi_req_valid_o` tới khi `dm_top` nhận (`dmi_req_ready_i`).
3. `dm_top` trả `dmi_resp` (data, resp); miền `clk_i` chốt vào `rsp_data/rsp_resp`, đảo `rsp_tog`; miền tck thấy toggle, nạp dữ liệu (lệnh đọc) và ghi nhận lỗi/bận.
4. Capture-DR kế tiếp trả `{address, data, op}`.
5. Run-control: `dm_csrs` -> `dm_mem` đặt `debug_req_o`; hart (Ibex, sau này) đọc/ghi vùng debug qua cổng slave; SBA: `dm_sba` -> cổng master.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Có tối đa một giao dịch DMI đang bay; `req_tog` chỉ đảo khi `inflight_q = 0` và `err_q = 0` | TEST-SYSDBG1.5, M10 |
| INV-002 | `dmi_req_valid_o` chỉ lên ở trạng thái `StReq`; `addr_q/data_q/op_q` không đổi khi valid lên | Xem xét mã; TEST-SYSDBG1.x (so khớp yêu cầu DM nhận) |
| INV-003 | `dmi_resp_ready_o = 1` luôn; phản hồi mồ côi không đảo `rsp_tog` | M20, M21 |
| INV-004 | `err_q` chỉ đổi 0 → {2,3} (một lần) hoặc về 0 bởi `dmireset`/`dmihardreset`/reset | TEST-SYSDBG1.6, 1.7, 1.10 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-SCAN | Giao diện quét di động (D73) | Sink | Vào + `tdo_o` ra | `clk_tck_i` | Bắt buộc | Mọi cấu hình |
| IF-DMI | DMI phẳng valid/ready (manifest) | Manager | Ra yêu cầu, vào phản hồi | `clk_i` | Bắt buộc | `sysdbg_dtm` |
| IF-SLV | Bộ nhớ req/gnt/rvalid (D76) | Subordinate | Vào | `clk_i` | Bắt buộc | CFG-TOP |
| IF-SBA | Bộ nhớ req/gnt/rvalid + err (D76) | Manager | Ra | `clk_i` | Bắt buộc | CFG-TOP |
| IF-DBG | `debug_req_o`, `ndmreset_o`, `ndmreset_ack_i`, `dmactive_o` | Source/sink | Ra/vào | `clk_i` | Bắt buộc | CFG-TOP |

## Danh sách cổng đầy đủ

`sysdbg_dtm` (top của manifest):

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_tck_i` | vào | 1 | TCK của bộ quét | TCK | Clock | – | – | Mọi cấu hình |
| `rst_tck_ni` | vào | 1 | Reset miền quét, mức thấp, bất đồng bộ | TCK | Reset | – | Đặt cùng `rst_ni` | Mọi cấu hình |
| `ir_i` | vào | 5 | IR hiện hành | TCK | Dữ liệu | – | Ổn định quanh capture/shift/update | Mọi cấu hình |
| `capture_i` | vào | 1 | Xung Capture-DR | TCK | Điều khiển | 0 | 1 chu kỳ TCK | Mọi cấu hình |
| `shift_i` | vào | 1 | Mức Shift-DR | TCK | Điều khiển | 0 | Cao suốt Shift-DR | Mọi cấu hình |
| `update_i` | vào | 1 | Xung Update-DR | TCK | Điều khiển | 0 | 1 chu kỳ TCK | Mọi cấu hình |
| `tdi_i` | vào | 1 | Dữ liệu vào | TCK | Dữ liệu | – | Lấy mẫu mỗi sườn lên khi shift | Mọi cấu hình |
| `tdo_o` | ra | 1 | Dữ liệu ra (LSB thanh ghi chọn) | TCK | Dữ liệu | LSB của IDCODE | Đổi sau sườn lên TCK | Mọi cấu hình |
| `clk_i` | vào | 1 | Clock miền Debug Module | `clk_i` | Clock | – | – | Mọi cấu hình |
| `rst_ni` | vào | 1 | Reset nguồn miền DM, mức thấp | `clk_i` | Reset | – | – | Mọi cấu hình |
| `dmi_req_valid_o` | ra | 1 | Có yêu cầu DMI | `clk_i` | Handshake | 0 | Giữ tới `ready` | Mọi cấu hình |
| `dmi_req_ready_i` | vào | 1 | DM nhận yêu cầu | `clk_i` | Handshake | – | – | Mọi cấu hình |
| `dmi_req_addr_o` | ra | `AbitsWidth` | Địa chỉ DMI | `clk_i` | Dữ liệu | 0 | Ổn định khi valid | Mọi cấu hình |
| `dmi_req_data_o` | ra | 32 | Dữ liệu ghi | `clk_i` | Dữ liệu | 0 | Ổn định khi valid | Mọi cấu hình |
| `dmi_req_op_o` | ra | 2 | 1 đọc, 2 ghi | `clk_i` | Dữ liệu | 0 | Ổn định khi valid | Mọi cấu hình |
| `dmi_resp_valid_i` | vào | 1 | DM có phản hồi | `clk_i` | Handshake | – | – | Mọi cấu hình |
| `dmi_resp_ready_o` | ra | 1 | Luôn 1 | `clk_i` | Handshake | 1 | – | Mọi cấu hình |
| `dmi_resp_data_i` | vào | 32 | Dữ liệu phản hồi | `clk_i` | Dữ liệu | – | Hợp lệ khi `resp_valid` | Mọi cấu hình |
| `dmi_resp_resp_i` | vào | 2 | 0 OK, 2 lỗi, 3 bận | `clk_i` | Dữ liệu | – | Hợp lệ khi `resp_valid` | Mọi cấu hình |
| `dmi_rst_no` | ra | 1 | Xung mức thấp 1 chu kỳ khi hủy giao dịch (xóa hàng đợi phản hồi của DM) | `clk_i` | Reset đồng bộ | 1 | – | Mọi cấu hình |

Top `sysdbg` (ngoài manifest): `clk_i`, `rst_por_ni`, `clk_tck_i`, `rst_tck_ni`, `ir_i[4:0]`, `capture_i`, `shift_i`, `update_i`, `tdi_i`, `tdo_o` (như trên); `debug_req_o`, `ndmreset_o`, `dmactive_o` ra, `ndmreset_ack_i` vào; cổng slave: `slv_req_i`, `slv_we_i`, `slv_addr_i[31:0]`, `slv_be_i[3:0]`, `slv_wdata_i[31:0]` vào, `slv_gnt_o`, `slv_rvalid_o`, `slv_rdata_o[31:0]` ra; cổng SBA: `sba_req_o`, `sba_we_o`, `sba_addr_o[31:0]`, `sba_be_o[3:0]`, `sba_wdata_o[31:0]` ra, `sba_gnt_i`, `sba_rvalid_i`, `sba_rdata_i[31:0]`, `sba_err_i` vào. Tham số: `DmBaseAddr` (mặc định `0x1A11_0000`), `IdcodeValue`, `IdleCycles`.

## Hành vi giao thức

- **Quét:** capture, rồi `shift_i` cao đúng L chu kỳ (L = 32 cho IDCODE/DTMCS, `AbitsWidth + 34` cho DMI, bất kỳ cho BYPASS), rồi update. `ir_i` phải ổn định từ trước capture tới sau update.
- **DMI phía DM:** `dmi_req_valid_o` giữ tới `dmi_req_ready_i`; phản hồi nhận bất cứ lúc nào sau đó (`dmi_resp_ready_o = 1`).
- **Slave:** yêu cầu một chu kỳ `slv_req_i`, `slv_gnt_o = 1`; chu kỳ kế `slv_rvalid_o = 1` và `slv_rdata_o` hợp lệ.
- **SBA:** `sba_req_o` giữ tới `sba_gnt_i`; mỗi yêu cầu đúng một phản hồi `sba_rvalid_i` (ít nhất một chu kỳ sau `gnt`), `sba_err_i` hợp lệ cùng `rvalid`.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `debug_req_o` | Mức cao | `haltreq` hoặc nhận yêu cầu halt trong `dm_mem` | Bỏ `haltreq` | – | Cùng `clk_i` | 0 |
| `ndmreset_o` | Mức cao | `dmcontrol.ndmreset = 1` | Ghi 0 | – | Cùng `clk_i` | 0 |
| `dmactive_o` | Mức cao | `dmcontrol.dmactive = 1` | Ghi 0 hoặc reset | – | Cùng `clk_i` | 0 |

Không có ngắt tới PLIC.

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Reset | Bên tích hợp **PHẢI** nối `rst_por_ni` (và `rst_tck_ni`) vào reset nguồn, **KHÔNG** vào `rst_sys_no` của SYSCTRL, để debugger sống qua `ndmreset`; hai reset đặt cùng lúc khi bật nguồn | Đã chốt |
| `ndmreset` | `ndmreset_o` -> SYSCTRL `ndmreset_i`; SYSCTRL **NÊN** phát xung `ndmreset_ack_i` khi reset xong | Đã chốt; chưa nối (D54) |
| Ibex | `debug_req_o` -> `debug_req_i`; `DmHaltAddr = DmBaseAddr + 0x800`, `DmExceptionAddr = DmBaseAddr + 0x808`; cổng slave nối đường data của Ibex tại `0x1A11_0000`/4 KB | Chưa nối (TBD-006) |
| Crossbar | Cổng SBA là M3 của crossbar (adapter AXI↔mem) | Chưa nối (TBD-006) |
| TCK | TCK **PHẢI** chậm hơn `clk_i` (khuyến nghị TCK ≤ `clk_i`/2); USB-Blaster vài MHz so với 50 MHz | Đã chốt |
| Watchdog | `wdt_pause_i` của TIMER nối debug mode của Ibex (D51) | Ghép SoC |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 | Bất đồng bộ với TCK | Không gating |
| CLK-TCK | `clk_tck_i` | Lên | vài MHz (≤ `clk_i`/2) | `sld_virtual_jtag` (cáp USB-Blaster) | Bất đồng bộ với CLK-SYS; chỉ chạy khi có truy cập JTAG | Do cáp |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| CDC-001 | TCK → CLK-SYS | `req_tog_q` | Toggle + 2 FF (`req_sync_q`) | TEST-SYSDBG1.11 |
| CDC-002 | TCK → CLK-SYS | `clr_tog_q` | Toggle + 2 FF (`clr_sync_q`), FSM chờ 2 chu kỳ để mọi toggle yêu cầu phát trước đã sang | TEST-SYSDBG1.7, 1.8 |
| CDC-003 | CLK-SYS → TCK | `rsp_tog_q` | Toggle + 2 FF (`rsp_sync_q`) | TEST-SYSDBG1.11 |
| CDC-004 | CLK-SYS → TCK | `ack_tog_q` | Toggle + 2 FF (`ack_sync_q`) | TEST-SYSDBG1.7 |
| CDC-005 | TCK → CLK-SYS | `addr_q`, `data_q`, `op_q` (đa bit) | Không đồng bộ riêng: chỉ đọc sau khi toggle yêu cầu đã qua 2 FF (dữ liệu đã ổn định theo giao thức) | TEST-SYSDBG1.10, 1.11 |
| CDC-006 | CLK-SYS → TCK | `rsp_data_q`, `rsp_resp_q` (đa bit) | Như CDC-005, chiều ngược | TEST-SYSDBG1.10, 1.11 |

Chưa có công cụ kiểm CDC tĩnh; đúng đắn dựa vào quy tắc giao thức, mô phỏng với 7 tỉ lệ/pha và rà soát.

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-DM | `rst_ni` (`rst_por_ni` ở top) | Mức thấp | Bất đồng bộ đặt và nhả | Miền DM của DTM, toàn `dm_top` | Cùng lúc với RST-TCK | Trạng thái nghỉ |
| RST-TCK | `rst_tck_ni` | Mức thấp | Bất đồng bộ; với `sysdbg_vjtag_altera` nhả đồng bộ vào TCK (2 FF) | Miền TCK của DTM | Sau 2 sườn TCK | IDCODE chọn lại được, `err = 0` |

Nếu chỉ một trong hai reset được đặt, bắt tay toggle lệch pha: không hỗ trợ (ASM-003).

## Power intent

Không áp dụng.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `AbitsWidth` | Độ rộng địa chỉ DMI | 7 | 5, 7 (1…7 về nguyên tắc) | bit | `dm_top` dùng 7 | Độ rộng `dmi_req_addr_o`, thanh ghi dịch DMI, `dtmcs.abits` |
| `IdcodeValue` | Giá trị IDCODE | `32'h15D17DB3` | bit 0 = 1 | – | – | `idcode_sr` |
| `IdleCycles` | Gợi ý `dtmcs.idle` | 1 | 0…7 (manifest liệt kê 0, 1, 2, 7) | chu kỳ | – | Trường `idle` của DTMCS |
| `DmBaseAddr` (top `sysdbg`) | Địa chỉ nền vùng debug | `0x1A11_0000` | Khác 0 | byte | Phải khớp Ibex | `DmBaseAddress` của `dm_top` (chọn debug ROM hai scratch) |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| DMI | `AbitsWidth + 34` | `{address, data[31:0], op[1:0]}`, LSB ra trước | – | Không áp dụng |
| DTMCS | 32 | `{14'b0, dmihardreset, dmireset, 1'b0, idle[2:0], dmistat[1:0], abits[5:0], version[3:0]}` | – | – |
| IDCODE | 32 | `{version[3:0], part[15:0], manuf[10:0], 1'b1}` | – | – |
| Địa chỉ DMI tới `dm_top` | 7 | Mở rộng không dấu từ `AbitsWidth` | Zero-extend | – |
| Dữ liệu SBA | 32 | Little-endian, dịch lane theo `sbaccess` và 2 bit địa chỉ thấp | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

**Miền TCK:** biến `err_q` ∈ {0, 2, 3} (dính), `inflight_q` (có giao dịch đang bay), `clrwait_q` (đang chờ DM xác nhận hủy).

| Sự kiện (trong 1 chu kỳ TCK) | Điều kiện | Tác dụng |
|---|---|---|
| Phản hồi tới (`rsp_tog` đã sang) | `inflight_q`, không `clrwait_q` | `inflight_q ← 0`; lệnh đọc: `data_q ← rsp_data`; `resp = 2` → lỗi; `resp = 3` → bận |
| Phản hồi tới | không `inflight_q` (mồ côi) | Chỉ căn lại pha toggle |
| Capture-DR của DMI | `inflight_q` và lệnh trước là đọc | Báo bận dính, status = 3 |
| Update-DR của DMI, op ∈ {1, 2} | `err_q ≠ 0` | Bỏ qua |
| | `inflight_q` | Bận dính, lệnh bị bỏ |
| | còn lại | Chốt `addr/data/op`, `inflight_q ← 1`, đảo `req_tog` |
| Update-DR của DTMCS, bit 16 | – | `err_q ← 0` |
| Update-DR của DTMCS, bit 17 | – | `err_q ← 0`, `inflight_q ← 1`, `clrwait_q ← 1`, đảo `clr_tog` |
| `ack` tới | `clrwait_q` | `clrwait_q ← 0`, `inflight_q ← 0` |

**Miền `clk_i`:** FSM `StIdle → StReq → StWait → StIdle`; sự kiện hủy từ mọi trạng thái → `StClr0 → StClr1 → StIdle` (xung `dmi_rst_no` thấp 1 chu kỳ ở bước vào, `req_seen ← req_sync` và đảo `ack_tog` ở `StClr1`).

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Update-DR DMI, op = 2 | Gửi ghi tới DM | `resp` về, trạng thái cập nhật | ~2 chu kỳ TCK (sync) + vài chu kỳ `clk_i` |
| OP-002 | Update-DR DMI, op = 1 | Gửi đọc tới DM | Capture-DR kế tiếp trả dữ liệu | như trên |
| OP-003 | Ghi DTMCS bit 16 | `dmireset` | `err_q = 0` | 1 chu kỳ TCK |
| OP-004 | Ghi DTMCS bit 17 | `dmihardreset` | Hủy giao dịch, xung `dmi_rst_no` | ≈ 4 chu kỳ `clk_i` + 2 chu kỳ TCK |
| OP-005 | `dmcontrol.haltreq = 1` | Halt hart | `debug_req_o`; hart ghi HALTED | tùy hart |
| OP-006 | `dmcontrol.resumereq = 1` | Resume hart | Cờ RESUME, hart ghi RESUMING | tùy hart |
| OP-007 | Ghi `sbdata0` hoặc `sbaddress0` (readonaddr) | Truy cập bus | `sbbusy` lên rồi xuống | theo `gnt`/`rvalid` |

## Hành vi theo cycle

Chưa có waveform WaveDrom (`doc/wf/`). Trình tự cycle đã được kiểm bằng mô phỏng; thời gian giữa Update-DR và Capture-DR cần ≥ độ trễ CDC (xem OP-001): mô hình quét nghỉ `IDLE` chu kỳ TCK sau mỗi quét. Giá trị `dtmcs.idle = 1` là gợi ý; OpenOCD tăng số chu kỳ nghỉ khi thấy `dmistat = 3`.

## Phân xử, đệm và thông lượng

Một giao dịch DMI tại một thời điểm; không đệm. Thông lượng bị giới hạn bởi tốc độ TCK và số chu kỳ nghỉ, không phải bởi DTM. Hàng đợi phản hồi 2 phần tử nằm trong `dm_csrs` (vendor).

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| MEM-001 | Debug ROM (vendor) | 20 × 64 bit | 1 đọc | 1 chu kỳ | – | Hằng | Không | `debug_rom.sv` |
| MEM-002 | progbuf, data (vendor) | 8 × 32, 2 × 32 bit | CSR | – | byte-enable (data) | 0 | Không | `dm_csrs`, `dm_mem` |

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Không áp dụng: IP không có thanh ghi APB. Thanh ghi DTM (IDCODE, DTMCS, DMI) và DM (`dmcontrol` 0x10, `dmstatus` 0x11, `hartinfo` 0x12, `abstractcs` 0x16, `command` 0x17, `data0/1` 0x04/0x05, `progbuf0..` 0x20, `sbcs` 0x38, `sbaddress0` 0x39, `sbdata0` 0x3C, `haltsum0` 0x40) do REF-001 §3.12 và §6.1 quy định; bản đồ DM thực tế xem `vendor/riscv_dbg/riscv_dbg/doc/debug-system.md`. Không có file `rtl/sysdbg/sysdbg_regs.yml` và không có header C sinh tự động (không áp dụng).

## Trình tự lập trình

1. Ghi IR ảo (`sld_virtual_jtag`) = 0x01, đọc IDCODE; = 0x10, đọc DTMCS (`abits`, `idle`).
2. IR = 0x11; ghi DMI `dmcontrol = 1` (`dmactive`); đọc `dmstatus` (version 2, authenticated 1).
3. Halt: `dmcontrol = 0x80000001`; chờ `dmstatus.allhalted`; bỏ haltreq (`dmcontrol = 1`).
4. Resume: `dmcontrol = 0x40000001`; chờ `allresumeack`.
5. SBA: `sbcs.sbaccess = 2`; ghi `sbaddress0`, rồi `sbdata0` (ghi) hoặc đặt `sbreadonaddr` rồi đọc `sbdata0`; kiểm `sberror`.
6. Khi DTM báo `dmistat = 3`: ghi DTMCS `dmireset` và tăng số chu kỳ nghỉ.

## Kết nối thanh ghi với thiết kế

DTMCS.dmistat ← `err_q`; DTMCS.idle ← `IdleCycles`; DTMCS.abits ← `AbitsWidth`; DMI.op (đọc) ← `err_q` hoặc bận tại Capture-DR; DMI.data (đọc) ← `data_q` (chốt từ `rsp_data`).

## Hành vi truy cập bus

Truy cập DMI luôn hoàn tất; không có `PSLVERR`. Lỗi biểu diễn bằng op = 2/3 (DTM) và `cmderr`, `sberror`, `sbbusyerror` (DM). Cổng slave không có lỗi (`gnt` luôn 1); địa chỉ ngoài vùng của DM đọc ra 0 theo `dm_mem`.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | DM trả `resp = 2` | op = 2 dính, `dmistat = 2`, lệnh sau bị bỏ | Không | `dmireset` | Xóa |
| ERR-002 | Lệnh đọc chưa xong ở Capture-DR hoặc lệnh mới khi bận | op = 3 dính, `dmistat = 3`; lệnh mới bị bỏ | Không | `dmireset`, tăng chu kỳ nghỉ | Xóa |
| ERR-003 | Giao dịch không bao giờ hoàn tất | DTM kẹt bận | Không | `dmihardreset` | Xóa |
| ERR-004 | `cmderr` (1 bận, 2 không hỗ trợ, 3 exception, 4 halt/resume) | `abstractcs.cmderr` | Không | Ghi 1 vào `abstractcs.cmderr` | Xóa |
| ERR-005 | `sberror` 2/3/4, `sbbusyerror` | `sbcs` | Không | Ghi 1 | Xóa |

# Hiệu năng, công suất và diện tích

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | LE / Fmax (FPGA) của `sysdbg` và `sysdbg_dtm` | Fmax ≥ 50 MHz | EP4CE115F29C7, Slow 85C | Quartus | **Chưa đo** (TBD-003) | Mục tiêu |
| PPA-002 | Độ trễ DMI: Update-DR → có kết quả ở Capture-DR | ≤ 2 chu kỳ TCK + ~6 chu kỳ `clk_i` | Mô phỏng | Mô hình quét | Chưa đo riêng; mọi test đạt với nghỉ 8 chu kỳ TCK (TCK = 4 chu kỳ `clk_i`) | Mục tiêu |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22). `make lint IP=sysdbg` sạch: Verilator `-Wall` (waiver `lint/sysdbg.vlt`), Icarus elaborate, Verible, định dạng — chỉ áp dụng cho `sysdbg_dtm.sv` (trong manifest). `sysdbg.sv` và file FPGA đã được kiểm riêng: Verilator `-Wall` (cùng waiver, có mã vendor) sạch, Verible lint và format sạch (trừ mô hình `sld_virtual_jtag_sim.sv` cố ý theo tên primitive, waiver `lint/sysdbg.vbw`). `sysdbg.sv` dùng AUTO (`util/vauto.sh`) cho instance `u_dtm`; instance `dm_top` nối tay vì mã vendor không nằm trong thư viện AUTO.

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `sysdbg` | Top | – | `clk_i`, `clk_tck_i` | Mục Cổng |
| `sysdbg_dtm` | DTM | `u_dtm` | `clk_tck_i` + `clk_i` | IF-SCAN, IF-DMI |
| `dm_top` | Debug Module (vendor) | `u_dm` | `clk_i` | DMI, slave, SBA |
| `sysdbg_vjtag_altera` | Bọc `sld_virtual_jtag` (FPGA) | Top FPGA (chưa có) | `clk_tck_o` | IF-SCAN |
| `sld_virtual_jtag` (mô hình) | Chỉ mô phỏng | `u_wrap.u_vjtag` | – | – |

## Giả định tổng hợp

Không latch; reset bất đồng bộ; FSM hai process; không primitive riêng của vendor trong `sysdbg_dtm` và `sysdbg.sv`. `sysdbg_vjtag_altera` dùng primitive Quartus (chỉ FPGA). Các FF đồng bộ hóa (`*_sync_q`) **NÊN** được gắn thuộc tính đồng bộ hóa của Quartus (`SYNCHRONIZER_IDENTIFICATION`) khi tổng hợp: chưa làm (TBD-003).

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Mô hình quét JTAG (`dv/sysdbg/jtag_scan.py`) và DM giả (`DmMock`) cho DTM; DM thật + hart giả + bộ nhớ SBA cho top. Mô hình kỳ vọng viết độc lập theo REF-001.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-SYSDBG1.1 `test_idcode_dtmcs_bypass` | REQ-FUNC-001, 002, 003 | IDCODE nhiều lần; DTMCS các trường; BYPASS với 11 IR; ghi rác | Khớp REF-001 | Có định hướng | CFG-A7, CFG-A5 |
| TEST-SYSDBG1.2 `test_dmi_write_read` | REQ-FUNC-004 | Ghi/đọc các địa chỉ biên (0, max), dữ liệu biên | DM nhận đúng yêu cầu; đọc về đúng | Có định hướng | A7, A5 |
| TEST-SYSDBG1.3 `test_dmi_nop_and_reserved` | REQ-FUNC-005 | nop, op 3, kể cả khi đang bay | Không gửi, không lỗi | Có định hướng | A7, A5 |
| TEST-SYSDBG1.4 `test_busy_sticky_read` | REQ-FUNC-002, 006 | Giữ phản hồi, Capture khi đọc còn bay, `dmireset`, lấy dữ liệu | op = 3 dính; lệnh sau bị bỏ; sau reset có dữ liệu | Có định hướng | A7, A5 |
| TEST-SYSDBG1.5 `test_busy_sticky_update` | REQ-FUNC-006 | Update khi ghi còn bay | Lệnh thứ hai bị bỏ, op = 3 | Có định hướng | A7, A5 |
| TEST-SYSDBG1.6 `test_op_failed_sticky` | REQ-FUNC-002, 006 | DM trả lỗi 2 (ghi, đọc), trả 3; lỗi đầu giữ | op = 2/3 dính; bỏ lệnh; xóa bằng `dmireset` | Có định hướng | A7, A5 |
| TEST-SYSDBG1.7 `test_dmihardreset` | REQ-FUNC-007 | Hủy giao dịch treo; xóa lỗi; hardreset rảnh; cả hai bit | Đúng một xung `dmi_rst_no`; DTM dùng lại được | Có định hướng | A7, A5 |
| TEST-SYSDBG1.8 `test_hardreset_race_response` | REQ-FUNC-007 | Thả phản hồi tại 0…7 chu kỳ quanh lúc hủy | Không lệch bắt tay | Quét tham số | A7, A5 |
| TEST-SYSDBG1.9 `test_reset_midflight` | REQ-FUNC-008 | Reset nguồn giữa giao dịch, đang có lỗi dính | Trạng thái sạch | Có định hướng | A7, A5 |
| TEST-SYSDBG1.10 `test_random_mix` | REQ-FUNC-004…006 | 300 thao tác ngẫu nhiên (nop, đọc, ghi, op 3, `dmireset`, lỗi chèn, độ trễ DM 0…5) | Khớp mô hình giao dịch | Ngẫu nhiên có seed | A7, A5 |
| TEST-SYSDBG1.11 `test_tck_ratio` | REQ-NFR-001 | 7 tổ hợp chu kỳ/pha TCK (2×…11× `clk_i`), 30 giao dịch mỗi tổ hợp | Mọi giao dịch đúng | Quét tham số | A7, A5 |
| TEST-SYSDBG2.1 `test_idcode_dtmcs_through_top` | REQ-FUNC-009 | IDCODE/DTMCS qua top; `dmactive`; `dmstatus`; `hartinfo` | Khớp | Có định hướng | CFG-TOP |
| TEST-SYSDBG2.2 `test_halt_resume` | REQ-FUNC-010 | 2 vòng halt/resume với hart giả | `debug_req_o`, `allhalted`, `allresumeack` đúng | Có định hướng | CFG-TOP |
| TEST-SYSDBG2.3 `test_ndmreset` | REQ-FUNC-011 | `ndmreset`, `ndmreset_ack_i`, `havereset`, `ackhavereset` | Đúng; DM/DTM sống qua | Có định hướng | CFG-TOP |
| TEST-SYSDBG2.4 `test_abstract_and_data` | REQ-FUNC-012 | cmderr 4/2/3; GO/GOING/HALTED; data qua slave; progbuf; byte-enable | Đúng | Có định hướng | CFG-TOP |
| TEST-SYSDBG2.5 `test_slave_port_protocol` | REQ-FUNC-013 | `gnt`, `rvalid`, ROM so với `debug_rom.sv`, HALTED/RESUMING, hart không tồn tại | Đúng | Có định hướng | CFG-TOP |
| TEST-SYSDBG3.1 `test_sba_basic` | REQ-FUNC-014, 015, 016 | `sbcs` mặc định; ghi 32; `sbreadonaddr` | Đúng | Có định hướng | CFG-TOP |
| TEST-SYSDBG3.2 `test_sba_sizes_autoinc` | REQ-FUNC-015, 016 | 8/16/32 bit, lane, autoincrement, `sbreadondata` | Đúng | Có định hướng | CFG-TOP |
| TEST-SYSDBG3.3 `test_sba_errors` | REQ-FUNC-017 | Lỗi bus ghi/đọc, lệch địa chỉ, cỡ 64, bận | `sberror` 2/3/4, `sbbusyerror`; lỗi dính chặn | Có định hướng | CFG-TOP |
| TEST-SYSDBG3.4 `test_sba_random` | REQ-FUNC-014…016 | 60 truy cập ngẫu nhiên, `gnt`/`rvalid` trễ 0…3 | Khớp bộ nhớ mô hình | Ngẫu nhiên có seed | CFG-TOP |
| TEST-SYSDBG4.1 `test_vjtag_path` | REQ-FUNC-018 | Qua bộ bọc + mô hình `sld_virtual_jtag`: BYPASS, IDCODE, DTMCS, ghi/đọc DMI | Đúng | Có định hướng | CFG-FPGA |

## Mô hình tham chiếu và vector chính thức

Không có vector test chính thức cho DTM/DM của RISC-V Debug Spec (chuẩn không kèm vector). Đối chiếu bằng: (a) bố cục bit và quy tắc trong REF-001 §6.1.2–6.1.6, §3.12 (mô hình viết tay trong `dv/`); (b) nội dung debug ROM từ `debug_rom.sv` của upstream; (c) mô hình giao dịch ở TEST-SYSDBG1.10 và bộ nhớ byte ở 3.4. Điều này được ghi rõ vì chuẩn không có vector (CLAUDE.md quy tắc 6). Chưa chạy bộ OpenOCD compliance của upstream.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| – | – | Chưa có SVA và chưa đo coverage mã. Các INV kiểm gián tiếp bằng test và mutation | – |

## Mutation test

Nguồn: `dv/sysdbg/sysdbg_mutants.yml`; chạy `make mutate IP=sysdbg`. Chỉ áp lên `sysdbg_dtm.sv`; **không** áp lên mã vendor.

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| MUT-001 (M1) | `dtmcs.version` = 0 | 1.1 |
| MUT-002 (M2) | `dtmcs.abits` lệch 1 | 1.1 |
| MUT-003 (M3) | `dtmcs.idle` lệch 1 | 1.1 |
| MUT-004 (M4) | `dtmcs.dmistat` luôn 0 | 1.4, 1.5, 1.6, 1.10 |
| MUT-005 (M5) | BYPASS nạp 1 | 1.1 |
| MUT-006 (M6) | IR 0x00 nhận nhầm DTMCS | 1.1 |
| MUT-007 (M7) | Capture-DR không báo bận | 1.4 |
| MUT-008 (M8) | Chốt dữ liệu đọc theo lệnh ghi | 1.2, 1.4, 1.6, 1.7, 1.8, 1.9, 1.10, 1.11 |
| MUT-009 (M9) | Không chặn lệnh khi trạng thái dính | 1.4, 1.6, 1.10 |
| MUT-010 (M10) | Phát lệnh khi còn bay | 1.5 |
| MUT-011 (M11) | Bỏ qua phản hồi lỗi | 1.6, 1.7, 1.9, 1.10 |
| MUT-012 (M12) | `dmireset` không xóa | 1.4, 1.5, 1.6, 1.10 |
| MUT-013 (M13) | `dmihardreset` không gửi yêu cầu hủy | 1.7, 1.8 |
| MUT-014 (M14) | `dmihardreset` không xóa lỗi | 1.7 |
| MUT-015 (M15) | Không xung `dmi_rst_no` | 1.7 |
| MUT-016 (M16) | Thanh ghi dịch DMI sai chiều | 1.2…1.11 (mọi test trừ 1.1) |
| MUT-017 (M17) | Trường dữ liệu lệch 1 bit | 1.2…1.11 (mọi test trừ 1.1) |
| MUT-018 (M18) | nop bị coi là lệnh | 1.2, 1.3, 1.10 |
| MUT-019 (M19) | Chỉ ghi (không phải đọc) báo bận | 1.3, 1.4, 1.5 |
| MUT-020 (M20) | Phản hồi mồ côi không căn pha | 1.8 |
| MUT-021 (M21) | `dmi_resp_ready_o = 0` | 1.2…1.11 (mọi test trừ 1.1) |
| MUT-022 (M22) | Địa chỉ DMI không được chốt | 1.2…1.11 (mọi test trừ 1.1) |
| MUT-023 (M23) | IDCODE sai | 1.1, 1.9 |

**Mutant tương đương, đã loại khỏi danh sách:** đổi thứ tự ưu tiên "lỗi thắng bận" khi hai sự kiện rơi vào cùng một chu kỳ TCK. REF-001 không quy định kết quả khi hai trạng thái dính xảy ra cùng lúc (chỉ nói "lỗi đầu tiên được giữ"), nên không có kỳ vọng đúng/sai để test bắt; hành vi được ghi ở D73 và không còn được coi là mutant sống. Cột "Test bắt được" là các test FAIL khi chạy hết bench ở cấu hình `a7` (không dừng sớm), lập bằng script tạm gọi lại `simflow.run_one` trên từng mutant; `make mutate` mặc định dừng ở test FAIL đầu (D48) nên chỉ in số lượng. Mọi mutant bị bắt ngay ở cấu hình `a7`, không cần chạy `a5`.

## Kết quả

Chỉ ghi kết quả đã chạy thật, lấy từ `results/sim/sysdbg/summary.csv` (cột `commit` = commit nền `379960a`, cây làm việc chưa commit lúc chạy; hàng FAIL sớm hơn trong file là các lần chạy dở dang khi phát triển test):

- Flow chuẩn, `make sim IP=sysdbg SUITE=full`: bench `dtm`, 11 test × {`a7`, `a5`} × {Icarus 13.0, Verilator 5.054} = 4 tổ hợp, mỗi tổ hợp 11 PASS / 0 FAIL.
- `make mutate IP=sysdbg`: 23/23 mutant bị bắt.
- Ngoài flow, `dv/sysdbg/run_dm_adhoc.py` (Verilator 5.054): bench `dm` 9/9 PASS (TEST-SYSDBG2.1–2.5, 3.1–3.4); bench `vjtag` 1/1 PASS (TEST-SYSDBG4.1).
- Cổng của bộ bọc kiểm bằng `iverilog -g2012` với `sld_virtual_jtag.v` thật của Quartus 24.1: chỉ thiếu module nội bộ `sld_jtag_endpoint_adapter`, không có lỗi cổng.
- Chưa chạy: Quartus, OpenOCD, board.

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Không áp dụng (FPGA; ASIC bỏ khối này) |
| Clock / reset khi test | `testmode_i` của `dm_top` nối 0 |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns | – | `clk_sys` | `fpga/…` (chưa có) |
| CLK-TCK | `clk_tck_o` (đầu ra primitive) | Sinh ra bởi `sld_virtual_jtag` | ≥ 40 ns (≤ 25 MHz) | – | Không đồng bộ với `clk_sys` | Quartus tự ràng buộc cho `sld_hub`; cần `set_clock_groups -asynchronous` (TBD-003) |

## Ngân sách timing giao tiếp

Mọi đường qua miền được chặn bởi FF đồng bộ (CDC-001…004); đường dữ liệu đa bit (CDC-005, 006) cần `set_false_path` hoặc `set_max_delay` (bảo đảm ≤ 1 chu kỳ nguồn) khi có SDC.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| TBD | `set_clock_groups -asynchronous` | `clk_tck` | – | `clk_i` | – | FPGA | CDC theo giao thức (TBD-003) |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Dùng `sld_hub` tích hợp của Quartus; không chiếm chân; chung cáp với Programmer |
| ASIC (SKY130, OpenLane2) | Không áp dụng; khối bị loại (D47) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Cổng debug cho đọc/ghi mọi bộ nhớ hệ thống (kể cả khóa HMAC trong keyring nếu ánh xạ trên bus) và điều khiển CPU. Không có authentication (upstream không hỗ trợ). Chỉ dành cho bring-up FPGA; **PHẢI** loại khỏi cấu hình ASIC/sản phẩm (D47) | Cấu hình ASIC bỏ khối; khi ghép SoC cân nhắc cổng SBA không với tới vùng keyring |
| Xóa bí mật | Debug không xóa bí mật; `ndmreset` reset hệ thống nhưng không xóa keyring (thuộc IP keyring) | Ghép SoC |
| Độ tin cậy CDC | Dựa trên giao thức bắt tay hai pha và giả định TCK chậm hơn `clk_i` | TEST-SYSDBG1.11 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `sysdbg_dtm` `p_scan`, `p_tdo` | TEST-SYSDBG1.1; MUT-023 | Mô phỏng | A7, A5 | PASS (full, 4 tổ hợp) |
| REQ-FUNC-002 | `sysdbg_dtm` (capture DTMCS) | 1.1, 1.4, 1.6; MUT-001…004 | Mô phỏng | A7, A5 | PASS |
| REQ-FUNC-003 | `sysdbg_dtm` (`sel_*`, `byp`) | 1.1; MUT-005, 006 | Mô phỏng | A7, A5 | PASS |
| REQ-FUNC-004 | `sysdbg_dtm` (shift, update DMI) | 1.2, 1.10, 1.11; MUT-008, 016, 017, 022 | Mô phỏng | A7, A5 | PASS |
| REQ-FUNC-005 | `sysdbg_dtm` (decode op) | 1.3; MUT-018 | Mô phỏng | A7, A5 | PASS |
| REQ-FUNC-006 | `sysdbg_dtm` (`err_q`, `busy_evt`) | 1.4–1.6, 1.10; MUT-007, 009–012, 019 | Mô phỏng | A7, A5 | PASS |
| REQ-FUNC-007 | `sysdbg_dtm` (`clr_*`, `dm_state`) | 1.7, 1.8; MUT-013–015, 020 | Mô phỏng | A7, A5 | PASS |
| REQ-FUNC-008 | `sysdbg_dtm` (reset) | 1.9 | Mô phỏng | A7, A5 | PASS |
| REQ-FUNC-009 | `sysdbg.sv` | 2.1 | Mô phỏng (ngoài flow) | TOP | PASS (adhoc) |
| REQ-FUNC-010 | `sysdbg.sv`, `dm_top` | 2.2, 2.5 | Mô phỏng (ngoài flow) | TOP | PASS (adhoc) |
| REQ-FUNC-011 | `sysdbg.sv`, `dm_top` | 2.3 | Mô phỏng (ngoài flow) | TOP | PASS (adhoc) |
| REQ-FUNC-012 | `dm_top` (vendor) | 2.4 | Mô phỏng (ngoài flow) | TOP | PASS (adhoc) |
| REQ-FUNC-013 | `sysdbg.sv` (`slv_*`), `dm_top` | 2.5 | Mô phỏng (ngoài flow) | TOP | PASS (adhoc) |
| REQ-FUNC-014…017 | `sysdbg.sv`, `dm_top` (`dm_sba`) | 3.1–3.4 | Mô phỏng (ngoài flow) | TOP | PASS (adhoc) |
| REQ-FUNC-018 | `sysdbg_vjtag_altera` | 4.1 | Mô phỏng + iverilog với primitive thật | FPGA | PASS (adhoc); Quartus chưa chạy |
| REQ-IF-001 | `sysdbg_dtm` | 1.x | Mô phỏng | A7, A5 | PASS |
| REQ-NFR-001 | `sysdbg_dtm` (CDC) | 1.10, 1.11 | Mô phỏng | A7, A5 | PASS (không có công cụ CDC tĩnh) |
| REQ-VND-001 | `vendor/riscv_dbg` | – | Đối chiếu tarball/commit | – | Đạt (không sửa); chưa có script kiểm hash |
| REQ-PPA-001 | – | – | Quartus | FPGA | Chưa đo |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | TCK chậm hơn `clk_i` (khuyến nghị ≤ `clk_i`/2) | CDC đúng chỉ khi thỏa | Đã chốt; test 2×…11× |
| ASM-002 | Giả định | Debugger luôn ghi IR ảo trước khi quét DR (IR ảo reset về 0 = BYPASS) | Hành vi sau reset | Mở: kiểm với OpenOCD |
| ASM-003 | Giả định | `rst_ni` và `rst_tck_ni` đặt cùng lúc khi bật nguồn | Pha toggle | Đã chốt (D73) |
| ASM-004 | Giả định | Hart (Ibex) chạy debug ROM theo A.2; đã mô hình hóa bằng hart giả | Mức tin cậy tích hợp | Chưa kiểm với Ibex |
| DEP-001 | Phụ thuộc | `vendor/riscv_dbg` (riscv-dbg, `fifo_v3`) | Mã vendor, D72 | Đã vendor |
| DEP-002 | Phụ thuộc | Primitive `sld_virtual_jtag` (Quartus) | Chỉ FPGA | Có trong Quartus 24.1 |
| D47 | Quyết định | Đưa SYSDBG vào SoC FPGA | Phạm vi | Đã chốt |
| D53 | Quyết định | Hai lớp: DTM di động + bộ bọc `sld_virtual_jtag` | Kiến trúc | Đã chốt |
| D54 | Quyết định | Đợt đầu dừng ở mô phỏng/biên dịch; chưa nối Ibex/crossbar/OpenOCD | Phạm vi | Đã chốt |
| D72–D76 | Quyết định | Vendor, DTM, manifest, vjtag, top | Chi tiết | Đã chốt |
| TBD-001 | Chưa quyết | Flow chưa hỗ trợ mã vendor: (a) `ip_schema.json` cho khai báo file ngoài `rtl/` của IP (vd. khóa `vendor_rtl` hoặc `rtl` cho phép đường dẫn từ gốc repo); (b) `ipgen.discover` quét `vendor/*`; (c) `lint.py` bỏ Verible lint/format và Icarus elaborate cho file vendor (có khóa `sim_only: [verilator]`); (d) `simflow.py mutate` sao chép `vendor` khi manifest dùng; sau đó chuyển `dm_adhoc.f` vào manifest, đổi top thành `sysdbg`, thêm bench `dm` vào `dv/sysdbg/sysdbg_tests.yml` | Chuyển bench `dm` vào flow chuẩn; mutation đã sẵn (chỉ áp DTM) | Cần quyết trước khi ghép SoC (đề xuất sửa `util/`, ngoài phạm vi agent) |
| TBD-002 | Chưa quyết | Schema chưa có phân loại file chỉ-FPGA (`ip_schema.json` không có khóa như `fpga_rtl`) và nguồn `.f` cho Quartus; hiện `fpga/*.sv` nằm ngoài manifest, danh sách ở `dv/sysdbg/vjtag_adhoc.f` | `sysdbg_vjtag_altera` chưa vào `ipgen.py files --format quartus` | Cần quyết (đề xuất khóa `fpga_rtl`) |
| TBD-003 | Chưa quyết | Tổng hợp Quartus (LE, Fmax, thuộc tính đồng bộ hóa, SDC cho TCK), kể cả bản có `sld_virtual_jtag` | PPA-001 | Phiên chính, bước 3 kế hoạch |
| TBD-004 | Chưa quyết | Spike OpenOCD/gdb qua `sld_virtual_jtag` bằng USB-Blaster; nếu không chạy: phương án dự phòng TAP upstream ra header GPIO | Rủi ro chính của D47 | Cần board |
| TBD-005 | Chưa quyết | IDCODE: `ManufId` tạm `0x6D9`, chưa đăng ký JEDEC JEP106 | Chỉ nhận dạng | Thấp |
| TBD-006 | Chưa quyết | Nối Ibex (`debug_req_i`, `DbgTriggerEn`), crossbar (slave `0x1A11_0000`, master M3) và adapter AXI↔mem | Ghép SoC | Sau bước vendor AXI (D54) |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| DTM | Debug Transport Module: nhận lệnh từ debugger, tạo giao dịch DMI |
| DM | Debug Module: điều khiển hart, abstract command, SBA |
| DMI | Debug Module Interface (địa chỉ 7 bit, dữ liệu 32 bit) |
| SBA | System Bus Access |
| TAP | Test Access Port của IEEE 1149.1 |
| Virtual JTAG | `sld_virtual_jtag`: truy cập JTAG ảo qua chuỗi USB-Blaster/`sld_hub` |
| Sticky | Trạng thái dính: giữ tới khi xóa tường minh |
| hart | Luồng thực thi phần cứng (lõi Ibex) |

# Tài liệu làm cơ sở cho template

1. Guide đặt tên và viết mã (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
2. Template khối thiết kế `docs/templates/blk/BLK_TEMPLATE.md`; mẫu `docs/ip/sha256_cluster/sha256_cluster_spec.md`.
3. Quyết định D24 (manifest), D47, D53, D54, D72–D76 trong `notes/decisions.md`.
