# Quy tắc đặt tên và viết mã — Secure Video Provenance SoC

| | |
|---|---|
| Phiên bản | 1.2 (D83: tên mạng bus; 1.1 D56: hậu tố `_wrapper`; 1.0 duyệt 2026-12-14, D26) |
| Ngày | 2026-12-14 |
| Cơ sở | lowRISC Verilog Coding Style Guide, commit `854db0b` (`docs/references/style_guides/lowrisc/VerilogCodingStyle.md`). Ibex và OpenTitan cũng dùng guide này. |
| Phạm vi | Mọi mã RTL, testbench, script, file cấu hình và tài liệu **của đồ án**. Mã trong `vendor/` giữ nguyên kiểu của upstream. |

Ký hiệu nguồn: **[LR §x]** = lấy từ lowRISC guide, mục x (đã đối chiếu bản gốc). **[ĐA]** = đồ án bổ sung, kèm lý do.

---

## 1. Đặt tên IP và module

| Đối tượng | Quy tắc | Ví dụ | Nguồn |
|---|---|---|---|
| Tên IP | `lower_snake_case`, theo dạng `<chức năng>[_<biến thể>]`, duy nhất trong dự án. **Không** thêm tiền tố dự án vào tên module. | `sha256_core`, `sha256_engine`, `sha256_cluster`, `hmac_keyring`, `axi_dma`, `eth_mac_rgmii`, `udp_rx`, `sdram_ctrl`, `uart`, `gpio`, `rv_timer`, `rv_plic`, `sysctrl` | [LR §Naming] + [ĐA] |
| Top SoC | `top_<cấu hình>` | `top_fpga`, `top_asic` | [ĐA] giống OpenTitan (`top_earlgrey`) |
| Top theo board (có pad, PLL) | `chip_<board>` | `chip_de0nano` | [ĐA] |
| Wrapper | `<ip>_wrapper` (bọc thêm logic, ghép khối, bọc vendor); khi một IP có nhiều wrapper thì `<ip>_<giao-tiếp>_wrapper`. Mọi file dùng Emacs AUTO đều tên `*_wrapper`, trừ module `top:` của manifest IP (giữ tên IP) | `ibex_wrapper`, `sha256_engine_axis_wrapper` | [ĐA] D56; chữ đủ `wrapper` theo cách đặt của lowRISC (`prim_pad_wrapper`) |
| Mạng bus của SoC | `axi_interconnect` (mạng AXI4) và `apb_interconnect` (mạng APB): mỗi mạng một khối, tên **không** có tiền tố dự án và **không** dùng `xbar`. Lớp ghép là `axi_interconnect_wrapper` và `apb_interconnect_wrapper` (bọc `axi_xbar` của pulp, cầu AXI→APB, bộ giải mã). Dùng `interconnect` trong tên, tài liệu và sơ đồ. `axi_xbar` chỉ là tên module vendor bên trong | `axi_interconnect_wrapper`, `apb_interconnect_wrapper` | [ĐA] D83 |
| Package | `<ip>_pkg`; package thanh ghi (sinh tự động) `<ip>_reg_pkg` | `sha256_pkg`, `top_fpga_pkg` | [LR §Package Dependencies] |
| Khối thanh ghi (sinh tự động) | `<ip>_reg_top` | `sha256_cluster_reg_top` | [ĐA] giống OpenTitan |
| Interface SV | `<tên>_if` (chỉ dùng trong DV, RTL tổng hợp không dùng interface) | `axis_if` | [ĐA] verilog-mode, sv2v và Quartus Lite đều xử lý interface kém |
| Manifest IP | `rtl/<ip>/<ip>.yml`, khóa `name` trùng tên thư mục, `version` theo semver | `sha256_engine.yml`, `version: 0.2.0` | [ĐA] D24 |

## 2. File

