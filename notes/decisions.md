# Nhật ký quyết định

Định dạng: `## [YYYY-MM-DD] Tiêu đề` → Quyết định / Lý do / Phương án đã loại.

## [2026-12-11] D1 — ~~Board FPGA: Terasic DE0-Nano~~ → ĐÃ THAY THẾ bởi D7 (DE2-115)
- **Quyết định:** dùng board DE0-Nano mà người dùng đang có.
- **Tài nguyên:** 22.320 LE, 594 Kbit M9K (~74 KB), 66 bộ nhân 18x18, 4 PLL, 32 MB SDRAM 16-bit, EPCS64 (manual v1.9: "Modified Altera EPCS16 to be Spansion EPCS64"), 2 header GPIO 40 chân, thạch anh 50 MHz, USB-Blaster tích hợp, 8 LED, 2 nút bấm, 4 DIP switch.
- **Board KHÔNG có:** Ethernet, khe SD, HDMI/VGA, camera → phải gắn module ngoài qua GPIO (xem câu hỏi mở Q7, Q8).
- **Hệ quả:**
  - Bỏ hướng camera + HDMI overlay. Video đến từ PC, kết quả VERIFIED/TAMPERED hiển thị trên ứng dụng phía PC.
  - Băng thông vào bị giới hạn bởi Ethernet 100 Mbps (~11 MB/s) → dùng video raw độ phân giải thấp (QVGA) hoặc video nén.
  - Thông lượng accelerator được đo riêng (dữ liệu nạp sẵn trong SDRAM), tách khỏi số đo end-to-end.
  - Logic bị giới hạn ở 22k LE → cụm SHA trên FPGA khoảng 2–4 lõi. Bản ASIC có thể nhiều lõi hơn.
  - Phải tự viết hoặc tích hợp SDRAM controller.

## [2026-12-11] D2 — Physical design: OpenLane2 / OpenROAD (mã nguồn mở)
- **Quyết định:** dùng OpenLane2 + OpenROAD. PDK mặc định là SKY130 (sẽ cân nhắc IHP SG13G2 sau).
- **Lý do:** miễn phí và ra GDSII thật. Máy đã có sẵn OpenROAD và Yosys có plugin slang (đọc được SystemVerilog của Ibex).

## [2026-12-11] D3 — CPU: Ibex (lowRISC), không tự viết
- **Quyết định:** dùng lõi Ibex RV32IMC.
- **Lý do:** đã được kiểm chứng kỹ, dùng trong OpenTitan, viết bằng SystemVerilog. Công sức dồn vào accelerator, bus, SoC và physical design.
- **Lưu ý:** Ibex giao tiếp bộ nhớ qua giao thức riêng (req/gnt/rvalid, kiểu OBI) → cần bridge sang bus của SoC. Khả năng Quartus đọc được SystemVerilog của Ibex cần kiểm tra sớm; phương án dự phòng là chuyển sang Verilog bằng sv2v.
- **Đã loại:** tự viết RV32IMC (tốn thời gian, rủi ro cao).

## [2026-12-11] D4 — Ngôn ngữ HDL: SystemVerilog
- Viết RTL bằng SystemVerilog, chỉ dùng tập con tổng hợp được trên cả Quartus và Yosys (slang).

## [2026-12-11] D5 — Loại đồ án: đồ án tốt nghiệp hướng nghiên cứu
- Cần thư mục tài liệu tham khảo → đã tạo `docs/references/`.
- Báo cáo cần có phần so sánh với các công trình liên quan (throughput/area, Fmax, LE).

## [2026-12-11] D6 — Nguồn video: truyền từ PC qua Ethernet (+ thẻ SD nếu có)
- **Quyết định:** PC gửi video sang board qua Ethernet. Bổ sung đọc thẻ SD làm nguồn thứ hai.
- **Thực tế:** DE0-Nano không có cổng Ethernet hay khe SD → cần module gắn ngoài qua GPIO.