| Quy tắc | Nguồn |
|---|---|
| Mỗi file `.sv` chứa **một** module hoặc package; tên file trùng tên module (`sha256_core.sv` chứa `module sha256_core`). | [LR §File Extensions] |
| `.sv` = đơn vị biên dịch; `.svh` = file chỉ để `` `include ``. Không dùng `.v` cho mã mới. | [LR §File Extensions] |
| UTF-8 cho comment tiếng Việt, xuống dòng kiểu POSIX, không có tab, không có khoảng trắng cuối dòng, tối đa **100 ký tự/dòng**. | [LR §General File Appearance] |
| Script: `lower_snake_case.{sh,py}`; manifest `<ip>.yml`; file danh sách nguồn (sinh tự động) `<ip>.f`; mô tả thanh ghi `rtl/<ip>/<ip>_regs.yml`; khóa trong YAML viết `lower_snake_case`. | [ĐA] D24, D25 |
| Testbench cocotb: `dv/<ip>/test_<ip>.py`, top HDL (nếu cần) `tb_<ip>.sv`; mô hình tham chiếu `<thuật toán>_model.py`. | [ĐA] |
| Sơ đồ: nguồn `<tên>.dgm.yml` (chữ thường, gạch dưới, `diagram.id` trùng tên file) đặt cạnh tài liệu dùng nó, ví dụ `docs/ip/<ip>/<ip>_block.dgm.yml`; file sinh `<tên>.svg`, `.drawio`, `.png` cùng thư mục, không sửa tay. | [ĐA] D82 |
| Ràng buộc: `<top>.sdc` (timing, dùng chung Quartus/OpenROAD), `<top>.qsf` (pin, Quartus), `config.yaml` (OpenLane). | [ĐA] |

## 3. Cổng và tín hiệu

| Đối tượng | Quy tắc | Ví dụ | Nguồn |
|---|---|---|---|
| Kiểu chữ | `lower_snake_case`, tên mô tả đầy đủ ý nghĩa | `digest_valid`, không viết `dv` | [LR §Signal Naming] |
| Hậu tố chiều cổng | `_i`, `_o`, `_io` | `data_i`, `ready_o` | [LR §Suffixes] |
| Tích cực mức thấp | `_n` đứng **trước** hậu tố chiều, ghép liền không thêm `_` | `rst_ni`, `cs_no` | [LR §Suffixes] |
| Thanh ghi | `_d` (giá trị kế tiếp) / `_q` (đầu ra flop); trễ thêm tầng: `_q2`, `_q3` | `cnt_d`, `cnt_q` | [LR §Suffixes] |
| Clock | Bắt đầu bằng `clk`. Clock chính: `clk_i`; miền khác: `clk_<miền>_i` | `clk_i`, `clk_eth_rx_i`, `clk_vga_i` | [LR §Clocks] |
| Reset | Tích cực mức thấp, bất đồng bộ, `rst_ni`; theo miền: `rst_<miền>_ni` | `rst_ni`, `rst_eth_rx_ni` | [LR §Resets] |
| Tín hiệu khác miền clock | Mang tiền tố của miền | `eth_rx_byte`, `eth_rx_valid` | [LR §Prefixes] |
| Nhóm tín hiệu cùng giao tiếp | Dùng chung tiền tố | `msg_tvalid_i`, `msg_tready_o`, `msg_tdata_i` | [LR §Prefixes] |
| Cùng tín hiệu qua nhiều cấp | Giữ **cùng tên** ở mọi cấp hierarchy | `res_digest` ở mọi cấp | [LR §Hierarchical consistency] |

### 3.1 Giao tiếp bus [ĐA]

| Loại | Quy tắc đặt tên cổng | Ghi chú |
|---|---|---|
| AXI4-Stream | `<vai trò>_t<tên tín hiệu>_<chiều>`, tên tín hiệu theo spec AMBA viết thường | `msg_tvalid_i`, `msg_tdata_i`, `msg_tkeep_i`, `msg_tlast_i`, `msg_tready_o` |
| AXI4 (memory-mapped) | Dùng struct từ `pulp-platform/axi` (D19): `<vai trò>_axi_req_<chiều>` / `<vai trò>_axi_rsp_<chiều>` | Kiểu struct đặt tên `axi_<bus>_req_t`, `axi_<bus>_rsp_t`, sinh bằng macro `AXI_TYPEDEF_*` |
| APB | Struct `apb_req_t` / `apb_rsp_t`: `<vai trò>_apb_req_i`, `<vai trò>_apb_rsp_o` | |
| Ibex (OBI) | Giữ đúng tên cổng của Ibex: `instr_req_o`, `data_gnt_i`... | Ibex là mã vendor |
| Ngắt | `intr_<sự kiện>_o` | `intr_done_o`, `intr_err_o` |
| Handshake | `valid`/`ready` theo AXI: dữ liệu chuyển khi cả hai bằng 1; khi `valid` đã lên thì không được hạ, và dữ liệu không đổi cho tới khi được nhận. | Theo IHI0022 / IHI0051 |

## 4. Tham số, hằng số, kiểu

| Đối tượng | Quy tắc | Ví dụ | Nguồn |
|---|---|---|---|
| Tham số module (chỉnh được) | `UpperCamelCase` | `DoubleBuf`, `NumCores`, `AddrWidth` | [LR §Naming] |
| `localparam`, hằng trong package | `UpperCamelCase` (hằng toàn cục có thể `ALL_CAPS`) | `BlockBits`, `SHA256_IV` | [LR §Constants] |
| Macro `` `define `` | `ALL_CAPS`, tiền tố `SVP_` cho macro của đồ án | `` `SVP_ASSERT `` | [LR §Macro Definitions] + [ĐA] |
| Kiểu enum | `lower_snake_case_e` | `init_e`, `pad_state_e` | [LR §Enumerations] |
| Giá trị enum | `UpperCamelCase`; trạng thái FSM có tiền tố `St` | `InitIv`, `StIdle`, `StRound` | [LR §Enumerations], [LR §FSM] |
| Kiểu typedef khác (struct...) | `lower_snake_case_t` | `blk_req_t` | [LR §Suffixes] |
| Hàm, task | `lower_snake_case` | `bsig0()` | [LR §Naming] |

## 5. Instance, block, generate

| Đối tượng | Quy tắc | Ví dụ | Nguồn |
|---|---|---|---|
| Instance | `u_<tên>`; mảng instance: `u_<tên>` nằm trong generate `g_<tên>[i]` | `u_padder`, `g_core[2].u_engine` | [ĐA] theo Ibex (21/21 instance dùng `u_`) |
| Khối generate | **Luôn đặt tên**, tiền tố `g_` | `g_asm`, `g_no_asm`, `g_core` | [LR §Generate Constructs] bắt buộc đặt tên; tiền tố `g_` theo Ibex |
| Khởi tạo module | Nối cổng theo tên, **đủ mọi cổng**; ngõ ra bỏ trống ghi `.x_o()`, ngõ vào không dùng gán hằng có độ rộng. **Cấm `.*`** và cấm nối theo vị trí. | | [LR §Module Instantiation] |

## 6. Quy ước viết mã (tóm tắt, chi tiết xem lowRISC)

- Dùng `logic`, `always_ff`, `always_comb`. Không dùng `always @*` hoặc `reg`/`wire` trong mã mới. [LR §Use logic for synthesis]
- **FSM viết thành 2 process:** `always_comb` tính `state_d` và các ngõ ra, `always_ff` chỉ cập nhật `state_q`. [LR §Finite State Machines]
- Mọi hằng số ghi rõ độ rộng (`8'd0`, không viết `0`), trừ `'0`/`'1`. [LR §Signal Widths]
- Không để sinh latch; `case` phải có `default`; dùng `unique case` khi đầy đủ. [LR §Case Statements]
- Thụt lề 2 khoảng trắng; `begin` nằm cùng dòng. [LR §Indentation]
- Mỗi file mở đầu bằng khối comment: chức năng, tài liệu tham chiếu (FIPS..., spec mục...), tóm tắt giao tiếp và timing. [ĐA] (đã áp dụng trong `rtl/sha256/*.sv`)