## [2026-12-11] D7 — Đổi board sang Terasic DE2-115 (thay D1)
- **Quyết định:** dùng DE2-115 (Cyclone IV E EP4CE115F29C7).
- **Tài nguyên** (✅ đã đối chiếu DE2-115 User Manual v2.3): EP4CE115F29, 114.480 LE, 432 khối M9K (~3,9 Mbit), 4 PLL; 128 MB SDRAM (32M x 32-bit, gồm 2 chip 64 MB); 2 MB SRAM (1M x 16); 8 MB flash; 32 Kb EEPROM; khe SD (hỗ trợ SPI và SD 4-bit); 2 cổng Ethernet 10/100/1000 (PHY Marvell 88E1111); VGA-out (triple DAC 8-bit); RS-232; USB host/slave; audio codec 24-bit; TV decoder; HSMC; 18 switch, 4 nút bấm, 18 LED đỏ + 9 LED xanh, 8 LED 7 đoạn, LCD 16x2; 3 nguồn clock 50 MHz; EPCS64.
- **Lý do:** cùng dòng Cyclone IV nên vẫn dùng Quartus và giữ nguyên D2–D6. Có sẵn Ethernet và SD. Logic gấp khoảng 5 lần DE0-Nano. Có VGA nên khôi phục được demo hiển thị trên board.
- **Lưu ý:** speed grade C7 chậm hơn C6 của DE0-Nano → mục tiêu clock thận trọng (Ibex ~50 MHz, SHA ~100 MHz).
- **Đã loại:** DE0-Nano (thiếu I/O), Nexys A7 / Nexys Video (phải chuyển sang Vivado).

## [2026-12-11] D8 — Ethernet: Gigabit Ethernet trên board, tự viết MAC + UDP offload
- Q7 (chọn module Ethernet) không còn cần thiết. Tự viết MAC **RGMII** trên 88E1111 (manual v2.3: board chỉ hỗ trợ RGMII và MII, KHÔNG có GMII; jumper JP1/JP2, mặc định RGMII). Gigabit bắt buộc chạy RGMII (125 MHz DDR). Phương án dự phòng là MII 100 Mbps và bộ lọc/bóc tách UDP bằng phần cứng, đưa payload thẳng vào cụm SHA ("hash-on-the-fly", zero-copy) và SDRAM.
- Ibex không xử lý kịp từng gói ở tốc độ Gigabit → đường dữ liệu phải chạy hoàn toàn bằng phần cứng, CPU chỉ cấu hình và điều khiển.

## [2026-12-11] D9 — SD: dùng khe SD trên board
- Q8 không còn cần thiết. Bộ điều khiển SD host chạy SPI mode trước, nâng lên SD 4-bit sau nếu còn thời gian.

## [2026-12-11] D10 — Hỗ trợ nhiều loại dữ liệu: 2 định dạng video + text/file
- **Quyết định:** hỗ trợ 3 chế độ:
  1. `VIDEO_720P_RGB565`: 1280x720, 2 byte/pixel, ~55 MB/s ở 30 fps. Băm từng frame + hash chain + HMAC, hiển thị VGA 720p đầy đủ.
  2. `VIDEO_1080P_YUV420`: 1920x1080, 1,5 byte/pixel, ~93 MB/s ở 30 fps. Băm từng frame ở độ phân giải gốc.
  3. `FILE` (text hoặc file bất kỳ): SHA-256 / HMAC chuẩn của toàn bộ file, kết quả phải khớp `sha256sum` / `hashlib`. Có thể thêm chế độ Merkle cho file lớn.
- **Lý do:** lõi SHA không phụ thuộc loại dữ liệu, nên khác biệt chỉ nằm ở cách chia gói (frame hay file) và phần hiển thị. Chế độ FILE còn dùng được để kiểm chứng so với các tool chuẩn.
- **Giới hạn:** 1080p không hiển thị đầy đủ qua VGA được. Pixel clock 148,5 MHz quá căng cho Cyclone IV C7, và đọc frame buffer 1080p60 cần khoảng 250 MB/s, vượt băng thông SDRAM. → Với 1080p, board vẫn băm ở độ phân giải gốc, nhưng VGA chỉ hiển thị bản thu nhỏ (preview) kèm kết quả; video đầy đủ xem trên app PC.
- **Giao thức:** gói UDP có header chứa `mode`, `stream_id`, `frame_id`, `offset`, `len` (chi tiết sẽ chốt trong spec).

## [2026-12-11] D11 — App phía PC: Python + OpenCV
- Gửi video/file qua UDP, cố ý sửa/chèn/xóa frame để demo, hiển thị kết quả, tính golden hash bằng `hashlib` để so sánh.

## [2026-12-11] D12 — Bus chính: AXI4 (+ APB cho ngoại vi)
- AXI4 32-bit có burst cho đường dữ liệu chính, AXI4-Stream cho đường dữ liệu MAC → SHA, APB cho ngoại vi. Tuân theo spec IHI0022 Issue L và IHI0024 Issue E trong `docs/references/specs/`.
- **Đã loại:** TL-UL.

## [2026-12-11] D13 — PDK: SKY130 (sky130_fd_sc_hd)
- **Quyết định:** cấu hình ASIC dùng PDK SkyWater SKY130 với thư viện cell `sky130_fd_sc_hd`, chạy trên OpenLane2. SRAM dùng macro OpenRAM (hoặc DFFRAM).
- **Lý do:** là PDK mặc định của OpenLane, tài liệu và ví dụ nhiều nhất, Ibex đã từng được làm trên PDK này → rủi ro thấp nhất để ra GDSII sạch DRC/LVS.
- **Đã loại:** GF180MCU (chậm, tốn diện tích), IHP SG13G2 (hỗ trợ trong OpenLane2 mới, ít ví dụ).

## [2026-12-11] D14 — Phân loại ngoại vi
- **A. Bắt buộc:** UART, GPIO (LED/SW/KEY/HEX), Timer + CLINT, PLIC, SDRAM controller, DMA, GbE MAC + UDP (RGMII, ENET0), SYSCTRL, BootROM + SRAM.
- **B. Nên có (làm sau khi luồng chính chạy):** VGA, SD (SPI mode), SPI master. → Hạ VGA và SD từ "bắt buộc" xuống mức B so với spec v0.1, để không chặn lộ trình.
- **C. Để dành nâng cấp (mục "hướng phát triển"):** ENET1 (bump-in-the-wire), camera TRDB-D5M qua GPIO header, TV decoder ADV7180, Flash 8 MB, EEPROM I²C (lưu khóa), LCD 16×2, SRAM 2 MB, audio WM8731.
- **D. Không dùng:** USB OTG, PS/2, IrDA, HSMC, SMA, EX_IO.
- **Lý do:** chỉ giữ những gì phục vụ trực tiếp SIGN/VERIFY/FILE và đo hiệu năng; giảm rủi ro tiến độ.

## [2026-12-11] D15 — Chỉ dùng SHA-256; so sánh phần cứng với phần mềm
- **Quyết định:** chỉ hỗ trợ SHA-256 (+ HMAC-SHA-256). Đối chứng chính là SHA-256 phần mềm (C) chạy trên Ibex, đo bằng timer/mcycle. Có thể thêm mức Ibex + Zbb (có lệnh rotate) để so sánh 3 mức: SW thuần / mở rộng tập lệnh / bộ tăng tốc.
- **Lý do:** đây là số liệu bắt buộc để chứng minh giá trị của bộ tăng tốc, công sức nhỏ. SHA-256 có nhiều tài liệu và số liệu đối chiếu (OpenTitan cũng dùng Ibex + HMAC-SHA-256), và so sánh công bằng vì word 32 bit khớp với CPU 32 bit.
- **Đã loại:** SHA-512 / lõi SHA-2 hợp nhất (tốn 4–7 ngày; tốc độ tăng bị "thổi phồng" do CPU 32 bit phải giả lập 64 bit; ít số liệu đối chiếu). SHA-224/384 cũng bỏ.

## [2026-12-11] D16 — Giao diện: menu terminal bằng Python trên PC + chế độ text qua UART
- **Quyết định:** thay app GUI (D11) bằng script CLI `sha_soc.py` có menu nhiều bước: chọn dữ liệu (720p / 1080p / file / text / webcam) → chọn kịch bản (hash thuần / SIGN / VERIFY). Script tự gửi cấu hình qua UDP, đẩy dữ liệu và so kết quả với `hashlib`. UART của board dùng để in log, kèm chế độ gõ text trực tiếp để demo khi không có mạng.
- **Lý do:** đơn giản, dễ demo, và PC vẫn phải gửi dữ liệu qua Ethernet nên đặt menu ở PC là tự nhiên nhất. OpenCV vẫn dùng để đọc video/webcam và hiển thị.

## [2026-12-11] D17 — Thêm nguồn dữ liệu webcam (real-time)
- **Quyết định:** có thêm chế độ lấy video trực tiếp từ webcam của laptop. Webcam hiện có (Integrated_Webcam_HD, /dev/video0) hỗ trợ 1280×720 MJPEG @30 fps (đã đo: 30 fps). Ảnh raw (YUYV) chỉ đến 640×480. → PC giải nén MJPEG, chuyển sang RGB565 720p rồi gửi (~55 MB/s), dùng lại đường VIDEO_720P_RGB565.
- **Lý do:** chứng minh xử lý real-time bằng nguồn sống, không phải file có sẵn.
- **Rủi ro:** Python gửi UDP 55 MB/s (~40k gói/s) có thể nghẽn ở phía PC → cần gửi theo lô (numpy, sendmmsg) hoặc dùng helper viết bằng C. Phải đo sớm.