## 7. Wrapper và top: viết bằng Emacs verilog-mode AUTO [ĐA]

- Mọi wrapper và top (`*_wrapper`, `top_*`, `chip_*`, và module `top:` của manifest IP) dùng `/*AUTOINST*/`, `/*AUTOINSTPARAM*/`, `/*AUTOLOGIC*/`, `/*AUTOINPUT*/`, `/*AUTOOUTPUT*/`, kèm `AUTO_TEMPLATE` khi cần đổi tên tín hiệu.
- Cấu hình dùng chung đặt ở `.dir-locals.el` tại gốc repo: thư mục thư viện, `verilog-typedef-regexp "_[et]\\'"`, không dùng tab. **Không** đặt các biến này trong "Local Variables" ở cuối file: đã thử và regexp bị escape sai, làm cổng kiểu enum bị nhận nhầm thành interface.
- Mở rộng AUTO bằng script batch `util/vauto.sh`: chạy `emacs --batch ... -f verilog-batch-auto`, sau đó `verible-verilog-format`. Đã kiểm trên `sha256_engine`: chạy hai lần cho kết quả giống hệt, và cổng enum được khai báo đúng.
- Không sửa tay nội dung nằm giữa `// Beginning of automatic...` và `// End of automatics`.
- **Tên file phản ánh việc dùng AUTO (D56).** `make check` (`ipgen validate`) báo lỗi khi: (1) một file `rtl` của IP chứa `AUTOINST`/`AUTOLOGIC`/`AUTO_TEMPLATE`/vùng `Beginning of automatic` mà tên không kết thúc `_wrapper` và không phải module `top:` của manifest; (2) file tên `*_wrapper` mà không có vùng AUTO. `<ip>_reg_top` do reggen sinh (không dùng AUTO) nên không thuộc quy tắc này.