## [2026-12-14] D18 — Tối ưu diện tích sha256_engine: bỏ state trùng + tham số DOUBLE_BUF (ablation)
- **Quyết định:** bỏ phần state bị lưu trùng giữa padder và core. Thêm tham số `DOUBLE_BUF` (0/1) để đo đánh đổi LE ↔ thông lượng (ablation) đưa vào báo cáo.
- **Lý do:** engine 4065 LE so với lõi 2254 LE, phần chênh chủ yếu do giữ state trùng và double buffer. Kết quả ablation là số liệu nghiên cứu cho báo cáo.
- **Đã loại:** chỉ bỏ state trùng; để sau.

## [2026-12-14] D19 — AXI crossbar dùng pulp-platform/axi; SDRAM controller tự viết
- **Quyết định:** crossbar AXI4 dùng `pulp-platform/axi`, đặt trong thư mục vendor riêng (không chép vào `rtl/`), có SPEC.md theo quy tắc trong CLAUDE.md. SDRAM controller (IS42S16320 trên DE2-115) tự viết.
- **Lý do:** crossbar là khối hạ tầng phức tạp, đã được kiểm chứng, tự viết không đem lại đóng góp mới. SDRAM controller gắn với board và đường dữ liệu video nên tự viết là đóng góp riêng của đồ án.
- **Đã loại:** tự viết cả hai (tốn thời gian, rủi ro); dùng mã nguồn mở cả hai.

## [2026-12-14] D20 — Vendor Ibex vào `vendor/ibex/`; baseline SHA-256 phần mềm đo trên Ibex Simple System
- **Quyết định:** clone `lowRISC/ibex` (commit `741f02a`, Apache-2.0) vào `vendor/ibex/` nguyên vẹn, không sửa (theo quy tắc 3 của CLAUDE.md, xem `vendor/ibex/SPEC.md`). Baseline phần mềm (D15) đo trên `examples/simple_system` (Verilator) bằng `mcycle`, với mã SHA-256 C tự viết (`sw/sha256_sw/`). Ma trận đo: cấu hình `small` / `maxperf`, có và không có Zbb (RV32BBalanced), các mức `-O2` / `-O3` / `-Os`.
- **Lý do:** Simple System là nền chính thức của upstream, chạy được ngay, có mcycle → số đo không phụ thuộc vào bus/SoC của đồ án (chưa có). Bộ nhớ của nó là lý tưởng (1 cycle) nên có lợi cho phần mềm → tỷ lệ tăng tốc HW/SW là ước lượng thận trọng. Sẽ đo lại trên SoC thật khi có.
- **Đã loại:** chờ có SoC rồi mới đo (chặn tiến độ); Spike (không đếm cycle thật); dùng thư viện có sẵn (mbedTLS/OpenSSL) làm baseline chính (khó kiểm soát và giải thích mã sinh ra; có thể thêm sau để đối chiếu).

## [2026-12-14] D21 — Mọi SPEC có cả .md và .pdf theo template chuẩn; PDF sinh từ md bằng Pandoc + Typst
- **Quyết định:** template trong `docs/templates/spec/` gồm khung `SPEC_TEMPLATE.md` (metadata YAML + 12 mục bắt buộc), `spec_style.typ` và `build_pdf.sh`. Mỗi `SPEC.md` kèm `SPEC.pdf` được sinh tự động. Đã thêm thành rule số 5 trong CLAUDE.md (theo yêu cầu người dùng).
- **Lý do:** một nguồn duy nhất, nên md và pdf không bao giờ lệch nhau; md vẫn dễ xem diff trong git; Typst nhanh và hỗ trợ tiếng Việt tốt. Pandoc 3.14 và Typst 0.15.1 cài từ conda-forge, không cần sudo.
- **Đã loại:** viết PDF/docx riêng bằng tay (hai nguồn dễ lệch nhau); LaTeX (máy chưa có, cài nặng); LibreOffice (khó tự động hóa định dạng).