## 8. Testbench và kiểm chứng [ĐA]

| Đối tượng | Quy tắc | Ví dụ |
|---|---|---|
| Tên test cocotb | `test_<tính năng>` | `test_nist_cavp_short_long`, `test_result_stall` |
| Danh sách test | `dv/<ip>/<ip>_tests.yml`: tên test, simulator, seed, timeout, tham số (ví dụ `DoubleBuf`) | |
| Mutant | `dv/<ip>/<ip>_mutants.yml`: id `M<n>`, file, chuỗi gốc, chuỗi thay thế, test cần bắt được | |
| Mô hình tham chiếu | Python, độc lập với RTL, đối chiếu với `hashlib`/vector chính thức | `sha256_model.py` |

## 9. Git, tài liệu, kết quả [ĐA]

| Đối tượng | Quy tắc | Ví dụ |
|---|---|---|
| Commit message | `[<ip hoặc lĩnh vực>] <câu mệnh lệnh ngắn>`, phần thân giải thích lý do + số liệu | `[sha256_engine] Remove duplicate state, add DoubleBuf` |
| Mã tài liệu | `REF-*` (nguồn tham khảo), `VND-*` (vendor), `BLK-*` (khối của đồ án), `GDL-*` (guideline) | `BLK-SHA256ENG-001` |
| Thư mục kết quả | `results/<flow>/<ip>/` + một file `summary.csv`, mỗi dòng ghi commit, phiên bản tool, lệnh chạy | `results/syn_fpga/sha256_engine/summary.csv` |
| Nhánh git | `main` luôn PASS regression; mỗi việc lớn làm trên nhánh `feat/<ip>-<việc>` | `feat/sha256-cluster` |

## 10. Những chỗ mã cũ chưa theo quy tắc — **đã sửa ở P0.10 (2026-12-14)**

Đã chạy lại toàn bộ kiểm chứng sau khi sửa (xem `results/sim/`, `results/syn_fpga/`). Bảng giữ lại để tra cứu tên cũ ↔ tên mới.

| File | Chưa đúng | Sửa thành |
|---|---|---|
| `rtl/sha/*.sv` (cũ) | Cổng `clk`, `rst_n`, `s_tvalid`, `res_digest`... không có `_i`/`_o` | `clk_i`, `rst_ni`, `msg_tvalid_i`, `res_digest_o`... |
| `rtl/sha/*.sv` (cũ) | Trạng thái `S_IDLE`, `S_ROUND`; enum `INIT_IV` | `StIdle`, `StRound`; `InitIv` |
| `rtl/sha/*.sv` (cũ) | Tham số `DOUBLE_BUF`, `LOAD_WORDS` | `DoubleBuf`, `LoadWords` |
| `sha256_core`, `sha256_padder` | FSM gộp trong 1 `always_ff` | 2 process (`_d`/`_q`) |
| Thư mục | `rtl/sha`, `tb/sha` tách rời | `rtl/sha256` (D23, gộp một IP theo D30) |