## [2026-12-14] D22 — Đặt tên và viết mã theo lowRISC style guide; sửa sha256 ngay
- **Quyết định:** áp dụng `docs/guidelines/naming_and_coding.md` (dựa trên lowRISC, commit `854db0b`): cổng `_i/_o`, `clk_i/rst_ni`, `_d/_q`, tham số `UpperCamelCase`, enum `_e`, FSM 2 process với trạng thái `St*`, instance `u_`, generate `g_`. Sửa IP sha256 hiện có (P0.10) và chạy lại toàn bộ kiểm chứng.
- **Lý do:** Ibex, OpenTitan và pulp dùng cùng kiểu này, nên khi ghép SoC không bị lẫn hai kiểu tên. Hiện mới có 1 IP nên sửa ngay là rẻ nhất.
- **Đã loại:** chỉ áp dụng cho mã mới (hai kiểu tên song song); tự định nghĩa quy ước riêng.

## [2026-12-14] D23 — Cấu trúc thư mục theo IP: `hw/ip/<ip>/`
- **Quyết định:** `hw/ip/<ip>/{rtl,dv,lint,syn,doc,data}` + manifest; thêm `hw/top`, `hw/chip`, `hw/prim`, `hw/vendor`, `results/`, `util/`, `tools/`, và `Makefile` ở gốc làm điểm vào duy nhất (`notes/infra_plan.md` §3).
- **Lý do:** mỗi IP nằm gọn trong một thư mục, giống OpenTitan, dễ trình bày trong báo cáo.
- **Đã loại:** giữ `rtl/` + `tb/` và chỉ bổ sung file.

## [2026-12-14] D24 — Manifest IP là file `.yml` tự định nghĩa (không dùng FuseSoC `.core`)
- **Quyết định:** mỗi IP có `hw/ip/<ip>/<ip>.yml` là nguồn duy nhất cho: danh sách file (theo thứ tự biên dịch), dependency giữa các IP, tham số, giao tiếp, clock/reset, phiên bản, trạng thái. Generator tự viết (`util/ipgen/`) sinh ra `<ip>.f` và danh sách nguồn cho Quartus, Yosys, OpenLane, cocotb. Có JSON Schema để kiểm tra manifest; generator có test riêng.
- **Lý do:** người dùng chọn để làm chủ hoàn toàn định dạng và generator.
- **Hệ quả:** Ibex và pulp vẫn dùng FuseSoC của upstream. Manifest của đồ án tham chiếu chúng qua một mục `vendor` (generator lấy danh sách file đã resolve, lưu vào file khóa để không phụ thuộc lúc chạy). Tốn thêm khoảng 0,5 ngày so với dùng `.core`.
- **Đã loại:** FuseSoC `.core` (đề xuất ban đầu); viết `.f` bằng tay.

## [2026-12-14] D25 — Thanh ghi mô tả bằng `.yml`, generator tự viết
- **Quyết định:** `hw/ip/<ip>/data/<ip>_regs.yml` → generator sinh `<ip>_reg_pkg.sv` + `<ip>_reg_top.sv` (APB), `<ip>_regs.h` (C) và bảng thanh ghi trong `SPEC.md`. Làm ở P1.1.
- **Lý do:** người dùng chọn tự viết, thống nhất với D24.
- **Yêu cầu kèm theo:** generator là mã của đồ án → phải có testbench riêng (đọc/ghi mọi thanh ghi, kiểm quyền RO/RW/W1C, giá trị reset, địa chỉ không hợp lệ trả `PSLVERR`) và mutation test, theo rule 6.
- **Đã loại:** SystemRDL + PeakRDL (đề xuất ban đầu); reggen của OpenTitan (gắn với TL-UL).

## [2026-12-14] D26 — Duyệt template SPEC và guide đặt tên; Ibex dùng cấu hình `small`
- **Quyết định:**
  - Template `docs/templates/spec/` được duyệt nguyên trạng → viết lại 3 SPEC hiện có (secworks, opentitan_hmac, ibex) theo template.
  - `docs/guidelines/naming_and_coding.md` được duyệt → nâng lên v1.0.
  - Ibex trong SoC dùng cấu hình `small` (RV32IMC, bộ nhân Fast, 2 tầng pipeline, không có Zbb/PMP/icache).
- **Lý do (Ibex):** ít LE nhất trong các cấu hình có sẵn. Phần tính SHA chạy trên bộ tăng tốc, CPU chỉ cấu hình và điều khiển. Baseline phần mềm vẫn đo cả `small` + Zbb để so sánh (đã có trong `sw/sha256_sw/results.csv`), nhưng SoC không có Zbb.
- **Đã loại:** `small` + Zbb (tốn LE, chỉ giúp phần mềm nhanh hơn khoảng 20%); `maxperf`.
