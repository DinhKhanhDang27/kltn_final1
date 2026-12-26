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
- AXI4 32-bit có burst cho đường dữ liệu chính, AXI4-Stream cho đường dữ liệu MAC → SHA, APB cho ngoại vi. Tuân theo spec IHI0022 Issue L và IHI0024 Issue E trong `docs/references/specs/`. **(Viện dẫn đã sửa ở D31: AXI4 theo IHI0022 Issue H.c, AXIS theo IHI0051 Issue B.)**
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

## [2026-12-14] D27 — Cụm SHA: băm theo đoạn 4 KB (Merkle 2 tầng), một miền clock 50 MHz, NumCores = 4 (FPGA) / 2 (ASIC)
- **Quyết định:**
  - Mỗi frame video được chia thành các đoạn 4 KB. Mỗi đoạn là một message SHA-256 riêng, giao cho engine đang rảnh.
  - Digest của frame = SHA-256(nối các digest của từng đoạn, theo thứ tự đoạn).
  - Cụm SHA chạy chung `clk_sys` 50 MHz. Tham số `NumCores`: 4 trên FPGA, 2 trên ASIC.
  - Chế độ FILE giữ SHA-256 chuẩn trên một engine (khớp `sha256sum`).
- **Lý do** (`notes/analysis_q15_q16.md`):
  - SHA-256 tuần tự trong một message, nên băm cả frame thành một message thì một engine (49 MB/s ở 50 MHz) không theo kịp 720p (55 MB/s) và 1080p (93 MB/s), và phá hash-on-the-fly (D8).
  - Băm theo đoạn cho phép chia việc cho N engine: 4 × 49 = 197 MB/s, cao hơn tốc độ GbE 125 MB/s.
  - Không phải tăng clock (engine đứng riêng chỉ đạt 88,7 MHz), nên rủi ro timing thấp.
  - Thêm khả năng chỉ ra đoạn/vùng ảnh bị sửa.
  - Padding chỉ tốn 1,6% (so với 6,3% nếu mỗi gói UDP là một đoạn).
- **Đã loại:**
  - A: mỗi frame một message, 50 MHz (không đủ thông lượng; phải lưu frame vào SDRAM, làm SDRAM gần quá tải).
  - C: miền clock SHA riêng ~85 MHz (rủi ro timing; 1080p vẫn không đủ). Giữ làm hướng nghiên cứu, gắn với biến thể lõi tối ưu.
  - Đoạn = 1 gói UDP (tốn 6,3%); đoạn = 1 dòng ảnh (không khớp kích thước gói).

## [2026-12-14] D28 — Chốt các mục [TBD] trong spec §13
1. `frame_id` truyền bằng kênh phụ AXIS `msg_tuser` = `{frame_id, chunk_idx, last_chunk}`, lấy ở beat đầu (cùng cách padder đang lấy `s_init/s_state`).
2. SRAM cho ASIC: 4 × macro OpenRAM `sky130_sram_2kbyte_1rw1r_32x512_8` = 8 KB (có sẵn trong PDK đã cài). Thử chèn macro trong OpenLane2 sớm ở P2.
3. Cổng lệnh của Ibex nối thẳng ROM/SRAM bằng mux cục bộ (không qua AXI). Cổng dữ liệu qua bridge OBI→AXI với 1 yêu cầu chờ. Căn cứ: prefetch của Ibex có `NUM_REQS = 2`, LSU xử lý từng yêu cầu một (đã đọc RTL).
4. Không kiểm UDP checksum; PC gửi checksum = 0 (RFC 768: giá trị 0 nghĩa là bên gửi không tính checksum). Mỗi frame Ethernet đã có CRC32; chống giả mạo là việc của HMAC.
5. Merkle tầng 1 (băm từng đoạn) làm bằng phần cứng ngay ở v1. Tầng 2 và hash chain/HMAC của frame do firmware điều khiển, chạy trên chính engine.
6. SD chỉ làm SPI mode; SD 4-bit đưa vào "hướng phát triển".
7. Biến thể lõi tối ưu (tính trước W+K, CSA, unroll ×2): làm sau khi demo chạy, như một thí nghiệm nghiên cứu.
8. Zbb: không (D26). 9. Python gửi UDP: phía CPU đủ (165 k gói/s trên loopback, cần ≤ 91 k); còn phải đo qua card mạng thật khi có board. 10. Tối ưu diện tích engine: đã xong (D18).
- **Lý do và phương án đã loại:** xem `notes/analysis_q15_q16.md`.
- **Việc kéo theo:** cập nhật `docs/spec/soc_spec.md` lên v0.3 (§2.1, §4, §5, §7 giao thức UDP, §13).

## [2026-12-14] D29 — Template "Đặc tả thiết kế khối" (BLK) cho IP của đồ án
- **Quyết định:** IP của đồ án (`hw/ip/<ip>/doc/SPEC.md`, mã `BLK-*`) viết theo `docs/templates/blk/BLK_TEMPLATE.md`: 22 mục; văn phong quy phạm PHẢI/NÊN/CÓ THỂ; mỗi yêu cầu có mã `REQ-*` kèm phương pháp kiểm chứng; ma trận truy vết yêu cầu → test; khổ ngang. Template `spec/` (D21) giữ cho mã tham khảo (`REF-*`) và vendor (`VND-*`).
- **Lý do:** IP của đồ án cần một hợp đồng thiết kế đầy đủ (kiến trúc → RTL → kiểm chứng → timing → truy vết), không chỉ là bản tóm tắt. Người dùng yêu cầu dựng theo format của một tài liệu đặc tả thiết kế bên ngoài (do người dùng cung cấp, 2026-12-14), nhưng **tên gọi và quy ước phải là của dự án**: không dùng tên tài liệu/tổ chức gốc. Phần quy ước riêng của tài liệu gốc được thay bằng D22 (đặt tên), D24 (manifest), D25 (thanh ghi).
- **Đã loại:** dùng chung template `spec/` cho cả IP của đồ án (thiếu yêu cầu và truy vết); giữ nguyên tên gọi và quy ước của tài liệu gốc (người dùng không muốn).

## [2026-12-14] D30 — Gộp sha256_core, sha256_padder, sha256_engine thành một IP `sha256`
- **Quyết định:** một IP `hw/ip/sha256/` gồm một manifest `sha256.yml` (top `sha256_engine` làm wrapper), một `.f`, một `dv/` (hai bench `core` và `engine` trong cùng `tests.yml`, 16 mutant trong một `mutants.yml`) và **một** SPEC (BLK). Vẫn giữ mỗi module một file `.sv` (guide §2, lowRISC).
- **Lý do (người dùng):** về bản chất SHA-256 là một IP; tách ba thì phải quản lý ba manifest/lint/test/SPEC cho cùng một chức năng. Lint ở top phủ được cả hierarchy, nên waiver riêng cho padder không còn cần.
- **Đã loại:** ba IP riêng (D23 ban đầu); gộp mọi module vào một file `.sv` (trái guide §2, làm Emacs AUTO, lint theo file và diff kém đi).
- **Hệ quả:** `simflow` hỗ trợ nhiều bench trong một IP; khi làm cluster/dispatcher (D27), cân nhắc đưa vào cùng IP này (top đổi thành `sha256_cluster`) hay IP riêng.

## [2026-12-14] D31 — Sửa viện dẫn của D12: AXI4/AXI4-Lite theo IHI0022 Issue H.c, AXIS theo IHI0051 Issue B
- **Quyết định:** giữ nguyên nội dung D12 (AXI4 cho bus chính, AXI4-Stream cho đường MAC → SHA, APB cho ngoại vi), nhưng sửa tài liệu chuẩn: **AXI4 và AXI4-Lite** theo IHI0022 **Issue H.c**; **AXI4-Stream** theo IHI0051 **Issue B** (giữ thêm Issue A); APB giữ IHI0024 Issue E.
- **Lý do:** khi kiểm chứng, phát hiện Issue J và L (đã có trong repo) **không còn mô tả AXI3/AXI4/AXI4-Lite** (ARM ghi: "superseded by the AXI5 interface"), nên D12 viện dẫn "AXI4 theo Issue L" là không khớp. Issue H.c là bản cuối còn mô tả AXI4/AXI4-Lite. Repo cũng chưa có spec AXIS dù SPEC của sha256 đã trích dẫn nó (vi phạm rule 1).
- **Đã kiểm trong H.c:** AXI4-Lite (§B1.1): burst luôn 1, dùng hết độ rộng bus 32 hoặc 64 bit, không có exclusive access. AXI4: burst INCR 1–256, các kiểu burst khác 1–16.
- **Đã loại:** chuyển sang gọi tên AXI5/AXI5-Lite theo Issue L (không đem lại lợi ích; `pulp-platform/axi` hiện thực theo AXI4).

## [2026-12-14] D32 — Merkle 2 tầng có header tách miền và gắn chỉ số
- **Quyết định:** với frame video (D27):
  - `leaf_i = SHA256("SVPL" ‖ chunk_idx_i ‖ đoạn_i)` (đoạn 4 KB, đoạn cuối có thể ngắn hơn);
  - `root = SHA256("SVPN" ‖ frame_id ‖ n_chunks ‖ leaf_0 ‖ … ‖ leaf_{n−1})`;
  - `chunk_idx`, `frame_id`, `n_chunks` là số 32 bit big-endian; "SVPL"/"SVPN" là 4 byte ASCII.
  - Chế độ FILE vẫn là SHA-256 chuẩn của cả file (khớp `sha256sum`).
- **Lý do:** tách miền leaf/node theo thực hành chuẩn (kiểu RFC 6962); gắn chỉ số đoạn và frame_id vào digest để không hoán đổi được. Header 8 byte vẫn vừa 65 block cho đoạn 4 KB (4096 + 8 + 9 ≤ 4160), không tốn thêm thông lượng. Header thẳng hàng word 32 bit, phần cứng không phải dịch byte.
- **Đã loại:** không header (D27 gốc): không tách miền leaf/node.

## [2026-12-14] D33 — Làm generator thanh ghi (P1.1, D25) ngay; thanh ghi cluster dùng APB
- **Quyết định:** viết generator `data/<ip>_regs.yml` → `<ip>_reg_pkg.sv`, `<ip>_reg_top.sv` (APB4 Completer), `<ip>_regs.h`, bảng Markdown cho SPEC; có testbench và mutation riêng. Thanh ghi của cluster nằm sau cầu AXI→APB (cập nhật memory map ở spec v0.3).
- **Lý do:** đúng rule 2 (một nguồn duy nhất); cluster là IP đầu tiên có thanh ghi.
- **Đã loại:** viết tay tạm thời (vi phạm rule 2, phải làm lại).

## [2026-12-14] D34 — Bước băm ngoài của HMAC do phần cứng tự động thực hiện
- **Quyết định:** khi một job HMAC xong bước trong, cluster tự đưa digest trong (32 byte) cùng trạng thái opad của slot vào lại chính engine đó; firmware chỉ nhận HMAC cuối, không thấy digest trong (như spec v0.2 §5.1).
- **Lý do:** nhanh hơn (không qua firmware), digest trong không lộ ra phần mềm.
- **Đã loại:** firmware điều khiển bước ngoài.

## [2026-12-14] D35 — Cluster là IP riêng `sha256_cluster`, phụ thuộc IP `sha256`
- **Quyết định:** `hw/ip/sha256_cluster/` chứa dispatcher, keyring, tuần tự HMAC, thu kết quả + FIFO, khối thanh ghi; manifest khai báo `depends: [sha256]`. IP `sha256` (engine) giữ nguyên, có SPEC riêng (BLK-SHA256-001).
- **Lý do:** cluster là tầng hệ thống dùng engine như linh kiện (giống OpenTitan tách `prim_sha2` khỏi `hmac`); engine đã kiểm chứng đủ không phải chạy lại khi sửa cluster; dùng lại được engine riêng (lõi tối ưu, ASIC).
- **Đã loại:** gộp vào IP `sha256` (SPEC và test phình to, trộn hai tầng).

## [2026-12-14] D36 — ~~Cluster nhận dữ liệu từ DMA ("lưu rồi băm"), sửa D8~~ → ĐÃ THAY THẾ bởi D37
- **Quyết định:** dữ liệu vào cluster qua DMA `MEM2STREAM` từ SDRAM; MAC (khi làm) ghi payload vào SDRAM bằng DMA `STREAM2MEM`. Cluster có một cổng AXIS vào, không phụ thuộc nguồn; nối MAC trực tiếp (băm ngay khi nhận, D8 cũ) để dành làm tùy chọn sau bằng bộ chọn nguồn phía trước.
- **Lý do (người dùng chọn):** tách cluster khỏi MAC → đơn giản, dễ kiểm chứng, băm lại được; MAC có thể làm sau; dữ liệu nằm sẵn trong SDRAM cho VGA.
- **Hệ quả / rủi ro:** SDRAM phải đọc thêm một lần. 720p: 55 + 55 + 110 (VGA) ≈ 220/260 MB/s, ổn. **1080p: 93 + 93 + 110 ≈ 296 MB/s, vượt ngân sách** nếu VGA vẫn đọc 720p60 → phải giảm tải VGA (preview 30 fps / độ phân giải thấp hơn) hoặc giới hạn 1080p (TBD, ghi trong open_questions).
- **Đã loại:** MAC → cluster trực tiếp làm đường chính (D8): phải theo kịp mạng, không băm lại được khi lỗi.

## [2026-12-14] D37 — Hai đường vào một cluster: MAC trực tiếp (thời gian thực) + DMA từ SDRAM (thay D36)
- **Quyết định:** cluster có một cổng AXIS; phía trước có bộ chọn nguồn (chỉ đổi ở ranh giới message):
  - **Đường A (thời gian thực):** MAC + UDP → cluster trực tiếp (băm ngay khi nhận, như D8); đồng thời DMA `STREAM2MEM` ghi một bản payload vào SDRAM để VGA hiển thị.
  - **Đường B:** SDRAM → DMA `MEM2STREAM` → cluster: chế độ FILE, băm lại khi mất gói, dữ liệu từ thẻ SD, chạy thử cluster trước khi có MAC.
  - **Đường C:** CPU ghi trực tiếp vào cluster (`CPU_DATA`): tầng 2 Merkle, hash chain, HMAC của tag.
  - Thứ tự làm: cluster → DMA (đường B) → demo từ SDRAM → MAC (đường A).
- **Lý do:** người dùng muốn có cả MAC lẫn DMA, và cách bảo đảm mục tiêu dự án. Đường A giữ thời gian thực, đủ băng thông 1080p (SDRAM chỉ ghi 93 + VGA 110 ≈ 203/260 MB/s, không đọc lại để băm). Đường B giữ khả năng kiểm chứng và cho phép làm theo giai đoạn. Rủi ro băng thông 1080p của D36 không còn.
- **Đã loại:** chỉ đường B (D36: 1080p vượt băng thông SDRAM); chỉ đường A (không băm lại được, phụ thuộc MAC xong mới demo được).

## [2026-12-14] D38 — Nối reggen vào ipgen; mutation cho generator; bỏ kiểm "aligned" thừa
- **Quyết định:** `ipgen gen/check` tự sinh/kiểm `rtl/<ip>_reg_{pkg,top}.sv`, `sw/<ip>_regs.h`, bảng SPEC cho mọi IP có `data/<ip>_regs.yml` (rule 2, 11). Mutation của generator: `util/reggen/mutants.yml` + `mutate.py` (`make mutate-reggen`), 13/13 bị bắt. Bỏ biểu thức `aligned` khỏi `reg_top` sinh ra.
- **Lý do:** `addr_hit` so sánh cả 32 bit địa chỉ với OFFSET nên địa chỉ lệch word luôn không trúng, `aligned` là logic thừa (mutant R7 tương đương, test không thể phân biệt). Mutation còn lộ lỗ hổng testbench: chưa kiểm PRDATA = 0 khi giao dịch ghi lỗi → đã bổ sung.
- **Đã loại:** giữ `aligned` và ghi waiver cho mutant tương đương (giữ logic thừa trong mọi IP).

## [2026-12-14] D39 — Thiết kế sha256_cluster: FIFO vào 4 KB/engine, chế độ raw cho engine, kết quả đúng thứ tự
- **Quyết định:**
  - Mỗi lane có FIFO vào `InFifoDepth` = 1024 word (4 KB) để dispatcher đẩy hết một đoạn rồi chuyển lane ngay (4 engine chạy song song thật). ASIC đặt nhỏ hơn.
  - Thêm cổng `msg_nopad_i` cho `sha256_padder`/`sha256_engine`: message đúng 64 byte, không padding, kết quả là trạng thái chuỗi. Keyring dùng chế độ này để tự tính trạng thái ipad/opad, key không ra phần mềm.
  - Chia đoạn và thu kết quả cùng theo vòng tròn lane 0→N−1 nên FIFO kết quả luôn đúng thứ tự.
  - AXIS tuser (lấy ở beat đầu): `{frame_id, stream_id, mode, hmac, keyslot}`. Lỗi: 1 proto_err, 2 slot chưa LOAD (message trả kết quả có cờ lỗi, không treo), 3 ghi CPU_DATA khi FIFO đầy.
- **Lý do:** luồng vào tuần tự 0,6–1 word/cycle còn mỗi engine chỉ nhận ≈ 0,25 word/cycle; engine hiện tại chỉ trả digest đã padding nên không tự tính được ipad/opad; thứ tự cố định giúp firmware ghép Merkle tầng 2 không cần bộ đệm sắp xếp.
- **Đã loại:** FIFO nhỏ (mất song song, không đạt 720p/1080p); bộ đệm chung + DMA xen kẽ (không dùng được cho đường MAC); firmware tính ipad/opad (key đi qua phần mềm); kết quả xong trước ra trước (firmware phải sắp lại).
- Kế hoạch: `/home/chidat/.claude/plans/keen-swinging-hinton.md` (P1–P6).

## [2026-12-14] D40 — Chi tiết hợp đồng sha256_cluster (P3)
- **Quyết định:**
  - Lỗi là **cờ bit dính w1c** `ERR_FLAGS` (proto, keyslot, cpu_full, mode), không phải mã số; message lỗi vẫn tạo một phần tử kết quả `err = 1` (digest 0) đúng vị trí để không treo luồng và không lệch thứ tự. Thêm cờ `mode` cho "hmac với VIDEO" (HMAC chỉ áp dụng cho message không chia đoạn) và mode 3 dự trữ.
  - Header leaf `SVPL ‖ chunk_idx` do **lane chèn ở đầu ra FIFO vào**, không nằm trong FIFO: FIFO vào chứa đúng 1024 word dữ liệu của một đoạn (header 2 word sẽ làm đoạn thành 1026 word, buộc FIFO 2048 word = 8 M9K). `RES_LEN` là số byte dữ liệu, không tính header.
  - Lấy kết quả: đọc `RES_META` **là pop** (xung `hw_re` trễ 1 cycle chốt snapshot cho `RES_FRAME_ID/LEN/CHUNK/DIGEST*`); `valid = 0` khi rỗng; APB truy cập ≥ 2 cycle nên hai lần đọc liên tiếp luôn ra hai phần tử khác nhau.
  - `soft_rst` hủy message, xóa FIFO, cờ lỗi, `PERF_*`, con trỏ vòng tròn; **giữ keyring** và cấu hình `CTRL`/`IRQ_EN`.
  - Đường CPU hỗ trợ cùng chế độ FILE/VIDEO như AXIS (cùng ingress); message rỗng ở đường CPU: TBD-004.
  - Manifest tạm thời (P3): top = `sha256_cluster_reg_top`, `depends: [apb_pkg]`, chưa khai báo tham số; P4 đổi top, khai báo `NumCores/InFifoDepth/ResFifoDepth/CpuFifoDepth/DoubleBuf`, thêm `sha256`, `prim_fifo_sync` và xóa waiver `lint/sha256_cluster.vlt`.
- **Lý do:** các chi tiết này nảy sinh khi viết `sha256_cluster_regs.yml` và SPEC; chọn theo hướng đơn giản nhất cho firmware và cho thông lượng đã đo (FIFO 32×1024 = 4 M9K).
- **Đã loại:** mã lỗi dạng số (chỉ giữ được một lỗi, mất lỗi trước); header nằm trong FIFO (FIFO gấp đôi); thanh ghi "pop" riêng thay cho đọc `RES_META` (thêm một lần ghi APB cho mỗi phần tử).
- **Phát hiện kèm theo (reggen):** biểu thức `addr_hit` của khối thanh ghi 30 thanh ghi thành một dòng 495 ký tự, vi phạm giới hạn 100 cột của lint → sửa generator (xuống dòng), thêm test `test_many_registers_keep_lines_within_100_columns` và mutant R15; `test_generated_rtl` nay chạy cả trên mọi `data/*_regs.yml` thật (sha256_cluster: 8/8 test cocotb trên Icarus và Verilator).

## [2026-12-14] D41 — Chốt thiết kế P4 sha256_cluster: job đẩy ở đầu message, độ dài in-band, FIFO CPU mang siêu dữ liệu, hoãn lệnh key
- **Quyết định:**
  - **Job đẩy ở đầu message/đoạn** (sửa bản nháp). Độ dài đi kèm dữ liệu trong FIFO vào: word 36 bit `{last, bytes[2:0], data[31:0]}` (`bytes` 0..4 = số byte hợp lệ của word cuối; 7 = beat vi phạm tkeep). `job_t` bỏ `n_words`/`last_keep`; lane tự đếm byte ra `len_bytes`. FIFO 1024×36 vẫn là 4 M9K (kiểm lại ở P6).
  - **Đường CPU:** mỗi lần ghi `CPU_DATA` đẩy một phần tử `{word, sof, last, last_keep, mode, hmac, keyslot, stream_id, frame_id}` vào FIFO CPU (`prim_fifo_sync`). Không dùng thanh ghi siêu dữ liệu chung. Message rỗng (TBD-004): `sof = 1, last = 1, last_keep = 0` + một lần ghi `CPU_DATA` bất kỳ, word bị bỏ. `last_keep > 4` → `proto`.
  - **PERF_BLOCKS do lane tự tính** từ độ dài: ⌊(L + 8)/64⌋ + 1 (VIDEO: L = len + 8), RAW = 1, bước ngoài HMAC +1, job lỗi 0; cộng khi trả kết quả. **Không sửa IP `sha256`.**
  - **Hoãn lệnh key:** `KEY_CMD.load/clear` ghi nhận thành `key_pend`; ingress không nhận message mới tới khi `hmac_inflight = 0`, rồi mới phát job khóa hoặc xóa slot. Message nhận trước lệnh dùng key cũ, nhận sau dùng key mới. Lệnh mới khi `busy` bị bỏ.
  - Lỗi tkeep do ingress kiểm (`bytes = 7`), lane trả `err = 1`; `proto_err_o` của engine không dùng.
- **Lý do:**
  - Bản nháp đẩy job ở cuối message: message FILE lớn hơn 1024 word làm FIFO vào đầy trong khi lane chưa có job nên không đọc → treo, vi phạm REQ-FUNC-001 (FILE dài vài MB). Đẩy job ở đầu và để độ dài đi cùng dữ liệu tránh được, lane còn bắt đầu băm sớm hơn.
  - `CPU_MSG_CTRL.sof/last` là thanh ghi `rw` không tự xóa (reggen không có hw-write cho `rw`) và dùng chung cho mọi word trong FIFO; chụp siêu dữ liệu theo từng lần ghi tránh làm hỏng message đang nằm trong FIFO.
  - Giữ IP `sha256` đã `verified` nguyên (không phải chạy lại regress/mutation, SPEC BLK-SHA256-001 giữ v1.1).
  - Hoãn lệnh key cho ngữ nghĩa rõ ràng, không cho HMAC trộn key cũ và mới (lane đọc ipad lúc bắt đầu bước trong và opad lúc bắt đầu bước ngoài); chỉ tốn một bộ đếm nhỏ, đổi key hiếm.
- **Đã loại:**
  - Job đẩy ở cuối message (deadlock FILE lớn).
  - Thêm `blk_done_o` vào engine (sửa IP đã verified, phải chạy lại regress, mutation và nâng SPEC lên v1.2).
  - Lane chốt ipad+opad lúc nhận job (≈ 2048 FF với 4 lane, nhân bản trạng thái dẫn xuất từ key, xóa bí mật khó hơn).
  - Chấp nhận race đổi key (có thể ra HMAC sai mà không báo lỗi).
  - Thanh ghi siêu dữ liệu CPU dùng chung (không tự xóa `sof/last`, hỏng message đang chờ trong FIFO).
- **Kèm theo:** TBD-002 (FSM) điền ở P4 khi có RTL; TBD-004 đóng bởi D41; TBD-008 (xóa bí mật trong lane) để sau P5. Kế hoạch: `notes/p4_cluster_rtl_plan.md`.

## [2026-12-14] D42 — REQ-PERF-001 đo với frame ≥ 64 đoạn (không phải 16)
- **Quyết định:** TEST-CL7/PPA-003 đo thông lượng bằng frame VIDEO ≥ 64 đoạn (256 KB); ngưỡng giữ ≥ 3,5× so với `NumCores = 1`.
- **Lý do:** với nguồn 1 word/cycle, đoạn thứ k chỉ bắt đầu sau (k−1)·1024 cycle nên cận lý tưởng của N đoạn là (N−1)·1024 + 4225 cycle; N = 16 cho tối đa 3,45× dù phần cứng hoàn hảo (yêu cầu cũ không thể đạt). N = 64: cận 3,93×. Bench thăm dò P4 (Verilator, chưa phải số chính thức): 64 đoạn n4 = 71 051 cycle, n1 = 271 726 cycle → 3,82×; 16 đoạn: 20 103 và 67 966 → 3,38× (cận 3,45×).
- **Đã loại:** hạ ngưỡng xuống 3,3× với 16 đoạn (che mất lỗi hiệu năng thật nếu có); sửa phần cứng (không có gì để sửa: lane đã chạy sát cận nguồn).

## [2026-12-14] D43 — Thanh ghi sha256_cluster ở APB `0x4000_7000`; bỏ khe AXI S4 của SHA
- **Quyết định:** thanh ghi cluster (cửa sổ 512 byte, `addr_width = 9`) đặt ở vùng APB, offset `0x0_7000` → `0x4000_7000`, IRQ PLIC nguồn 6. Khe AXI slave S4 (`0x5000_0000`) của v0.2 bỏ; DMA regs thành S4 (`0x5001_0000`), MAC regs thành S5 (`0x5002_0000`). Cổng dữ liệu AXIS của cluster không nằm trên crossbar mà nối trực tiếp qua bộ chọn nguồn (D37).
- **Lý do:** D33 chọn khối thanh ghi APB do reggen sinh; APB đã có bridge AXI→APB nên không cần thêm một slave AXI-Lite riêng; offset `0x0_7000` là ô trống kế SYSCTRL. Bớt một cổng master trên crossbar.
- **Đã loại:** giữ cluster làm AXI4-Lite slave riêng (phải viết thêm bridge, thêm cổng crossbar, không có lợi hiệu năng vì thanh ghi chỉ dùng cho điều khiển).

## [2026-12-14] D44 — Thứ tự làm: RTL → DV → tổng hợp FPGA chạy được trên board, xong hết mới sang physical design
- **Quyết định:** hoàn chỉnh toàn bộ chuỗi RTL → kiểm chứng (DV) → tổng hợp Quartus → nạp và chạy trên DE2-115 trước. Chỉ khi bản FPGA chạy được (luồng chính SIGN/VERIFY/FILE, mức A của D14) mới bắt đầu physical design (OpenLane2/SKY130 đến GDSII). Cấu hình ASIC trong spec (`NumCores` = 2, SRAM OpenRAM, bỏ MAC/SDRAM) giữ làm đích sau, chưa làm gì ở giai đoạn này.
- **Lý do (người dùng):** có kết quả chạy thật trên phần cứng sớm để kiểm chứng toàn hệ thống và làm demo; PD cần RTL đã ổn định, nên làm sau tránh phải làm lại khi RTL còn đổi.
- **Hệ quả:**
  - Việc thuộc PD tạm dừng: TBD-001 (độ sâu FIFO vào / OpenRAM cho ASIC), TBD-005/006/007 của BLK-SHA256CL-001 (SVA, scan, sdc riêng), TBD-008 (xóa bí mật trong lane) chỉ làm khi cần; thử chèn macro OpenRAM (D28.2); P2 của kế hoạch hạ tầng.
  - Ưu tiên sau P5–P6 của cluster: DMA (đường B) → SDRAM controller → ghép SoC (Ibex + crossbar + APB + cluster) → UART/GPIO/Timer → MAC + UDP (đường A) → VGA/SD (mức B) → nạp board. Mỗi khối vẫn phải đủ bộ file, DV và mutation (CLAUDE.md) trước khi sang khối kế.
  - Số liệu tổng hợp FPGA (LE, M9K, Fmax) là số chính thức của báo cáo giai đoạn này; số ASIC (µm², công suất) chưa có.
- **Đã loại:** làm song song FPGA và PD từng khối (RTL còn thay đổi nhiều, PD phải chạy lại nhiều lần); làm PD trước (không có kết quả chạy thật để kiểm chứng).

## [2026-12-14] D45 — Nới REQ-PPA-001: cluster n4 ≤ 25% LE (≤ 28 620 LE)
- **Quyết định:** ngưỡng diện tích của `sha256_cluster` (`NumCores = 4`, `InFifoDepth = 1024`, FPGA) nới từ ≤ 15% lên ≤ 25% LE của EP4CE115. Không sửa RTL để giảm diện tích ở giai đoạn này; tối ưu để sau khi ghép SoC và biết tổng LE thật. Fmax ≥ 50 MHz và các yêu cầu khác giữ nguyên.
- **Lý do:** bảng phân cấp Quartus (`fit.rpt`, n4 = 27 086 LE): 4 engine chiếm ≈ 13 800 LE, nên mọi phần còn lại chỉ được ≈ 3 400 LE trong mức 15%. Các tối ưu không làm chậm (ipad/opad của keyring vào M9K, bỏ mux 8:1 × 256 bit mỗi lane, hàng đợi job sâu 2, bỏ hoãn lệnh key) ước tính chỉ xuống ≈ 18%; muốn 15% phải thêm `DoubleBuf = 0` (engine chậm ≈ 20%) và đổi giao diện thanh ghi kết quả. 25% vẫn chừa chỗ cho Ibex, DMA, MAC, SDRAM trên chip 114k LE. Người dùng chọn.
- **Đã loại:** tối ưu ngay (tốn công khi chưa biết ngân sách SoC); cố đạt 15% bằng `DoubleBuf = 0` (giảm thông lượng, đổi giao diện).
- **Việc sau:** danh sách hướng tối ưu ở trên ghi trong `open_questions.md`, làm khi tổng LE của SoC vượt ngân sách.

## [2026-12-14] D46 — Bỏ hoãn lệnh key (thay một phần D41)
- **Quyết định:** `KEY_CMD.load/clear` được ingress thực hiện ngay ở ranh giới message kế tiếp, không chờ message HMAC đang chạy. Bỏ bộ đếm `inflight` trong ingress và cổng `hmac_done` của collect. Lệnh mới khi `KEY_STATUS.busy = 1` vẫn bị bỏ.
- **Lý do:** job khóa đi sau mọi message đã nhận và collect thu theo đúng thứ tự nhận, nên ipad/opad mới chỉ được ghi vào keyring sau khi mọi message trước đã trả kết quả, tức đã đọc xong key cũ (ipad ở beat đầu, opad ở đầu bước ngoài). Hành vi quan sát được không đổi: message nhận trước lệnh dùng key cũ; message nhận lúc key đang tính báo `ErrKeySlot` (slot bị vô hiệu từ `load_start`); message nhận sau khi xong dùng key mới. Mutation P5 đã chỉ ra việc hoãn là mutant tương đương.
- **Kiểm chứng:** `test_key_reload_between_messages` viết lại (33 message, thứ tự lớp kết quả key cũ → lỗi → key mới); mutant M29 (load không vô hiệu slot).
- **Đã loại:** giữ lớp bảo vệ thừa (tốn bộ đếm và logic, không quan sát được).

## [2026-12-14] D47 — Đưa debug CPU qua JTAG (khối SYSDBG) vào phạm vi SoC FPGA
- **Quyết định:** thêm khối SYSDBG: Debug Module + DTM của `pulp-platform/riscv-dbg` nối vào `debug_req_i` của Ibex, thêm một master AXI (cổng truy cập bus của DM) trên crossbar, đường JTAG qua `sld_virtual_jtag` của Quartus đi bằng cáp USB-Blaster (không tốn chân GPIO), phía PC dùng OpenOCD/gdb. Cấu hình ASIC bỏ khối này.
- **Lý do (người dùng):** debug chương trình trên Ibex bằng gdb khi bring-up, thay vì chỉ UART/SignalTap.
- **Việc phát sinh:** vendor riscv-dbg theo quy tắc mã nguồn mở (`docs/references/opensource/riscv_dbg/SPEC.md`, thư mục vendor riêng, quyết định D riêng khi vendor); cập nhật spec SoC (thêm master, bản đồ địa chỉ debug, `DbgTriggerEn`); chốt giao diện virtual JTAG ↔ DTM và bridge OpenOCD ở plan mode (Opus). Thứ tự làm chưa chốt: sau khi có SoC tối thiểu (Ibex + SRAM + UART + crossbar).
- **Đã loại:** không làm (người dùng chọn có); chỉ chừa chỗ.

## [2026-12-14] D48 — Mutation test dừng ở test FAIL đầu tiên của mỗi mutant
- **Quyết định:** `simflow.py mutate` đặt `COCOTB_MAX_FAILURES = 1`: mỗi mutant dừng ngay khi có một test FAIL. `--no-fail-fast` (`make mutate NOFF=1`) chạy hết bench. Thêm `make mutate ID="M1 M2"` để chạy riêng một số mutant. Số "F" khi dừng sớm gồm cả test chưa chạy (cocotb tính là FAIL). Test của thay đổi: `util/flow/test_simflow.py`.
- **Lý do (người dùng):** 29 mutant chạy hết 20 test mỗi mutant mất ≈ 30 phút (lần 2026-12-14); chỉ cần một test FAIL là đủ kết luận mutant bị bắt, chỉ mutant sống sót mới cần chạy hết. Cùng tinh thần quy tắc 12 trong CLAUDE.md. Đo thử: M1 + M29 mất 74 giây (trước đó khoảng 160 giây).
- **Đã loại:** gắn danh sách test riêng cho từng mutant (tốn công khai báo cho 29 mutant, làm sau nếu cần); chạy song song nhiều mutant (dùng chung build, chưa cần).

## [2026-12-14] D49 — UART0 tự thiết kế gọn kiểu OpenTitan, 8N1 cố định
- **Quyết định:** thanh ghi `CTRL` (tx_en, rx_en, loopback, `nco[15:0]`), `STATUS`, `RDATA` (pop bằng `hw_re`), `WDATA` (đẩy bằng `_qe`), `FIFO_CTRL`, `FIFO_STATUS`, `INTR_STATE`/`INTR_ENABLE`; baud bằng NCO 16 bit (`nco = 2^20 · baud / f_clk`, 115200 @ 50 MHz ≈ 2416); FIFO TX/RX 16 byte (`prim_fifo_sync`); RX lấy mẫu giữa bit sau bộ đồng bộ 2 FF; ngắt: tx_watermark, rx_watermark, tx_empty, rx_overflow, rx_frame_err. Không parity.
- **Lý do:** firmware là bare-metal của đồ án, ít thanh ghi, reggen sinh trực tiếp, dễ kiểm chứng; OpenTitan là nguồn tham khảo cùng họ với HMAC đã dùng. Người dùng chọn.
- **Đã loại:** tương thích 16550 (nhiều thanh ghi không dùng, byte lẻ khó với reggen, test phức tạp hơn).

## [2026-12-14] D50 — GPIO 32 vào / 32 ra tách riêng, ghi nguyên tử, ngắt theo sườn, lọc nảy
- **Quyết định:** `DATA_OUT` (rw), `OUT_SET/OUT_CLR/OUT_TGL` (wo), `DATA_IN` (ro, 2 FF), `INTR_RISE_EN`, `INTR_FALL_EN`, `INTR_STATUS` (w1c từng bit), `INTR_EN`, `FILTER_EN` + `FILTER_CYCLES` (lọc nảy nút KEY); `irq_o = |(INTR_STATUS & INTR_EN)`. Tham số `NumOut`, `NumIn`.
- **Lý do:** khớp spec §8 (LED/HEX ra, SW/KEY vào); SET/CLR/TGL tránh đọc-sửa-ghi khi ngắt và chương trình cùng ghi; nút bấm cơ học cần lọc nảy.
- **Đã loại:** chân hai chiều (board không cần); ngắt theo mức (khó dùng cho nút bấm).

## [2026-12-14] D51 — TIMER: 2 timer 32 bit + watchdog bark rồi bite qua SYSCTRL
- **Quyết định:** `PRESCALE` 16 bit chung; hai timer (`CTRL` en/periodic, `CMP`, `COUNT`); watchdog `WDT_CTRL` (en, lock), `WDT_BARK`, `WDT_BITE`, `WDT_COUNT`, `WDT_PET` (ghi giá trị magic mới nạp lại). Hết `BARK` → ngắt; hết `BITE` → `wdt_rst_o` tới SYSCTRL (reset toàn SoC, ghi `RESET_CAUSE`). Đầu vào `wdt_pause_i` dừng watchdog khi CPU ở debug mode. Một ngắt gộp `irq_o` (PLIC 3). Không trùng `mtime` của CLINT.
- **Lý do:** watchdog phải cứu được hệ thống treo (người dùng chọn bark + bite); pause tránh reset khi dừng ở breakpoint (D47).
- **Đã loại:** watchdog chỉ ngắt (không cứu được CPU treo).

## [2026-12-14] D52 — SYSCTRL kèm bộ điều khiển reset, thanh ghi ở miền reset nguồn
- **Quyết định:** `ID`, `VERSION`, `TARGET`, `CLK_STATUS` (`pll_locked`), `BOOT_MODE` (`boot_sel_i` = SW[17]), `RESET_CAUSE` (por, wdt, sw, dm; w1c), `SOFT_RESET` (khóa 0xA5), `SCRATCH0/1`. Bộ reset gộp `rst_por_ni`, `wdt_rst_i`, `ndmreset_i`, reset mềm; chốt nguyên nhân, kéo dài xung, nhả đồng bộ thành `rst_sys_no`. Cả khối thanh ghi ở miền `rst_por_ni` để `RESET_CAUSE` và `SCRATCH` sống qua reset hệ thống.
- **Lý do:** firmware cần biết lý do khởi động lại (watchdog hay debugger); một nơi duy nhất tạo reset hệ thống.
- **Đã loại:** để mỗi khối tự xử lý reset (không có nguyên nhân thống nhất).

## [2026-12-14] D53 — SYSDBG chia hai lớp: DTM di động của đồ án + bộ bọc `sld_virtual_jtag`
- **Quyết định:** vendor `pulp-platform/riscv-dbg` (Debug Module) vào `hw/vendor/riscv_dbg`; viết `sysdbg_dtm` (RTL của đồ án, theo RISC-V Debug Spec 0.13.2 mục 6) thay `dmi_jtag_tap`, nhận giao diện quét capture/shift/update; `sysdbg_vjtag_altera` (chỉ FPGA) bọc `sld_virtual_jtag`; top `sysdbg` (AUTO) ra `debug_req_o`, `ndmreset_o`, cổng slave `0x1A11_0000` (4 KB) và cổng SBA master dạng req/gnt/rvalid.
- **Lý do:** tách phần mô phỏng được (DTM + DM) khỏi phần chỉ có trên FPGA; không tốn chân GPIO, đi qua cáp USB-Blaster có sẵn.
- **Đã loại:** `dmi_jtag_tap` nguyên bản trên chân GPIO (cần đầu dò ngoài; giữ làm phương án dự phòng).

## [2026-12-14] D54 — SYSDBG đợt đầu dừng ở mô phỏng và biên dịch Quartus; chưa nối Ibex/crossbar, chưa thử OpenOCD
- **Quyết định:** đợt này giao RTL + mô phỏng (DTM bằng mô hình quét JTAG, DM với hart giả, SBA với bộ nhớ giả) + biên dịch Quartus có `sld_virtual_jtag`. Nối Ibex, crossbar (slave `0x1A11_0000`, master SBA) và thử OpenOCD/gdb để sau (cần vendor `pulp-platform/axi` và board).
- **Lý do:** chưa có board để thử; adapter AXI↔mem phụ thuộc vendor AXI.
- **Rủi ro:** OpenOCD qua `sld_virtual_jtag` bằng USB-Blaster có thể không chạy trơn; dự phòng là đưa JTAG ra header GPIO.

## [2026-12-14] D55 — Làm song song 5 ngoại vi bằng 5 subagent trong worktree riêng
- **Quyết định:** bước 0 trong phiên chính (bộ lái APB dùng chung `hw/dv/common/apb_master.py`, spec SoC v0.4, ghi D49–D55, commit); rồi 5 subagent Sonnet (UART, GPIO, TIMER, SYSCTRL, SYSDBG), mỗi cái một worktree, chỉ sửa `hw/ip/<ip>/**` và tài liệu tham khảo của chính nó; cấm sửa `Makefile`, `util/**`, `docs/spec/**`, `fpga/**`, `CLAUDE.md`, README tham khảo, `open_questions.md`, `00_overview.md`. Phiên chính gộp theo thứ tự UART → GPIO → TIMER → SYSCTRL → SYSDBG, chạy `make gen check lint` sau mỗi lần gộp, rồi tổng hợp Quartus một lượt.
- **Lý do:** bốn khối APB độc lập nhau; dải file tách bạch nên tránh xung đột gộp; các file dùng chung chỉ phiên chính sửa.
- **Đã loại:** làm tuần tự (chậm); cho agent sửa file dùng chung (xung đột).

## [2026-12-14] D56 — Hậu tố `_wrapper` cho file dùng Emacs AUTO; kiểm bằng `make check`
- **Quyết định:** file RTL dùng Emacs verilog-mode AUTO phải có tên `*_wrapper` (dạng `<ip>_wrapper`, hoặc `<ip>_<giao-tiếp>_wrapper` khi một IP có nhiều wrapper), **trừ module `top:` của manifest IP** giữ tên IP (`sha256_cluster`, `uart`, `sysdbg`...). Ngược lại file tên `*_wrapper` bắt buộc có vùng AUTO. `ipgen validate` (trong `make check`) kiểm cả hai chiều; `<ip>_reg_top` (reggen sinh) và `top_*`/`chip_*` không đổi. Guide `naming_and_coding.md` v1.1 thay `_wrap` bằng `_wrapper`.
- **Lý do (người dùng):** nhìn tên file biết file do Emacs sinh. Chọn chữ đủ `wrapper` theo cách lowRISC đặt trong mã vendor (`prim_pad_wrapper`), `_wrap` chưa file nào dùng nên đổi không tốn gì.
- **Đã loại:** đổi cả top của IP thành `*_wrapper` (phải đổi manifest `top:`, SPEC, bench, tổng hợp và tên IP không còn trùng tên module); giữ `_wrap`.
- **Hệ quả:** mọi wrapper sắp tới (Ibex + cầu OBI→AXI, adapter debug AXI↔mem, ghép SoC) đặt tên `*_wrapper`. Test: `util/ipgen/test_ipgen.py` (5 test mới, kiểm bằng cách tắt quy tắc thì 2 test fail).

## [2026-12-14] D57 — Nguyên tắc vendor hay tự viết: vendor khi chỉ cần bọc wrapper, cần thêm cầu/logic thì tự viết
- **Quyết định:** với mỗi khối mới, tìm IP mã nguồn mở tương ứng trước. Nếu kéo về chỉ cần **bọc `*_wrapper` (nối dây, tie-off tín hiệu không dùng, đổi tên cổng)** là đủ thì dùng vendor (vào `hw/vendor/<tên>/`, kèm quyết định và `SPEC.md` theo CLAUDE.md quy tắc 2, 3). Nếu phải **thêm cầu giao thức, thêm logic, đổi ngữ nghĩa thanh ghi hoặc sửa mã upstream** (ví dụ TL-UL→APB, thêm lọc nảy, đổi bark/bite) thì **tự viết RTL**. Giấy phép phải cho phép (Apache-2.0, Solderpad, MIT...).
- **Lý do (người dùng):** tiết kiệm công cho phần chuẩn, giữ phần tự thiết kế cho nơi đồ án có yêu cầu riêng; tránh vendor kéo theo cầu/logic thêm khiến phần "bọc" lớn hơn việc tự viết.
- **Áp dụng:** đã đúng nguyên tắc: Ibex, `riscv-dbg` Debug Module (D53), `pulp-platform/axi` (kế hoạch). Các khối kế tiếp phải được đánh giá theo tiêu chí này trước khi plan (CLINT, PLIC, SPI, SD host, DMA, MAC, SDRAM controller): ghi kết quả đánh giá (vendor đủ hay không, vì sao) vào quyết định của khối. Chưa kiểm ứng viên cụ thể nào trong phiên này; phải clone và đọc trước khi kết luận.
- **Đã loại:** luôn tự viết (tốn công cho khối chuẩn lớn); luôn vendor kể cả khi phải thêm cầu và sửa (mã khó kiểm chứng, khó bảo trì).

## [2026-12-14] D58 — GPIO giữ tự thiết kế (D50) sau khi đánh giá `pulp-platform/apb_gpio` theo D57
- **Quyết định:** GPIO tiếp tục là IP tự viết (nhánh agent `dacb78b`, D63–D65). Không vendor `apb_gpio`.
- **Đánh giá (tải `apb_gpio` v0.2.0, commit `c40620846e0029e09d989e33cb3132fbdcfc6c6f`, Solderpad 0.51; đọc `rtl/apb_gpio.sv`, 785 dòng, không phụ thuộc thư viện nào):** nói APB sẵn nên về bus chỉ cần bọc. Nhưng: (1) không có `OUT_TGL` và không có bộ lọc nảy phím (D50 yêu cầu); (2) `INTSTATUS` xóa khi đọc, không phải w1c; (3) `interrupt` là xung 1 chu kỳ, không phải mức như quy ước ngắt của SoC (spec §8.1), nên wrapper phải thêm latch; (4) `PREADY` và `PSLVERR` được khai báo nhưng mã không gán, wrapper phải buộc `PREADY = 1`, `PSLVERR = 0`; (5) cần ánh xạ 64 chân hai chiều thành nhóm ra/nhóm vào. Mục (1), (3) là thêm tính năng/logic nên theo D57 không còn là "chỉ bọc wrapper".
- **Lý do (người dùng):** giữ yêu cầu D50 (SET/CLR/TGL, lọc nảy phím, ngắt mức) và tự viết; GPIO của agent đã xong và kiểm chứng (21 mutant).
- **Đã loại:** dùng `apb_gpio` kèm wrapper có latch ngắt (chấp nhận mất TGL và lọc nảy, debounce bằng phần mềm).

## [2026-12-14] D63 — GPIO: tách DATA_OUT (ghi) và DATA_OUT_RB (đọc lại)
- **Quyết định:** `DATA_OUT` (0x00) là `wo` (ghi toàn bộ đầu ra), đọc giá trị đầu ra hiện tại ở thanh ghi `DATA_OUT_RB` (0x10, `ro`). `OUT_SET`/`OUT_CLR`/`OUT_TGL` là `wo`, đọc ra 0. Thêm `CFG` (0x30, ro: `num_out`, `num_in`). Bản đồ thanh ghi chi tiết nằm ở `hw/ip/gpio/data/gpio_regs.yml`.
- **Lý do:** D50 ghi `DATA_OUT (rw)`, nhưng reggen không có trường `rw` mà phần cứng sửa được (OpenTitan dùng `hwext`), trong khi OUT_SET/CLR/TGL phải đổi giá trị đã ghi. Brief cấm sửa `util/**`, nên tách hai thanh ghi để dùng nguyên tính năng sẵn có (wo + `_qe`, ro).
- **Đã loại:** sửa reggen thêm `hwext` (ngoài phạm vi đợt này; đề xuất làm sau để gộp lại thành một thanh ghi rw); giữ `DATA_OUT` rw riêng rồi đặt đầu ra = XOR/OR với nó (đọc lại sai sau OUT_SET/CLR/TGL).

## [2026-12-14] D64 — GPIO: quy tắc lọc nảy theo chân, bộ đếm 20 bit
- **Quyết định:** mỗi chân vào đi qua hai FF đồng bộ rồi (nếu `FILTER_EN[i] = 1`) bộ lọc: giá trị mới chỉ được chấp nhận khi `sync2` khác giá trị đã chấp nhận liên tiếp `N = FILTER_CYCLES` cycle; xung dài M cycle (đã đồng bộ) qua khi `M >= N`, bị loại khi `M < N`; giá trị trở về mức đã chấp nhận thì đếm lại từ 0; `N = 0` hoặc `1` chấp nhận ngay. Lọc tắt: giá trị đi thẳng sau đồng bộ, bộ lọc bám theo `sync2` để bật lọc giữa chừng không sinh sườn giả. `FILTER_CYCLES` rộng 20 bit (tối đa 1 048 575 cycle = 20,9 ms ở 50 MHz), mỗi chân một bộ đếm 20 bit.
- **Lý do:** nút KEY nảy vài ms (cần vài trăm nghìn cycle ở 50 MHz), nên ngưỡng phải là thanh ghi; quy tắc "đếm lại khi trở về" chống nhiễu xung ngắn lặp lại; bám theo khi tắt tránh sườn giả.
- **Đã loại:** ngưỡng cố định kiểu OpenTitan (16 cycle, quá ngắn cho nút bấm); bộ đếm chung dùng prescaler (không chính xác theo từng chân); đếm cộng dồn không về 0 (nhiễu lặp lại bị chấp nhận). Chi phí: 32 × 20 FF ≈ 640 FF cho bộ đếm (số LE đo ở phiên tổng hợp chung).

## [2026-12-14] D65 — GPIO: ngữ nghĩa sự kiện, thứ tự ưu tiên và độ trễ
- **Quyết định:** (1) sự kiện sườn = so giá trị sau đồng bộ/lọc với chính nó trễ một cycle; reset về 0 nên chân đang ở mức cao sau reset là một sườn lên nếu `INTR_RISE_EN` đã bật (mặc định tắt). (2) `INTR_STATUS` là w1c từng bit; sự kiện cùng cycle với lệnh xóa thì sự kiện thắng (set thắng, reggen). (3) `irq_o = OR(INTR_STATUS AND INTR_EN)`, mức, tổ hợp. (4) Ghi `DATA_OUT`/`OUT_*` có hiệu lực ở `gpio_out_o` 1 cạnh clock sau cạnh ACCESS (xung `qe` của reggen). (5) Hai lệnh ghi đầu ra không thể trùng cycle (APB tuần tự); RTL vẫn định nghĩa thứ tự ưu tiên DATA_OUT > SET > CLR > TGL để xác định; không kiểm được qua APB nên không có mutant. (6) Độ trễ chân → `irq_o` là 3 cạnh khi không lọc, `3 + max(N,1)` khi lọc. (7) `NumOut`, `NumIn` trong 1..32; bit thanh ghi ở trên dải đọc/ghi như thanh ghi thường nhưng không có tác dụng (DATA_IN, DATA_OUT_RB, INTR_STATUS đọc 0).
- **Lý do:** đủ để mô hình Python và test dùng làm hợp đồng; set thắng tránh mất sự kiện khi phần mềm xóa cờ đúng lúc có sườn mới.
- **Đã loại:** xóa thắng (mất sự kiện); ghi đầu ra có hiệu lực cùng cạnh ACCESS (cần tổ hợp từ PWDATA tới chân, kéo dài đường tới pad); ngắt theo mức (D50).

## [2026-12-14] D66 — TIMER: `wdt_rst_o` là mức giữ tới reset; `lock` chốt trạng thái bật; bộ đếm đứng sau bite
- **Quyết định:** khi `WDT_COUNT` đạt `BITE`, flop `rst_q` lên 1 và `wdt_rst_o` giữ 1 cho tới khi `rst_ni` (reset hệ thống do SYSCTRL tạo) xóa; tắt watchdog, pet hay xóa cờ không hạ được. Sau bite bộ đếm đứng, pet bị bỏ qua. `WDT_CTRL.lock` chốt trạng thái bật chỉ khi ghi 1 lúc watchdog đang bật (ghi lúc chưa bật bị bỏ qua); sau khóa, ghi `en` = 0 không tắt được; đọc `active`/`locked` để biết trạng thái thật. Bên tích hợp phải reset chính `timer` bằng `rst_ni` trong reset do `wdt_rst_o` gây ra.
- **Lý do:** SYSCTRL chỉ cần chốt nguyên nhân từ một mức (không mất sự kiện nếu reset trễ); khóa khi chưa bật sẽ tắt watchdog vĩnh viễn (bẫy cho firmware). `active`/`locked` đọc được vì `en` chỉ là giá trị ghi, reggen không cho phần cứng ghi đè trường `rw`.
- **Đã loại:** xung 1 cycle (SYSCTRL phải bắt đúng cạnh); bắn lại mỗi tick như OpenTitan (phức tạp cho SYSCTRL, không thêm giá trị); khóa luôn cả `BARK`/`BITE` (reggen chưa có khóa ghi theo cờ, ghi vào TBD-001 của SPEC timer).

## [2026-12-14] D67 — TIMER: cấu hình watchdog hợp lệ là 1 <= BARK < BITE; sai thì không chạy; bật lại đếm từ 0
- **Quyết định:** `cfg_ok` = (`BARK` != 0) và (`BARK` < `BITE`). Không hợp lệ: bộ đếm đứng (giữ giá trị), `WDT_CTRL.cfg_err` = 1, không bark, không bite (fail-open, firmware phải đọc `cfg_err`). Giá trị reset `BARK` = `0x7FFF_FFFF`, `BITE` = `0xFFFF_FFFF` (hợp lệ, bật mà chưa cấu hình không reset ngay). `en` 0 sang 1: đếm từ 0, cho phép bark mới, cờ `INTR_STATE` cũ vẫn dính tới w1c; `en` = 0 xóa COUNT và `bark_seen` nhưng không xóa `rst_q`. Bark một lần mỗi chu kỳ pet (cờ `bark_seen`).
- **Lý do:** mặc định 0 của OpenTitan làm bite ngay khi bật; cấu hình ghi dở (BARK ghi trước BITE) không được gây reset nhầm.
- **Đã loại:** fail-safe (reset ngay khi cấu hình sai: reset nhầm trong lúc firmware đang cấu hình); chặn ghi `en` khi cấu hình sai (reggen không hỗ trợ).

## [2026-12-14] D68 — TIMER: pet bằng magic `0x5045_5421`; pet sai đếm và báo; pet thắng tick; chạm CMP dùng `>=`
- **Quyết định:** `WDT_PET` ghi đúng `0x5045_5421` nạp lại bộ đếm (tác dụng ở cạnh thứ hai sau pha access, thắng tick cùng cycle). Ghi giá trị khác: không đổi bộ đếm, tăng `WDT_BADPET` (8 bit, bão hòa 255, chỉ reset xóa) và đặt cờ `INTR_STATE.wdt_badpet`. Timer thường: chạm khi `COUNT + 1 >= CMP` (CMP = 0 như 1), chu kỳ `CMP` tick; one-shot dừng và `done` = 1, chạy lại bằng `en` 0 rồi 1. `PRESCALE`: tick khi `pre >= div`, đổi `div` có hiệu lực ngay.
- **Lý do:** magic chống pet nhầm do con trỏ lạc; `>=` thay `==` để hạ `CMP` dưới COUNT không phải chờ 2^32 tick; kiểm bằng mô hình Python theo cycle vì không có chuẩn chính thức.
- **Đã loại:** pet bằng ghi 0 như OpenTitan (con trỏ lạc dễ pet nhầm); so sánh `==` (bỏ lỡ khi CMP đổi lúc chạy).

## [2026-12-14] D69 — SYSCTRL: thời gian reset theo cycle, nguồn mức, nguồn đến lúc đang giữ reset nạp lại bộ đếm
- **Quyết định:** `sysctrl_rstctrl` gồm bộ đếm lùi `ResetCycles` (mặc định 16, hợp lệ 2..255) và bộ đồng bộ nhả 2 FF; mọi flop chạy trên `rst_por_ni`. Nguồn (`wdt_rst_i`, `ndmreset_i`, reset mềm) là **mức**, lấy mẫu ở sườn lên `clk_i`; một xung 1 clock là đủ. Cạnh lấy mẫu thấy nguồn: nạp lại bộ đếm, xóa bộ đồng bộ nên `rst_sys_no` hạ xuống sau cạnh đó (một cạnh trễ) và thấp **`ResetCycles + 2` clock** kể từ cạnh lấy mẫu nguồn **cuối cùng**. Nguồn đến lúc đang giữ reset hoặc đang nhả (kể cả đúng cạnh `rst_sys_no` sắp lên) nạp lại bộ đếm và ghi đè nhả: tổng thời gian `d + ResetCycles + 2` nếu nguồn thứ hai đến sau `d` clock (`d <= ResetCycles + 2`), hai đoạn riêng nếu muộn hơn. Nguồn giữ mức cao giữ hệ thống trong reset. Bit `RESET_CAUSE` đặt cùng cạnh lấy mẫu (nhiều bit nếu nhiều nguồn), kể cả khi đang giữ reset. Sau reset nguồn, `rst_sys_no` nhả sau `ResetCycles + 2` mẫu kể từ cạnh xuống đầu tiên có `rst_por_ni` cao.
- **Lý do:** thời gian xác định theo cycle, kiểm được bằng mô hình Python độc lập; nguồn mức đơn giản và không mất sự kiện; nạp lại bộ đếm bảo đảm mọi module có ít nhất `ResetCycles + 2` clock reset sau nguồn cuối. Cách ghi nhận nguyên nhân (nhiều bit, w1c, chỉ đặt bằng phần cứng, `por` bằng 1 từ reset nguồn) lấy khái niệm từ OpenTitan `rstmgr` (`RESET_INFO`, REF-OTRSTMGR-001).
- **Đã loại:** nguồn dạng xung chốt (cần thêm thanh ghi chốt và trạng thái xóa); bỏ qua nguồn đến lúc đang giữ reset (có thể rút ngắn thời gian reset của nguồn sau); đếm riêng cho từng nguồn.

## [2026-12-14] D70 — SYSCTRL: `rst_por_ni` nhả đồng bộ do chip top bảo đảm; không đồng bộ lại bên trong
- **Quyết định:** hợp đồng tích hợp (ASM-002): `rst_por_ni` đặt bất đồng bộ nhưng NHẢ đồng bộ với `clk_i` (chip top gộp `KEY[0]`, `pll_locked` rồi qua bộ đồng bộ reset). SYSCTRL không thêm bộ đồng bộ cho `rst_por_ni`; khối thanh ghi và `sysctrl_rstctrl` nối thẳng vào nó, `rst_sys_no` đặt bất đồng bộ khi `rst_por_ni` thấp và nhả qua 2 FF. `pll_locked_i` và `boot_sel_i` qua 2 FF vào miền `rst_por_ni`; `BOOT_MODE` và `CLK_STATUS` phản ánh giá trị **hiện tại** của chân (không chốt lúc reset).
- **Lý do:** bộ đồng bộ reset nguồn là việc của chip top (làm ở bước ghép SoC), tránh hai tầng đồng bộ chồng nhau; OpenTitan cũng đồng bộ POR ở `rstmgr_por` nhưng chạy clock AON riêng. Firmware đọc `BOOT_MODE` sớm ở lần boot.
- **Đã loại:** đồng bộ `rst_por_ni` bên trong (thêm 2 clock, cần xử lý reset cause/scratch theo reset đã đồng bộ); chốt `BOOT_MODE` tại thời điểm nhả por (thêm trạng thái, firmware không cần).

## [2026-12-14] D71 — SYSCTRL: chi tiết thanh ghi (khóa 8 bit, VERSION theo manifest, bit tính năng)
- **Quyết định:** `SOFT_RESET.key` rộng 8 bit `[7:0]`, kích reset khi giá trị ghi có `[7:0] = 0xA5`, bit `[31:8]` bị bỏ qua; khóa sai bị bỏ qua, không lỗi bus; ghi một phần (PSTRB khác 4'b1111) là lỗi bus theo reggen và không kích reset. `ID` = `0x5359_5343` ("SYSC"). `VERSION` (major/minor/patch) trùng `version` trong manifest (hiện 1.0.0); đổi manifest phải đổi hằng trong RTL. `TARGET` gồm `target` (tham số `SocTarget`), bốn bit tính năng cố định bằng 1 và `reset_cycles` (= `ResetCycles`, để firmware biết). Nhiễu xuất hiện giữa hai sườn clock trên `wdt_rst_i`/`ndmreset_i` không được lấy mẫu (hợp đồng: nguồn là đầu ra thanh ghi cùng `clk_i`, không glitch).
- **Lý do:** khớp D52; khóa 8 bit đủ cho 0xA5 và đơn giản với reggen; chỉ báo `reset_cycles` giúp driver tính thời gian chờ.
- **Ghi chú:** `ID` khai báo `hw_re: true` dù không dùng xung `id_re`, chỉ vì test chung `util/reggen/test_reggen.py::test_generated_rtl` bắt buộc mỗi `*_regs.yml` thật có ít nhất một thanh ghi `hw_re` (`util/**` ngoài phạm vi sửa của đợt này). Bỏ khai báo khi test chung được nới lỏng (báo phiên chính).
- **Đã loại:** khóa 32 bit (không cần); đưa `VERSION` thành tham số (thêm cấu hình không có lợi).

## [2026-12-14] D59 — Một SoC duy nhất cho FPGA và ASIC: lõi RTL dùng chung, khác biệt chỉ ở lớp đích (target)
- **Quyết định (người dùng):** SoC chạy ổn trên FPGA phải là chính thiết kế đó đi tiếp sang physical design để ra GDSII, không phải hai thiết kế khác nhau. Mọi khác biệt FPGA/ASIC gom vào một số ít chỗ cố định:
  1. **Lõi chung, cùng RTL:** Ibex, crossbar, cầu APB, UART/GPIO/TIMER/SYSCTRL/CLINT/PLIC, SHA cluster (`NumCores`), DMA, SYSDBG, SPI0. Cùng bản đồ địa chỉ; thiết bị không có trong cấu hình ASIC thì không được ánh xạ (truy cập trả DECERR).
  2. **Lớp đích (chỉ chỗ này được khác):** (a) bộ nhớ và ROM qua một module bao `prim_ram_*`/`prim_rom` có cùng cổng, FPGA suy ra M9K, ASIC dùng macro OpenRAM hoặc flop (D28), ROM sinh từ `.hex` bằng cùng một script; (b) clock/PLL và pad nằm trong `chip_<board>` (`chip_de2115`, `chip_sky130`), lõi chỉ nhận `clk_sys` và `rst_por_ni`; (c) ngoại vi chỉ có trên FPGA (MAC, SDRAM controller, VGA, flash NOR) gắn qua AXI/APB và bật bằng tham số cấu hình (`top_fpga`, `top_asic`); (d) bộ chuyển giao tiếp debug: virtual JTAG hoặc FTDI trên FPGA, TAP thật với chân JTAG trên ASIC (D53); (e) nguồn khởi động: NOR trên FPGA, SPI flash trên ASIC, sau một hàm đọc ảnh chung `boot_read` (xem boot spec).
  3. **Quy tắc cho RTL lõi (viết cho ASIC ngay từ đầu):** một miền clock `clk_sys` (D27); không khởi tạo primitive riêng của Intel (altsyncram, PLL...) trong lõi, chỉ suy ra; không latch, không tri-state trong lõi; reset bất đồng bộ nhả đồng bộ theo `rst_sys_no`; CDC chỉ qua module riêng đã đánh dấu; không dùng giá trị khởi tạo (`initial`) làm hành vi bắt buộc ngoài ROM/RAM; mọi tham số theo cấu hình đều khai báo ở `top_*`.
  4. **Kiểm chứng cả hai cấu hình:** bench SoC chạy được với `top_fpga` và `top_asic`; số liệu LE/Fmax (FPGA) và diện tích/timing (ASIC) đều dùng cùng lõi.
- **Lý do:** tránh hai nhánh thiết kế lệch nhau, mọi bug sửa một lần; GDSII phải là sản phẩm của thiết kế đã chạy trên board.
- **Đã loại:** làm bản ASIC riêng sau khi FPGA xong (hai thiết kế, phải kiểm chứng lại toàn bộ).
- **Đề xuất kèm theo (chưa chốt, chờ người dùng):** thêm một cổng kiểm tra "sẵn sàng cho ASIC" rất nhẹ: chạy tổng hợp Yosys với thư viện SKY130 cho từng IP (chỉ báo latch, ô lạ, diện tích ước), không làm floorplan hay P&R. Việc này không làm PD sớm (D44 giữ nguyên) mà chỉ bắt lỗi kiểu FPGA từ sớm.

## [2026-12-14] D77 — Không làm flash NOR trên FPGA; khởi động FPGA bằng ROM + UART (số D77 để tránh trùng D60–D62, D72–D76 của nhánh chưa gộp)
- **Quyết định (người dùng):** bỏ flash NOR song song của DE2-115 khỏi phạm vi SoC FPGA. Nguồn khởi động FPGA: ROM bootloader trong FPGA (M9K, nạp `.hex` lúc tổng hợp) + nạp chương trình qua UART (`SW[17]`) vào SRAM/SDRAM; thêm JTAG (halt-on-reset rồi nạp bằng SBA) khi debug; thẻ SD (SPI mode) làm sau cùng SD host. Bỏ mục flash của mức C trong D14.
- **Lý do:** bớt một IP (bộ điều khiển NOR) và một nhánh khởi động chỉ có trên FPGA; ASIC không dùng NOR nên không phục vụ mục tiêu D59. Bitstream vẫn nạp qua USB-Blaster hoặc EPCS64 như thường.
- **Đã loại:** flash NOR làm nơi lưu firmware (nạp một lần, chạy độc lập sau khi bật nguồn). Đổi lại, mỗi lần bật nguồn phải nạp lại chương trình bằng UART hoặc JTAG; chấp nhận cho giai đoạn phát triển và demo.
- **Hệ quả:** boot spec chỉ còn hai nguồn FPGA (UART, JTAG) và một nguồn ASIC (SPI flash hoặc UART, để giai đoạn PD); lớp `boot_read` chỉ cần khi làm SPI flash ASIC. Muốn firmware tồn tại sau khi tắt nguồn trên FPGA thì phải khởi tạo vào ROM (tổng hợp lại hoặc cập nhật nội dung M9K), hoặc làm lại phương án flash sau.

## [2026-12-14] D60 — UART: thời gian theo tick x16 chung; RX lấy mẫu giữa bit, bắt khung bằng sườn xuống
- **Quyết định:** một bộ NCO 16 bit (tràn → tick x16) dùng chung cho bộ phát và bộ thu. Phát: mỗi bit đúng 16 tick, khung liên tiếp cách nhau đúng 160 tick (không chèn bit nghỉ khi FIFO còn byte). Thu: bắt đầu khung ở sườn xuống của đường đã đồng bộ (2 FF + 1 FF trễ), kiểm lại start bit sau 8 tick (thấp mới nhận, cao thì coi là nhiễu hẹp), lấy mẫu mỗi 16 tick; stop = 1 thì đẩy byte, stop = 0 thì báo `rx_frame_err` và bỏ byte. Sau khung lỗi chỉ nhận khung mới khi đường đã lên 1 rồi xuống lại, nên "break" giữ thấp lâu chỉ sinh một lỗi và không sinh byte rác. Dung sai baud: yêu cầu ±2%; thiết kế và test chịu được ±4% (giới hạn lý thuyết khoảng ±5%).
- **Lý do:** giống OpenTitan (D49) nhưng gọn; sườn xuống thay vì mức thấp để break không lặp lỗi; phép kiểm 8 tick lọc nhiễu hẹp mà không cần bộ lọc riêng.
- **Đã loại:** bắt khung theo mức thấp (break sinh chuỗi khung lỗi và một byte rác ở cuối, đã thành mutant M12); lấy mẫu 3 điểm bỏ phiếu theo đa số (tốn thêm logic, 8N1 ở 50 MHz không cần); thêm bit nghỉ giữa các khung phát (mất thông lượng).

## [2026-12-14] D61 — UART: ngắt mức/xung, ngưỡng watermark theo số byte, loopback giữ chân phát
- **Quyết định:** `INTR_STATE` là w1c. `tx_watermark` (mức TX < `txilvl`), `rx_watermark` (mức RX >= `rxilvl`) và `tx_empty` là sự kiện MỨC: phần cứng đặt bit mỗi cycle khi điều kiện còn đúng, nên bit không xóa được tới khi điều kiện hết (ghi 1 lúc đó mới xóa); sau reset `tx_watermark` và `tx_empty` lên ngay. `rx_overflow` và `rx_frame_err` là sự kiện XUNG, dính tới khi ghi 1. Ngưỡng watermark là số byte 0..16 (reset 1 cho cả hai), không mã hóa lũy thừa 2. `irq_o = |(INTR_STATE & INTR_ENABLE)`. Loopback (`CTRL.loopback`): bộ thu nghe đường ra của bộ phát (bỏ qua chân `uart_rx_i`), chân `uart_tx_o` vẫn phát bình thường.
- **Lý do:** sự kiện mức theo OpenTitan nên firmware dùng được mẫu "xử lý tới hết rồi mới xóa"; ngưỡng theo số byte dễ lập trình và dễ kiểm chứng (quét ngưỡng 0..17); giữ chân tx phát giúp bắt khung bằng logic analyzer khi loopback.
- **Đã loại:** ngưỡng lũy thừa 2 của OpenTitan (khó test toàn dải, không có lợi với FIFO 16); loopback giữ `uart_tx_o` ở 1 (mất khả năng quan sát); ngắt `tx_done` riêng (đã có `STATUS.txidle` để polling).

## [2026-12-14] D62 — UART: ngữ nghĩa FIFO, cờ trạng thái và cổng enable
- **Quyết định:** `tx_empty` và `STATUS.txempty` = FIFO TX rỗng (bộ dịch có thể còn gửi byte cuối); `STATUS.txidle` = FIFO rỗng và bộ dịch rảnh. Ghi `WDATA` khi FIFO TX đầy: bỏ byte, không báo lỗi (firmware kiểm `txfull`). Nhận khi FIFO RX đầy: bỏ byte mới, giữ 16 byte cũ, đặt `rx_overflow`. Đọc `RDATA` khi rỗng trả 0 và không pop. `tx_en = 0` chỉ chặn khung MỚI (khung đang gửi gửi xong, byte kế nằm lại FIFO); `rx_en = 0` hủy khung đang thu. `FIFO_CTRL.txrst` không cắt byte đang gửi. `CTRL.nco` reset 2416 (115200 @ 50 MHz). Cửa sổ thanh ghi 32 byte (`addr_width` 5): mọi word đều có thanh ghi, PSLVERR chỉ cho địa chỉ không căn word hoặc PSTRB không đầy đủ (hành vi reggen).
- **Lý do:** đủ cho firmware bare-metal của đồ án; tách `txempty` và `txidle` để firmware chờ đúng thời điểm tắt clock hoặc đổi baud; tránh mất byte cũ khi tràn (đúng thứ tự nhận).
- **Đã loại:** ghi đè byte cũ khi RX tràn (mất thứ tự); báo PSLVERR khi ghi WDATA lúc đầy (làm phức tạp driver); `nco` reset 0 (UART im lặng tới khi firmware cấu hình, dễ nhầm lúc bring-up).

## [2026-12-14] D72 — Vendor `riscv-dbg` (commit cố định) + `fifo_v3` của `common_cells` vào `hw/vendor/riscv_dbg/`
- **Quyết định:** `pulp-platform/riscv-dbg` commit `643607e19df3435cfd77cc56143e2637f5900a6e` (master, 2026-09-15, sau v0.10.1) vào `hw/vendor/riscv_dbg/riscv_dbg/` (giữ `src/`, `debug_rom/`, 3 file `doc/`, license; bỏ `tb/`, `ci/`, `sva/`); `common_cells` tag v1.40.0 (`1281545696eb3fcba50ec5b4275993476a3c710e`) chỉ lấy `src/fifo_v3.sv`, `include/common_cells/assertions.svh`, LICENSE vào `hw/vendor/riscv_dbg/common_cells/`. Mã giữ nguyên, không sửa, không chép vào `rtl/`. Không vendor `tech_cells_generic` (dm_top không dùng). SPEC: `docs/references/opensource/riscv_dbg/SPEC.md` (VND-RISCVDBG-001) + PDF; chuẩn: `docs/references/specs/riscv-debug-spec-0.13.2.pdf`. Tên thư mục dùng gạch dưới (không `-`) để hợp lệ với mẫu đường dẫn của manifest.
- **Lý do:** DM đã dùng trong CVA6/CV32E40P/Ibex; chỉ cần `fifo_v3` làm phụ thuộc. Chọn master vì có sửa lỗi resume/resumeack mà v0.10.1 chưa có (CHANGELOG "Unreleased").
- **Đã loại:** tag `v0.10.1` (`deed17e18c`, giữ làm phương án lùi nếu master gây lỗi với gdb); vendor đủ `common_cells` v2 (nhánh master đã đổi tên `cc_*`, không còn `cdc_2phase_clearable` tên cũ); chép mã vào `rtl/` (cấm, quy tắc 3).

## [2026-12-14] D73 — `sysdbg_dtm`: giao diện quét di động, CDC hai pha tự viết, hành vi theo Debug Spec 6.1
- **Quyết định:** DTM không có TAP; nhận `ir_i[4:0]`, `capture_i`, `shift_i`, `update_i`, `tdi_i` ở miền `clk_tck_i`; đưa DMI sang `clk_i` bằng bắt tay toggle + 2 FF (yêu cầu, phản hồi, hủy/xác nhận hủy) với cổng DMI phẳng (addr `AbitsWidth` bit, data 32, op 2, valid/ready); `dmi_rst_no` là xung 1 chu kỳ xóa hàng đợi phản hồi của DM khi `dmihardreset`. Hành vi: IR 0x01 IDCODE, 0x10 DTMCS, 0x11 DMI, còn lại BYPASS; op 2 (lỗi) và 3 (bận) dính, xóa bằng `dmireset`; lệnh mới bị bỏ qua khi trạng thái dính khác 0; `nop` và op 3 không bao giờ gây bận; Capture-DR báo bận (dính) khi lệnh **đọc** còn bay, Update-DR báo bận khi còn giao dịch đang bay; lỗi đầu tiên được giữ. IDCODE mặc định `0x15D17DB3` (version 1, part `0x5D17`, ManufId `0x6D9` tạm, chưa đăng ký JEDEC); `dtmcs.idle = 1`; `abits = 7`. Giả định: TCK chậm hơn `clk_i`, `rst_tck_ni` và `rst_ni` cùng đặt khi bật nguồn.
- **Lý do:** thay `dmi_jtag` + `dmi_cdc` (D53) mà không cần thêm file `common_cells` (cdc_*, sync) và `tech_cells_generic`; DTM tự đủ để kiểm bằng Icarus + Verilator và mutation (≥ 12 mutant); cổng phẳng tách DTM khỏi kiểu `dm::dmi_req_t` của vendor.
- **Đã loại:** dùng `dmi_cdc` upstream (kéo thêm ~6 file common_cells và tech_cells_generic, kiểm chứng DTM phụ thuộc vendor, Icarus không biên dịch); bắt Capture-DR báo bận cho cả lệnh ghi (lệch hành vi upstream, khó cho OpenOCD); coi `nop` khi bận là lỗi (trái Debug Spec 6.1.5: "nop should never result in a busy").

## [2026-12-14] D74 — Manifest `sysdbg` chỉ gồm `sysdbg_dtm`; mã vendor, top `sysdbg` và file chỉ-FPGA nằm ngoài manifest tới khi `util/` hỗ trợ
- **Quyết định:** `hw/ip/sysdbg/sysdbg.yml` có top `sysdbg_dtm`, một file RTL. Top `sysdbg.sv`, các file vendor và `fpga/*.sv` không đưa vào manifest vì: (a) `ip_schema.json` bắt `rtl` khớp `^rtl/[A-Za-z0-9_/]+\.(sv|svh|v)$` (không trỏ được ra `hw/vendor/`) và không có phân loại file chỉ-FPGA; (b) `util/flow/lint.py` chạy Icarus elaborate và Verible lint/format trên mọi file của manifest, trong khi mã vendor không qua Icarus và không theo style lowRISC; (c) `util/flow/simflow.py mutate` bỏ qua thư mục tên `vendor`. Kiểm chứng DM/SBA và đường vjtag chạy bằng `hw/ip/sysdbg/dv/run_dm_adhoc.py` (Verilator + cocotb), danh sách file ở `dv/dm_adhoc.f`, `dv/vjtag_adhoc.f` (tạm thời, ghép sau `sysdbg.f`). Đề xuất sửa `util/` ghi ở SPEC mục TBD-001/TBD-002.
- **Lý do:** brief cấm sửa `util/**`; thà báo rõ giới hạn còn hơn giấu mã vendor sau symlink hoặc nới lỏng lint.
- **Đã loại:** symlink `rtl/<dir> -> hw/vendor/riscv_dbg` (không thử: theo đọc mã `lint.py`, Verible format/lint và Icarus elaborate sẽ chặn); sửa `util/**` ngay (ngoài phạm vi agent); bỏ DM khỏi kiểm chứng (mất bằng chứng tích hợp).

## [2026-12-14] D75 — `sysdbg_vjtag_altera` và mô hình `sld_virtual_jtag` mô phỏng
- **Quyết định:** bộ bọc `fpga/sysdbg_vjtag_altera.sv` ánh xạ `tck`, `ir_in`, `tdi`, `virtual_state_cdr/sdr/udr` sang giao diện quét của `sysdbg_dtm`; `ir_out` nối 0; có bộ đồng bộ nhả reset 2 FF vào miền tck (`rst_tck_no`) vì primitive không có TRST. Mô hình mô phỏng `fpga/sld_virtual_jtag_sim.sv` đặt tên module `sld_virtual_jtag`, cùng cổng và tham số với `quartus/libraries/megafunctions/sld_virtual_jtag.v` (viết lại, không chép mã Altera), tín hiệu do cocotb đặt qua biến `sim_*`; không đưa vào Quartus. `ir_in` của primitive reset về 0 (BYPASS trong DTM): debugger luôn phải ghi IR trước khi quét DR.
- **Lý do:** kiểm được đường FPGA mà không cần Quartus; cổng wrapper kiểm bằng `iverilog` với `sld_virtual_jtag.v` thật của Quartus 24.1 (chỉ thiếu `sld_jtag_endpoint_adapter` nội bộ, không có lỗi cổng).
- **Đã loại:** bộ bọc có `ir_out` trả trạng thái (OpenOCD qua virtual JTAG chưa kiểm, chưa cần); đặt mô hình trong `rtl/` (sẽ lọt vào danh sách tổng hợp).

## [2026-12-14] D76 — Top `sysdbg`: cổng, tham số và nối `dm_top`
- **Quyết định:** cổng `clk_i`, `rst_por_ni` (reset nguồn cho DM và DTM, KHÔNG phải reset hệ thống), `rst_tck_ni`, giao diện quét, `debug_req_o`, `ndmreset_o`, `ndmreset_ack_i` (nối xung từ SYSCTRL khi ghép SoC), `dmactive_o`, cổng slave `slv_{req,we,addr,be,wdata}_i`, `slv_{gnt,rvalid,rdata}_o` (`gnt = 1`, `rvalid` trễ 1 chu kỳ như `dm_obi_top`), cổng SBA `sba_{req,we,addr,be,wdata}_o`, `sba_{gnt,rvalid,rdata,err}_i`; tham số `DmBaseAddr = 0x1A11_0000`. `NrHarts = 1`, `hartinfo` = {nscratch 2, dataaccess 1, datasize `DataCount`, dataaddr `DataAddr`}, `testmode_i`, `unavailable_i`, `next_dm_addr_i`, `master_r_other_err_i` nối 0.
- **Lý do:** khớp spec SoC mục 8.2 và tham số mặc định của Ibex (`DmHaltAddr = base + 0x800`, `DmExceptionAddr = base + 0x808`); `ndmreset_ack_i` cần để cờ `havereset` hoạt động (Debug Spec 3.12.2); cổng slave có `gnt/rvalid` để nối adapter AXI↔mem sau này.
- **Đã loại:** nối `ndmreset_ack_i = ndmreset_o` như `dm_obi_top` (đặt `havereset` ngay khi bắt đầu reset thay vì khi xong); dùng `dm_obi_top` làm top (tên cổng OBI không khớp quy ước `slv_*`/`sba_*` của đồ án).

## [2026-12-14] D78 — Mục tiêu trước mắt: SoC chạy trên board DE2-115; hai mạng bus AXI và APB; SYSDBG giữ và thử trên FPGA
- **Quyết định (người dùng):**
  1. UART tự thiết kế (giữ D49). Đã gộp cả 5 IP vào `main`: GPIO, TIMER, SYSCTRL, UART (đầy đủ), SYSDBG (bản draft, đã nêu giới hạn ở SPEC).
  2. **Mục tiêu trước mắt: tổng hợp Quartus và nạp board chạy được** (SoC tối thiểu: Ibex + ROM + SRAM + UART + các ngoại vi đã có + cluster). Cổng kiểm tra Yosys "sẵn sàng cho ASIC" (đề xuất trong D59) và mọi việc PD hoãn sau lần chạy board đầu tiên (D44 giữ nguyên).
  3. **Hai mạng bus giữa các IP:** AXI4 crossbar cho master/slave tốc độ cao (Ibex lệnh và dữ liệu, DMA, SBA; ROM, SRAM, SDRAM, thanh ghi DMA/MAC, vùng debug) và mạng APB cho ngoại vi sau cầu AXI→APB (bộ giải mã APB theo spec §4.1). Hệ quả (tôi hiểu theo cách này, sửa nếu sai): cổng lệnh của Ibex đi vào crossbar như master M0 (spec §3.1), vùng debug `0x1A11_0000` là một slave AXI, nên Ibex lấy được lệnh tại `DmHaltAddr` khi vào debug mode. Điều này thay mục "cổng lệnh nối thẳng ROM/SRAM" của D28; nếu cần nhanh hơn thì thêm đường tắt tới ROM/SRAM sau khi có số đo.
  4. **SYSDBG giữ trong phạm vi (D47) và thử trên FPGA:** DE2-115 có JTAG (USB-Blaster trên board, chuỗi JTAG nối FPGA, manual v2.3 mục 4), nên debug qua `sld_virtual_jtag` + USB-Blaster là đường chính. Lần chạy board đầu dùng UART và công cụ debug phần cứng của Quartus (SignalTap, In-System Memory Content Editor); SYSDBG tích hợp vào SoC sau khi lần chạy đầu ổn, rồi mới làm các bước B–E (hạ tầng vendor, adapter TAP thật, bench end-to-end, thử OpenOCD).
  5. Viết hai spec: SoC (chuyển `soc_spec.md` sang khung BLK_TEMPLATE + PDF) và boot spec (mới).
- **Đã loại:** làm Yosys gate và PD sớm; coi SYSDBG là bắt buộc cho lần chạy board đầu.

## [2026-12-14] D79 — ASIC giữ SYSDBG: 5 chân JTAG vào chip để đọc/ghi bus và debug CPU (sửa D47, D53 phần "ASIC bỏ khối này")
- **Quyết định (người dùng):** cấu hình ASIC có khối SYSDBG; đầu vào là 5 chân JTAG (`TCK`, `TMS`, `TDI`, `TDO`, `TRSTn`), dùng để đọc/ghi và debug. Trên ASIC dùng TAP thật của upstream (`dmi_jtag_tap`), cùng DTM, Debug Module (SBA đọc/ghi bus, debug ROM và `debug_req` cho CPU) như FPGA. Chỉ lớp TAP khác: FPGA dùng `sld_virtual_jtag` (USB-Blaster) hoặc chân header GPIO. Vùng debug `0x1A11_0000` và master SBA M3 có ở cả hai cấu hình.
- **Lý do:** trên ASIC không có Quartus, SignalTap hay Memory Editor (là công cụ chỉ chạy trên FPGA); SYSDBG là đường truy cập duy nhất từ chân JTAG vào bên trong chip để bring-up silicon. Hợp D59 (một SoC cho hai đích).
- **Hệ quả:** adapter TAP thật (bước C của kế hoạch SYSDBG) và bench OpenOCD `remote_bitbang` là bắt buộc, không còn tùy chọn; `top_asic` thêm 5 chân JTAG; diện tích debug ROM/RAM và DM tính vào ngân sách ASIC.
- **Đã loại:** ASIC không có debug qua JTAG (chỉ UART): chip treo thì không có đường quan sát.

## [2026-12-14] D80 — Debug thay bằng cầu JTAG → AXI master (không dùng Debug Module/gdb); sửa D47, D53, D54, D79 phần DM
- **Quyết định (người dùng):** thay SYSDBG đầy đủ (DTM + Debug Module RISC-V + gdb) bằng **cầu JTAG → AXI master**: 5 chân JTAG (`TCK`, `TMS`, `TDI`, `TDO`, `TRSTn`) vào chip, qua TAP và thanh ghi quét, rồi một master AXI đọc/ghi một word lên bus. Dùng để đọc/ghi bus, nạp chương trình và quan sát khi bring-up. **Không** có dừng/bước CPU, breakpoint hay gdb. Có ở cả FPGA và ASIC (D59).
- **Lý do:** mục tiêu thực tế là "đọc/ghi và debug" qua JTAG; nhỏ hơn và đơn giản hơn; tránh phụ thuộc Debug Module vendor (chỉ biên dịch bằng Verilator, hạ tầng `util/` chưa hỗ trợ) và OpenOCD/gdb.
- **Hướng thiết kế đề xuất (chi tiết còn mở, chốt ở plan mode):**
  - Tái dùng `sysdbg_dtm` đã gộp (giao diện quét, CDC, DMI; 23/23 mutant) làm lớp truyền, thêm khối `dmi → AXI` nhỏ (FSM: thanh ghi địa chỉ, dữ liệu, lệnh đọc/ghi, trạng thái, lỗi AXI), và đặt master đó là M3 trên crossbar.
  - Lớp TAP: FPGA dùng `sysdbg_vjtag_altera` (`sld_virtual_jtag`, USB-Blaster, DE2-115 có JTAG); ASIC dùng TAP thật cho 5 chân (adapter nối `dmi_jtag_tap` của upstream hoặc tự viết) — bắt buộc cho ASIC.
  - Nạp chương trình qua JTAG: SYSCTRL thêm bit giữ CPU ở reset; ghi chương trình vào SRAM qua cầu rồi thả reset.
  - Phía PC: công cụ Python (qua OpenOCD `remote_bitbang`/`ftdi` hoặc driver trực tiếp); không cần gdb.
  - Vùng debug ROM `0x1A11_0000`, `debug_req`, `DbgTriggerEn` và Debug Module vendor không dùng trong cấu hình mặc định; mã đã vendor (`hw/vendor/riscv_dbg`) và bench DM giữ trong repo làm tùy chọn, chưa xóa.
- **Đã loại:** giữ Debug Module + gdb (cần OpenOCD, Verilator-only, hạ tầng thiếu); bỏ debug qua JTAG (chip treo thì không quan sát được).
- **Hệ quả:** D78 mục "Ibex lấy lệnh ở vùng debug" không còn cần; hai mạng bus AXI và APB giữ nguyên.

## [2026-12-15] D81 — Spec SoC và boot theo khung BLK; ROM + ứng dụng nhúng tùy chọn; khung nạp UART header 24 byte + CRC32
- **Quyết định:**
  1. Spec cả dự án và spec khởi động dùng khung `BLK_TEMPLATE`, đặt ở `docs/spec/soc/SPEC.md` (`BLK-SOC-001`, chuyển từ `docs/spec/soc_spec.md`) và `docs/spec/boot/SPEC.md` (`BLK-BOOT-001`), có `SPEC.pdf` sinh bằng `build_pdf.sh`. Chúng là hợp đồng thiết kế (chưa có RTL SoC), mọi mục kết quả ghi "Chưa có".
  2. **ROM = bootloader + ứng dụng nhúng tùy chọn** (người dùng chọn): `SW[17]` chọn nạp UART hay chạy ứng dụng nhúng; không có ứng dụng hợp lệ thì vào bộ nạp; kích thước ROM là tham số.
  3. **Khung nạp UART riêng** (người dùng chọn): header **24 byte** (`magic`, `load_addr`, `entry`, `length`, `image_crc32`, `header_crc32`), khối có `seq`, `len`, CRC32, ACK/NAK từng khối, CRC32 toàn ảnh; CRC32 là CRC-32/ISO-HDLC (trùng `zlib.crc32`). Số 24 byte thay cho "16 byte" trong kế hoạch vì 5 trường 32 bit đã là 20 byte và header cần CRC riêng.
  4. **Bàn giao JTAG:** debugger giữ CPU ở reset, ghi ảnh vào SRAM qua cầu JTAG → AXI, ghi `SCRATCH1 = entry`, `SCRATCH0 = JTAG_HANDOFF`, thả CPU; bootloader kiểm `entry` rồi nhảy. `SCRATCH0` luôn bị xóa sau khi đọc. Yêu cầu mới cho SYSCTRL: thanh ghi giữ CPU ở reset và đầu ra `rst_cpu_no` (TBD-BOOT-001).
  5. Bản đồ địa chỉ và bảng ngắt vẫn viết tay trong spec SoC cho tới khi có `top_*.yml` (ngoại lệ tạm của CLAUDE.md quy tắc 2, TBD-SOC-002).
- **Lý do:** quy tắc 5 CLAUDE.md (mọi spec có md + pdf theo template; `make docs` chỉ nhận file tên `SPEC.md`); chốt kiến trúc khởi động trước khi ghép SoC; tách rõ phần nào thuộc SoC, phần nào thuộc boot.
- **Đã loại:** ROM chỉ bootloader; XMODEM-CRC (không có CRC toàn ảnh, vẫn cần header riêng); giữ `soc_spec.md` ngoài khung template.
- **Việc sửa kèm theo:** bỏ chi tiết SHA và bảng thanh ghi cluster khỏi spec SoC (đã có ở SPEC IP); sửa viện dẫn AXI sang Issue H.c (D31) và mô tả khóa HMAC theo D46 (đã bỏ chữ "hoãn lệnh key").

## [2026-12-15] D82 — Sơ đồ sinh từ mã: YAML → ELK → .svg/.drawio/.png, có ràng buộc tự động; quy tắc 13
- **Quyết định (người dùng chọn hướng):** mỗi sơ đồ có nguồn `<tên>.dgm.yml`; `util/diagram/dgm.py` đo chữ bằng Pillow với font Noto Sans/DejaVu Sans Mono, bố trí và định tuyến trực giao bằng **ELK (`elkjs` 0.12.2 qua Node 22, ghim trong `tools/versions.yml` và `util/diagram/node/package-lock.json`)**, kiểm ràng buộc độc lập với ELK (mã `DGM-*`), rồi sinh `.svg` (bộ vẽ riêng, tất định), `.drawio` (mxfile) và `.png` (`rsvg-convert`). Vi phạm thì thử lại tối đa 4 lần với khoảng cách lớn dần, vẫn lỗi thì không ghi file. `make diagrams`, `make check` (khớp nguồn, lỗi ràng buộc, `{width=NN%}` trong SPEC), `make mutate-diagram`.
- **Ràng buộc chính:** cỡ chữ hiệu dụng ≥ 7,5 pt khi thu về bề rộng chữ của trang (164 mm dọc, 251 mm ngang); chữ không tràn khung; mũi tên trực giao, đầu mũi tên ở đích và hướng vào cạnh của cổng đích; không xuyên nút; không chồng nhau và cách nhau ≥ 8 pt; không bậc thang < 10 pt; cổng cách nhau ≥ 16 pt; nhãn không đè; bảng màu cố định có tương phản ≥ 4,5. Chi tiết: `docs/templates/diagram/STYLE.md`.
- **Quy tắc 13 (CLAUDE.md):** mọi sơ đồ phải sinh từ nguồn bằng công cụ này, cấm vẽ tay; ngoại lệ có ghi nguồn cho hình upstream, WaveDrom, ảnh chụp; biểu đồ số liệu dùng chung bảng màu và font.
- **Lý do (người dùng):** hình đẹp, nhất quán, không tràn chữ, mũi tên không đè nhau; hình vẽ tay bằng tọa độ cứng (9 SVG cũ) dễ lỗi và khó sửa.
- **Đã loại:** graphviz `dot` (định tuyến trực giao, cổng và nhóm lồng nhau yếu); tự viết bộ định tuyến (tốn công, dễ lỗi); `.drawio` làm nguồn chân lý (không tự bố trí được, không bảo đảm đẹp, phải viết lại bộ vẽ draw.io để xuất).
- **Giới hạn:** chưa kiểm hiển thị `.drawio` bằng chính draw.io (không có trên máy dựng); đo chữ dùng bố cục BASIC của Pillow (sai khác < 1,5% so với raqm, đã nằm trong hệ số an toàn 3%); Node và elkjs là phụ thuộc mới (`bash util/diagram/setup.sh`).

## [2026-12-15] D83 — Tên mạng bus: `axi_interconnect` và `apb_interconnect`
- **Quyết định (người dùng):** hai mạng bus của SoC (D78) gọi thống nhất là `axi_interconnect` (AXI4) và `apb_interconnect` (APB). Lớp ghép dùng Emacs AUTO nên theo D56 mang hậu tố `_wrapper`: `axi_interconnect_wrapper` (bọc `axi_xbar` của `pulp-platform/axi`) và `apb_interconnect_wrapper` (cầu AXI→APB, bộ giải mã địa chỉ). Thay các tên `axi_xbar_wrapper` và `apb_subsystem_wrapper` cũ. Quy tắc ghi ở `docs/guidelines/naming_and_coding.md` v1.2, mục 1.
- **Lý do:** `interconnect` là thuật ngữ AMBA cho cả hai mạng; phía APB chỉ có một master nên gọi `xbar` không chính xác.
- **Đã loại:** `soc_axi_xbar_wrapper` / `soc_apb_xbar_wrapper` (đề xuất đầu: tiền tố `soc_` và `xbar`); `bus_fabric_*`.
- **Hệ quả:** `apb_interconnect_wrapper` chỉ gồm cầu và bộ giải mã. Spec SoC v0.7 vẫn mô tả khối này có cả ngoại vi APB và gom ngắt: cần tách khi viết RTL (ngoại vi và gom ngắt đặt ở `top_*`), ghi ở kế hoạch ghép SoC. Nhãn "AXI4 crossbar" trong sơ đồ `soc_arch` là chữ mô tả, giữ nguyên.

## [2026-12-15] D84 — Ibex: vendor + cầu OBI→AXI tự viết, bọc `ibex_wrapper` bằng AUTOINST
- **Quyết định (người dùng):** CPU là Ibex vendor (cấu hình `small`, D26). Cầu OBI→AXI (cổng lệnh và cổng dữ liệu) tự viết theo D57; `ibex_wrapper` bọc cả CPU lẫn hai cầu, viết bằng Emacs AUTO (D56).
- **Lý do:** Ibex nói OBI, crossbar nói AXI, cần logic cầu nên theo D57 phần cầu tự viết, phần CPU vendor nguyên vẹn.
- **Đã loại:** tự viết CPU; bọc Ibex không có cầu (không nối được AXI).

## [2026-12-15] D85 — Crossbar AXI tự viết (thay phần crossbar của D19)
- **Quyết định (người dùng):** `axi_interconnect_wrapper` bọc crossbar AXI4 **tự viết**, không vendor `pulp-platform/axi`. D19 vẫn đúng cho SDRAM controller tự viết; phần "crossbar dùng pulp-platform/axi" bị thay. Phạm vi crossbar (số master/slave, burst, ID, outstanding) chốt ở plan mode.
- **Lý do:** người dùng chọn tự viết (đồ án có đóng góp riêng, không phụ thuộc mã ngoài). Hệ quả cần chấp nhận: tốn công DV và formal cho giao thức AXI (REQ-BUS, SBY), mutation test riêng.
- **Đã loại:** vendor `pulp-platform/axi` (D19 cũ). Mọi chỗ spec ghi "vendor axi" (DEP-001, mục 11, §REF) phải sửa.

## [2026-12-15] D86 — Bỏ PLIC và CLINT; dùng TIMER và khối gom ngắt `intmap`
- **Quyết định (người dùng):** không vendor và không viết PLIC/CLINT. Ngắt thời gian của Ibex lấy từ TIMER (`irq_timer_i`); gom ngắt tối giản giao cho **một IP mới `intmap`** (nguồn ngắt mức → thanh ghi pending/enable → `irq_fast_i` của Ibex; có thể cấp `irq_external_i`). `intmap` là IP đầy đủ bộ file (quy tắc 3 CLAUDE.md), thanh ghi qua reggen.
- **Lý do:** một CPU, ít nguồn ngắt (≤ 15 fast IRQ của Ibex), PLIC/CLINT tốn LE và công. Tách `intmap` khỏi `apb_interconnect_wrapper` hợp D83.
- **Đã loại:** vendor/tự viết PLIC + CLINT; gom ngắt nằm trong `apb_interconnect_wrapper` hoặc `top_*`.
- **Hệ quả cho spec SoC:** sửa FEAT-008, REQ-IRQ-001, mục 8.1, mục 11 (bảng offset CLINT/PLIC), DEP-002, TEST-SOC-003, sơ đồ `soc_irq`, `soc_arch`. Cần kiểm TIMER hiện có đủ `mtime`/so sánh cho `irq_timer_i` hay phải thêm.

## [2026-12-15] D87 — SYSCTRL thêm thanh ghi giữ CPU ở reset và đầu ra `rst_cpu_no`
- **Quyết định (người dùng):** thêm thanh ghi giữ CPU ở reset và cổng `rst_cpu_no` cho SYSCTRL (đóng TBD-BOOT-001). Việc cầu JTAG có phát yêu cầu reset hay không (TBD-SOC-010) chốt ở plan mode.
- **Lý do:** đường nạp qua JTAG (D80, D81) cần giữ CPU ở reset trong lúc ghi SRAM.

## [2026-12-15] D88 — Cầu JTAG → AXI có một bit yêu cầu reset nối tới SYSCTRL
- **Quyết định (người dùng):** thanh ghi lệnh của cầu JTAG → AXI có **một bit yêu cầu reset hệ thống**, nối tới SYSCTRL (cùng đường với bit `dm`/`ndmreset` đã có). Bit này là xung hoặc mức giữ do chi tiết cầu quyết (chốt khi thiết kế cầu); đóng TBD-SOC-010. Reset TAP (`TRSTn`, 5 × `TMS = 1`) vẫn chỉ reset TAP, không reset SoC.
- **Lý do:** trên ASIC không có SignalTap; khi bus treo thì ghi thanh ghi SYSCTRL qua cầu không còn tác dụng, nên cần đường reset độc lập với bus.
- **Đã loại:** cầu không có bit reset (chỉ dựa vào ghi SYSCTRL qua bus).

## [2026-12-15] D89 — Làm DMA trước lần chạy board đầu (đổi thứ tự D44 và D37); chưa tối ưu cluster
- **Quyết định (người dùng):** viết DMA trước khi ghép SoC chạy board, để có đường B (SDRAM/SRAM → `MEM2STREAM` → cluster) và đo thông lượng cluster trên board. Chưa tối ưu cluster (D45 giữ nguyên: chờ tổng LE của SoC).
- **Lý do:** đường vào cluster cho lần chạy đầu không dừng ở CPU ghi từng word (đường C).
- **Đã loại:** chỉ đường C cho lần chạy đầu (đề xuất ban đầu); adapter AXI→AXIS riêng.
- **Hệ quả:** thứ tự IP mới: `intmap` → crossbar tự viết (D85) → DMA → ghép SoC → lần chạy board đầu; SDRAM controller, MAC+UDP, VGA/SD sau. Phạm vi DMA (kênh, scatter-gather, `MEM2STREAM` trước, `STREAM2MEM`/`MEM2MEM` sau) chốt ở plan mode, ghi vào spec SoC mục 10.6 như hợp đồng, SPEC IP DMA viết riêng. Nguồn dữ liệu của DMA ở lần chạy đầu là SRAM trên chip (chưa có SDRAM).

## [2026-12-15] D90 — INTMAP vào `irq_fast_i`; crossbar tự viết cấu hình hóa hoàn toàn (bật/tắt từng tính năng)
- **Quyết định (người dùng):** (1) `intmap` nối vào `irq_fast_i[14:0]` của Ibex (không qua `irq_external_i`, nối 0). (2) Crossbar AXI tự viết (D85) **không chốt cứng phạm vi**: số master, số slave, hỗ trợ burst, độ rộng ID, số giao dịch outstanding đều là **tham số elaborate**; mỗi trường hợp chỉ cần bật hoặc tắt bằng tham số, mã nguồn hỗ trợ tất cả. Cấu hình FPGA và ASIC (D59) chỉ khác giá trị tham số.
- **Lý do:** một mã dùng cho mọi cấu hình, không phải sửa RTL khi đổi số master/slave hay bỏ burst để tiết kiệm LE.
- **Hệ quả:** DV phải chạy theo nhiều tổ hợp tham số (như cluster: n1/n2/n4/n2s) và `REQ-CFG-001` phải kiểm từ chối tổ hợp sai lúc elaborate; mutation cho từng nhánh tham số; formal SBY cho giao thức ở cấu hình nhỏ nhất và đầy đủ. Mặc định SoC theo spec: 4 master, 6 slave, ID 4 bit, burst INCR bật.
- **Đã loại:** chốt cứng 4 master × 6 slave, không burst.

## [2026-12-15] D91 — `irq_timer_i` lấy từ TIMER ở chế độ ghép 64 bit (TIMER0 + TIMER1); vendor là dự phòng
- **Quyết định (người dùng cho hai hướng, chọn mặc định là ghép):** thêm vào TIMER một **chế độ 64 bit** ghép hai bộ đếm 32 bit hiện có (`TIMER0` = nửa thấp, `TIMER1` = nửa cao; `COUNT` và `CMP` mỗi cái ghép từ đúng **hai** thanh ghi 32 bit, không thêm thanh ghi nào khác ngoài bit chọn chế độ). Ở chế độ 64 bit, `irq_timer_o` = (`COUNT64` ≥ `CMP64`), nối `irq_timer_i` của Ibex; ở chế độ thường TIMER chạy như cũ. Phương án dự phòng nếu cơ chế ghép không đạt: kéo mã nguồn mở phù hợp về (theo D57) và ghi quyết định mới.
- **Lý do:** thỏa yêu cầu `mtime`/`mtimecmp` 64 bit mà không thêm IP và không tốn 64 KB cửa sổ như CLINT; logic thêm nhỏ nên tự viết theo D57.
- **Hệ quả:** sửa IP TIMER (regs yml, RTL, SPEC lên phiên bản mới, chạy lại `full` và mutation theo quy tắc 6); firmware đặt chế độ 64 bit trước khi bật ngắt; TBD-SOC-016 đóng ở mức kiến trúc, chi tiết thanh ghi chốt ở plan mode TIMER.
- **Đã loại:** CLINT vendor ngay từ đầu (D86); thêm thanh ghi 64 bit riêng ngoài hai thanh ghi 32 bit.

## [2026-12-15] D92 — Bit reset của cầu JTAG → AXI là xung tự xóa (chi tiết D88)
- **Quyết định (người dùng):** debugger ghi 1 vào bit yêu cầu reset trong thanh ghi lệnh của khối `dmi → AXI` → khối phát **xung 1 chu kỳ `clk_sys`** tới `ndmreset_i` của SYSCTRL, bit tự về 0. Thanh ghi DMI của khối nằm ở `clk_sys` (CDC đã làm trong `sysdbg_dtm`) nên thỏa ASM-003 của SYSCTRL. Thanh ghi DMI và cờ lỗi chạy trên `rst_por`; FSM phía AXI bị `rst_sys_no` xóa (giao dịch đang treo bị bỏ, đặt cờ "bị reset hủy").
- **Lý do:** SYSCTRL lấy mẫu mức, 1 chu kỳ là đủ; giữ CPU lâu đã có `rst_cpu_no` (D87) sống qua reset hệ thống; xung không thể làm SoC kẹt trong reset khi debugger mất kết nối.
- **Đã loại:** mức giữ tới khi debugger ghi 0.

## [2026-12-15] D93 — Crossbar `axi_xbar`: round-robin, một slave mỗi hướng cho mỗi master
- **Quyết định (người dùng chọn round-robin; quy tắc thứ tự đề xuất trong plan mode và được duyệt):**
  - Mỗi slave một bộ round-robin cho AW và một cho AR (`prim_arb_rr`). W theo thứ tự AW: FIFO chỉ số master ở mỗi slave, FIFO chỉ số slave ở mỗi master.
  - R, B về master theo bit ID cao (ID phía slave = `IdWidth + $clog2(NumMasters)`); mỗi master một round-robin giữa các slave; R khóa tới `rlast` (không xen burst).
  - **Thứ tự:** mỗi master tại một thời điểm chỉ có outstanding tới **một slave cho mỗi hướng** (đọc, ghi); đổi slave thì chờ outstanding về 0. Đúng AXI cho mọi ID, đơn giản hơn bảng theo ID.
  - `BurstEn = 0` mà `len > 0` → slave lỗi nội bộ nhận hết W, trả `SLVERR`; địa chỉ trống → `DECERR`.
  - Không diễn giải `AxBURST/AxCACHE/AxPROT` (chuyển tiếp); không exclusive (`AxLOCK` bỏ qua).
  - IP lõi tên `axi_xbar` (`hw/ip/axi_xbar/`); `axi_interconnect_wrapper` (D83) gọi nó ở mức top.
- **Đã loại:** ưu tiên cố định (đói master); tham số chọn kiểu phân xử (thêm trục tổ hợp); bảng thứ tự theo từng ID (phức tạp, Ibex/DMA chỉ dùng một ID).

## [2026-12-15] D94 — DMA tối giản cho lần chạy board đầu (thu hẹp D89)
- **Quyết định (người dùng):** một kênh, chỉ `MEM2STREAM`, không scatter-gather, không descriptor. Thanh ghi: `SRC_ADDR` (căn 4 byte), `LEN` (byte), `TUSER_LO/HI` (53 bit), `CTRL.START` (W1S), `STATUS` (`BUSY`, `DONE`, `ERR`), `BYTES_DONE`, `INTR_STATE/ENABLE` (D55). Burst INCR tối đa `DmaMaxBurst` beat (1…16), không vượt biên 4 KB, một burst outstanding. **Đảo byte mỗi word** (bộ nhớ little-endian, cluster nhận byte đầu ở `tdata[31:24]`); `tkeep` dồn trái ở beat cuối; `tlast` ở cuối `LEN`. `RRESP` lỗi → vẫn đẩy đủ beat để giữ khung message, đặt `ERR`.
- **Lý do:** đủ cho đường B và đo thông lượng cluster trên board; nhỏ nhất để không kéo dài đường găng.
- **Đã loại:** SG + `MEM2MEM` ngay; cả ba kiểu chuyển. SG, `MEM2MEM`, `STREAM2MEM`, nhiều kênh để sau (TBD-SOC-018).

## [2026-12-15] D95 — Thanh ghi DMA ở slave AXI S4 (`0x5001_0000`), bên trong dùng reggen qua cầu AXI→APB
- **Quyết định (người dùng giữ S4 phía AXI; cách hiện thực đề xuất trong plan mode):** cổng S4 → `axi_apb_bridge` (cùng khối dùng cho `apb_interconnect_wrapper`) → `dma_reg_top` APB sinh từ `data/dma_regs.yml`.
- **Lý do:** giữ bản đồ địa chỉ của spec; vẫn một nguồn thanh ghi (quy tắc 2), đóng TBD-SOC-006 phần DMA.
- **Đã loại:** khối thanh ghi AXI-Lite viết tay (ngoài reggen); chuyển DMA sang APB.

## [2026-12-15] D96 — BFM AXI cho DV: `cocotbext-axi` 0.1.28
- **Quyết định:** dùng `cocotbext-axi` 0.1.28 (Alex Forencich, MIT; `AxiMaster`, `AxiRam`, `AxiStreamSink`) làm mô hình bus độc lập cho DV crossbar và DMA; ghim trong `tools/versions.yml`. Nếu không chạy được với cocotb 2.1 thì tự viết `hw/dv/common/axi_bfm.py` và ghi quyết định thay thế.
- **Lý do:** mô hình viết độc lập với RTL tự viết nên không chia chung hiểu lầm giao thức; đã được dùng rộng rãi.
- **Đã loại:** tự viết BFM ngay từ đầu.

## [2026-12-15] D97 — Làm FPGA trước; project ASIC tạo sau, các việc ASIC tạm loại khỏi phạm vi
- **Quyết định (người dùng):** tập trung đưa SoC chạy trên DE2-115; project ASIC (SKY130, `top_asic`, `chip_sky130`, OpenLane2) tạo sau. Mọi việc chỉ phục vụ ASIC (cấu hình CFG-ASIC, TAP JTAG thật 5 chân, khóa JTAG, khởi động SPI/ROM 2 KB, `spi_host`, macro SRAM OpenRAM/DFFRAM, cổng Yosys ASIC, OpenLane2, scan/DFT, power intent, SDC ASIC, config DV `asic` của crossbar, TEST-SOC-009) được ghi lại ở `notes/asic_deferred.md` và đánh dấu "hoãn (D97)" trong spec, không xóa.
- **Giữ lại vì rẻ:** quy tắc RTL ASIC-friendly (REQ-CFG-002), module bao `prim_*` cho bộ nhớ, tham số hóa IP, `SYSCTRL.TARGET`.
- **Lý do:** giảm khối lượng trước lần chạy board đầu; D59 (một lõi cho hai đích) vẫn là hướng dài hạn nên không bỏ những thứ rẻ giúp tránh làm lại.
- **Đã loại:** tiếp tục làm song song FPGA và ASIC; xóa hẳn các mục ASIC khỏi spec.
- **Hệ quả:** D44 giữ nguyên thứ tự (FPGA → PD); D79 phần ASIC và REQ-SEC-001 hoãn; plan `axi_xbar` bỏ config `asic`.

## [2026-12-15] D98 — `axi_xbar` cài đặt: các điều chỉnh so với kế hoạch D93 (phiên 07)
- **Quyết định (cài đặt, theo ủy quyền của người dùng):**
  - **Không có bộ phân xử R/B** ở phía master: vì D93 cho mỗi master chỉ outstanding tới một slave mỗi hướng, B/R về master chỉ đến từ slave hiện tại. `prim_arb_rr` chỉ dùng cho AW/AR ở mux từng slave; khóa `lock_i` của nó không dùng trong xbar.
  - Kênh W ở demux đi theo slave hiện tại, chỉ được gửi sau khi AW đã nhận (không cần FIFO chỉ số slave). FIFO chỉ số master ở mux là FIFO thanh ghi tự viết (`axi_xbar_idxq`, độ trễ 0 cycle) thay cho `prim_fifo_sync` (độ trễ ghi→đọc 2 cycle, nhắm M9K).
  - Bỏ `axi_xbar_decode.sv` (giải mã nằm trong demux); `axi_xbar_pkg.sv` chỉ chứa hằng và bố cục bó tín hiệu. Bỏ QOS/REGION/USER. Slave lỗi đặt trong từng demux.
  - `SlaveBase`/`SlaveMask` là **vector phẳng** `[NumSlaves*32-1:0]` (Icarus không hỗ trợ tham số mảng packed); bản đồ mặc định: vùng i = `i << 24`, 16 MB.
  - Các `ready` phụ thuộc payload (decode địa chỉ ở demux, chỉ số master trong ID ở mux) được gate bằng `valid` tương ứng để X của payload chưa hợp lệ không lan ra `ready`.
- **Lý do:** đơn giản hơn mà vẫn đúng AXI cho mọi ID (nhờ quy tắc một slave mỗi hướng); bớt khối cần kiểm chứng; chạy được trên cả Icarus và Verilator.
- **Đã loại:** bộ phân xử R/B và bảng thứ tự theo ID (không cần); dùng `prim_fifo_sync` cho hàng đợi W (trễ 2 cycle, tốn khối nhớ cho FIFO vài phần tử).
- **Quy tắc DV rút ra:** wrapper/TB dùng phép lặp hoặc lát cắt theo tham số phải kẹp tham số trong dải hợp lệ; nếu không, config sai làm Icarus cấp bộ nhớ vô hạn hoặc segfault trước khi tới `$error` (nguyên nhân khả dĩ của vụ `ivl` dùng 14 GB RAM ngày 2026-12-15).

## [2026-12-15] D99 — Chi tiết cài đặt TIMER 64 bit, SYSCTRL `rst_cpu_no`, `intmap`, cầu OBI→AXI (phiên 07, theo ủy quyền)
- **TIMER 64 bit (D91):** bit `mode64` ở `TIMER0_CTRL` (bit 2, rw, reset 0), không thêm thanh ghi. Ở chế độ 64 bit hai kênh 32 bit bị vô hiệu (en = 0), `timer_count64` là bộ đếm **tự do** (như `mtime`; không có one-shot, chu kỳ hay `done`), `COUNT64` = {`TIMER1_COUNT`, `TIMER0_COUNT`} chỉ đọc, `CMP64` = {`TIMER1_CMP`, `TIMER0_CMP`}, `irq_timer_o` = `TIMER0_CTRL.en` và `COUNT64 >= CMP64` (mức, tổ hợp); `en = 0` xóa bộ đếm. Cổng mới `irq_timer_o`. Firmware ghi `CMP` hai nửa không nguyên tử: viết nửa cao = 0xFFFFFFFF trước (kiểu `mtimecmp` của RISC-V). Đã loại: giữ `periodic`/`done` ở chế độ 64 bit (không cần cho `mtime`).
- **SYSCTRL (D87, D92):** thanh ghi `CPU_CTRL` (offset 0x28, `hold` bit 0, reset 0) ở miền `rst_por_ni` (sống qua reset hệ thống); `rst_cpu_no = rst_sys_no & ~hold` (AND tổ hợp của hai tín hiệu đồng bộ clk, nên khi `rst_por_ni` thấp `rst_cpu_no` thấp bất đồng bộ). Reset = 0 (CPU chạy từ BootROM mặc định); đường nạp JTAG ghi `hold = 1` rồi ndmreset, nạp SRAM, ghi `hold = 0`. Đã loại: đăng ký lại `rst_cpu_no` (thêm một cycle, không cần cho FPGA); reset = 1 (CPU không bao giờ tự chạy).
- **`intmap` (D86, D90):** 15 nguồn ngắt mức, thanh ghi `RAW` (ro), `ENABLE` (rw 15 bit), `STATUS` (ro, = RAW & ENABLE), `SW_IRQ` (rw 1 bit); `irq_fast_o = RAW & ENABLE` tổ hợp, không chốt (IP nguồn giữ mức tới khi firmware xóa cờ ở đó); `irq_software_o = SW_IRQ.set`. Base dự kiến 0x4000_8000, cửa sổ 16 byte. `irq_external_i` của Ibex nối 0.
- **Cầu OBI→AXI (D84):** một giao dịch outstanding, `gnt` tổ hợp khi rảnh, phản hồi OBI tổ hợp ngay cycle R/B bắt tay; hai instance (lệnh `AxProt = 3'b100`, dữ liệu `3'b000`). Đã loại: nhiều outstanding (chưa cần; hiệu năng ghi ở TBD-001 của SPEC cầu).
- **Chưa làm trong phiên 07:** `ibex_wrapper` (cần danh sách file vendor Ibex do fusesoc sinh, hơn 100 file) và `top_fpga`.

## [2026-12-19] D100 — Đường tổng hợp Ibex vendor cho Quartus (đóng TBD-007); Ibex chưa đạt 50 MHz
- **Quyết định (theo ủy quyền của người dùng, phiên 08):** tổng hợp `ibex_wrapper` bằng sv2v 0.0.13 với `-DSYNTHESIS`, bỏ hai file không dùng ở cấu hình small (`prim_sync_reqack.sv` gây lỗi cú pháp `[->` trong macro ASSERT; `prim_cdc_rand_delay.sv`), và sửa bản đã chuyển (không sửa mã vendor) bằng `sed` để bỏ khởi tạo không hằng của `unused_scramble_inputs` (Quartus báo lỗi 10748). Cả ba bước nằm trong `fpga/de2-115/synth_ip/run.sh`.
- **Kết quả (Quartus 24.1, EP4CE115F29C7, ràng buộc 50 MHz, `results/syn_fpga/ip_summary.csv`):** 5354 LE, 2009 FF, 0 M9K, Fmax 45,2 MHz (Slow 1200mV 85C). **Chưa đạt 50 MHz của clk_sys (D27).**
- **Việc tiếp:** quyết định hạ clk_sys hay tối ưu đường găng của Ibex (xem khi ghép `top_fpga`, ngân sách LE/Fmax toàn SoC).
- **Đã loại:** sửa mã vendor; đọc SystemVerilog trực tiếp bằng Quartus (không dùng được package/macro của Ibex ổn định).

## [2026-12-19] D101 — Ghép SoC: `top_fpga` (lõi) + `chip_de2115` (board); loại `prim_fifo_sync` và `ibex_trvk` của vendor khỏi danh sách Ibex
- **Quyết định (theo ủy quyền, phiên 08):** (1) `hw/top/top_fpga/` chứa `axi_null_slave`, `apb_interconnect_wrapper` (cầu AXI→APB + giải mã 4 KB, D83) và `top_fpga` (Ibex, `axi_xbar` 4 master × 5 slave, ROM, SRAM, DMA, ngoại vi, cụm SHA-256, `intmap`). Bản đồ: S0 ROM 0x0, S1 SRAM 0x1000_0000, S2 SDRAM 0x8000_0000 (chỗ giữ `axi_null_slave`, trả SLVERR), S3 APB 0x4000_0000 (1 MB), S4 DMA 0x5001_0000; M3 (cầu JTAG) dự trữ nối 0. (2) `hw/top/chip_de2115/` chứa PLL (`altpll` khi `SYNTHESIS_QUARTUS`, mô hình hành vi khi mô phỏng), đồng bộ reset nguồn và ánh xạ chân (SW, KEY, LEDR, LEDG, UART). (3) `util/vendor/ibex_filelist.py` thêm `EXCLUDE = {prim_fifo_sync.sv, ibex_trvk.sv}` và `ibex_wrapper` phụ thuộc `prim_fifo_sync` của đồ án.
- **Lý do:** vendor `prim_fifo_sync` trùng tên module (khác cổng) với `hw/prim/prim_fifo_sync` (D39) mà cụm SHA-256 dùng; chỉ `ibex_trvk` (CHERIoT, nhánh generate tắt) dùng bản vendor, nên bỏ cả hai file thì Ibex small không đổi. `util/flow/lint.py` nay bỏ bước Icarus cho mọi IP có file dưới `hw/vendor/`.
- **Đã loại:** đổi tên `prim_fifo_sync` của đồ án (đụng cụm, SPEC, mutant); sửa mã vendor.

## [2026-12-19] D102 — Firmware khởi động: bố cục `fw/`, quy ước giao thức nạp UART khi cài đặt, kiểm trên máy chủ (theo ủy quyền của người dùng)
- **Quyết định:**
  1. **Bố cục `fw/`** theo BLK-BOOT-001: `fw/common` (`crt0.S`, `link_rom.ld`, `link_app_rom.ld`, `link_sram.ld`, `soc_map.h`, `boot_proto.yml`), `fw/lib` (`uart`, `crc32`, `timer`, `trap`, `mmio.h`), `fw/boot/bootloader.c`, `fw/apps/selftest`. Tham số cấu hình (`SYS_CLK_HZ`, `BAUD`, `ROM_BYTES`, `BOOT_MAX_BYTES`, `SRAM_BYTES`, `BOOTRAM_BYTES`) chỉ khai báo trong `fw/Makefile` và truyền bằng `-D` cho C, assembly và script liên kết (cpp tiền xử lý `*.ld`). Offset thanh ghi lấy từ `hw/ip/*/sw/*_regs.h`. `soc_map.h` (địa chỉ cơ sở) viết tay tạm thời theo BLK-SOC-001 (TBD-BOOT-011, cùng TBD-SOC-002).
  2. **Hằng số giao thức** sinh từ `fw/common/boot_proto.yml` bằng `util/bootprotogen.py` (đóng TBD-BOOT-005). **`BOOT_MAGIC` = word `0x54425653`**, trên dây là các byte `S` `V` `B` `T`: v0.1 của SPEC ghi `0x5356_4254` kèm "byte đầu S trên dây", hai điều đó mâu thuẫn với quy ước little-endian; chọn thứ tự byte trên dây vì đọc được khi soi UART.
  3. **Quy ước cài đặt giao thức** (ghi ở SPEC mục 9.3): `C` gửi ngay khi vào bộ nạp rồi mỗi 250 ms và văn bản của board không chứa byte `0x43`; thứ tự kiểm header magic, CRC, length (mã 4), cửa sổ (3), entry (5); header lỗi thì xả đầu vào 5 ms rồi báo CAN; lần lỗi khối thứ 8 liên tiếp thì gửi `CAN 8` thay NAK; khối trùng seq trước đó được ACK lại không ghi lại; `END` sớm là `CAN 4`; CRC toàn ảnh tính lại trên bộ nhớ.
  4. **Ứng dụng nhúng:** header 16 byte ở `AppOffset`, mã bắt đầu ở `AppOffset + 0x100` (`APP_CODE_GAP`), vì bảng vector căn 256 byte (`mtvec` của Ibex ghi được; crt0 đặt `mtvec` về bảng của mỗi ảnh). Ảnh SRAM: bảng vector ở `load_addr`, `entry = load_addr + 0x80`.
  5. **Trễ và đo thời gian bằng `mcycle`** của Ibex (crt0 xóa `mcountinhibit`); `fence.i` viết bằng mã máy `0x0000100f` vì `-march=rv32imc_zicsr` không có `zifencei`; CRC32 tính từng bit không bảng để vừa ROM.
  6. **Kiểm trên máy chủ khi chưa có SoC:** bootloader C thật chạy với mô hình thanh ghi mềm và thời gian ảo (`fw/boot/test/host_harness.c`, `sw/pc_app/host_board.py`), cùng bộ test với mô hình Python độc lập (`sw/pc_app/boot_model.py`); mutation bằng `util/fw_mutate.py` (đóng một phần TBD-BOOT-010). Không thêm tool mới (gcc máy chủ, pytest, pyyaml đã có; pyserial chỉ cần khi chạy với board thật, không dùng trong test).
- **Lý do:** giữ một nguồn cho hằng số và tham số; bắt lỗi logic giao thức trước khi có mô phỏng SoC; mô phỏng SoC sẽ dùng chính ảnh `make fw` tạo ra.
- **Đã loại:** hằng giao thức viết tay hai nơi; ghi `.data` ứng dụng nhúng ngay sau header 16 byte (làm lệch căn 256 byte của bảng vector); ghi thẳng khối vào đích trước khi kiểm CRC khối (mất ACK sẽ làm hỏng ảnh); ngắt bằng bộ đếm TIMER cho độ trễ của bootloader (bootloader không đụng TIMER ngoài việc pet watchdog đang bật).

## [2026-12-19] D103 — Mở rộng `selftest`: kiểm DMA, ngắt và GPIO bằng ứng dụng SRAM (theo yêu cầu của người dùng)
- **Quyết định:** `fw/apps/selftest` thêm (1) DMA MEM2STREAM → cluster với message trong vùng scratch SRAM, độ dài 3 ("abc"), 301 và 1001 byte (byte i = 7i+3 mod 256), so digest, `len`, `frame_id`, `stream_id`, `mode` với `hashlib`; thêm một lần chạy chờ bằng ngắt (intmap nguồn 6, `mie[22]`); (2) ngắt: `irq_software` qua `INTMAP.SW_IRQ`, `irq_timer` qua TIMER 64 bit (D91), nguồn intmap 2 qua TIMER0 one-shot; mỗi mục yêu cầu đúng một lần vào trình xử lý với đúng `mcause` và cờ nguồn xóa được, trình xử lý tắt `mie` nếu vào quá 4 lần (chống bão ngắt làm treo kiểm thử); (3) GPIO ghi và đọc lại `DATA_OUT_RB` (mặt nạ theo `CFG.num_out`), không kiểm `gpio_in`. Trình xử lý là hàm C `__attribute__((interrupt))` đè lên mục vector yếu của crt0 (`isr_msoft`, `isr_mtimer`, `isr_fast2`, `isr_fast6`).
- **Lý do:** các đường phần cứng này chưa có test mức SoC; ảnh vẫn nhỏ (4796 byte, vừa cửa sổ nạp).
- **Đã loại:** sửa RTL khi gặp sai lệch (chỉ ghi lại hiện tượng); kiểm `gpio_in` (không có đường vòng).

## [2026-12-19] D104 — IP `axi_mem` (BootROM/SRAM): hành vi AXI và kiểu viết mảng nhớ cho Quartus
- **Quyết định (agent cài đặt, người dùng ủy quyền):** slave AXI4 chỉ hỗ trợ INCR, size 4 byte, len 0..255; FIXED/WRAP/size khác trả SLVERR; địa chỉ ngoài vùng trả DECERR; ROM (`ReadOnly=1`) ghi trả SLVERR sau khi nhận đủ AW/W; một giao dịch mỗi hướng, đọc và ghi song song, trễ AR→R đầu 2 cycle rồi 1 beat/cycle. Mảng nhớ viết thành **bốn mảng 8 bit** (một mảng mỗi byte): dạng một mảng 32 bit với ghi lát cắt byte làm `quartus_map` chạy quá 13 phút với 64 KB. Mảng không reset; `InitFile` ≤ 5000 word trên Quartus.
- **Kết quả (SPEC BLK-AXIMEM-001, `results/syn_fpga/ip_summary.csv`):** SRAM 64 KB = 151 LE, 64 M9K, 141,5 MHz; 25/25 mutant bị bắt; test PASS Icarus + Verilator. ROM không InitFile bị Quartus loại bỏ (0 M9K) nên số M9K thật của ROM đo ở mức SoC.
- **Đã loại:** wrapper DV cổng rời (Icarus 13 không chuyển tham số string); hỗ trợ WRAP/FIXED (không cần).

## [2026-12-19] D105 — Tổ chức lại cây thư mục: mỗi loại một thư mục gốc, mọi file đặt tên theo IP (theo yêu cầu của người dùng)
- **Quyết định:** bỏ `hw/`. Mỗi loại file có một thư mục gốc, bên trong liệt kê thẳng từng IP, và **mọi file mang tên IP** (không còn nhiều file cùng tên `SPEC.md`, `tests.yml`, `mutants.yml`). Loại khối (ip/prim/top) thành trường `kind: ip|prim|top` trong manifest (tùy chọn, mặc định `ip`; `prim` cho `apb_pkg`, `prim_arb_rr`, `prim_fifo_sync`; `top` cho `top_fpga`, `chip_de2115`). Hành vi RTL, test và công cụ không đổi: `.f` sinh ra tương đương bản cũ (chỉ khác tiền tố đường dẫn), `make sim` smoke và mutation cho mẫu IP cho kết quả như trước, lint sạch 19/19.
- **Bảng ánh xạ cũ → mới** (`<ip>` là tên IP; file `rtl/` phẳng vì không IP nào có thư mục con):

| Cũ | Mới |
|---|---|
| `hw/{ip,prim,top}/<ip>/<ip>.yml`, `<ip>.f`, `ibex_vendor.f` | `rtl/<ip>/<ip>.yml`, `<ip>.f`, `ibex_vendor.f` |
| `hw/*/<ip>/rtl/*.sv` | `rtl/<ip>/*.sv` (manifest: `rtl:` là tên file phẳng) |
| `hw/*/<ip>/data/<ip>_regs.yml` | `rtl/<ip>/<ip>_regs.yml`; `<ip>_reg_pkg.sv`, `<ip>_reg_top.sv` (sinh) cạnh nó |
| `hw/ip/sysdbg/fpga/*.sv` (ngoài manifest) | `rtl/sysdbg/*.sv` (giữ nguyên tên) |
| `hw/*/<ip>/sw/<ip>_regs.h` | `sw/include/<ip>_regs.h` (reggen sinh) |
| `hw/*/<ip>/dv/tests.yml`, `mutants.yml` | `dv/<ip>/<ip>_tests.yml`, `dv/<ip>/<ip>_mutants.yml` |
| `hw/*/<ip>/dv/*` (test, tb, `formal/`, `init.hex`, `*.f`) | `dv/<ip>/*` |
| `hw/dv/common`, `hw/dv/ref` | `dv/common`, `dv/ref` |
| `hw/*/<ip>/lint/*` | `lint/*` (một thư mục phẳng: `<ip>.vlt`, `<ip>.vbw`) |
| `hw/*/<ip>/doc/SPEC.md`, `SPEC.pdf` | `docs/ip/<ip>/<ip>_spec.md`, `<ip>_spec.pdf` |
| `hw/*/<ip>/doc/<tên>.dgm.yml` (+ `.svg .drawio .png`) | `docs/ip/<ip>/<tên>.dgm.yml` (+ sinh) |
| `docs/spec/soc/SPEC.md`, `SPEC.pdf`, `soc_*` | `docs/system/soc_spec.md`, `soc_spec.pdf`, `soc_*` |
| `docs/spec/boot/SPEC.md`, `SPEC.pdf`, `boot_*` | `docs/system/boot_spec.md`, `boot_spec.pdf`, `boot_*` |
| `hw/vendor/{ibex,riscv_dbg}` | `vendor/{ibex,riscv_dbg}` |

- **Tự chốt khi cài đặt (ngoài mô tả của người dùng):**
  1. `doc:` trong manifest là đường dẫn từ gốc repo (`docs/ip/<ip>/<ip>_spec.md`); `rtl:` là tên file phẳng (schema: `^[A-Za-z0-9_]+\.(sv|svh|v)$`). `vendor_f` giữ tính từ thư mục IP.
  2. `extra_rtl` trong `<ip>_tests.yml` tính từ `dv/<ip>/` (ví dụ `dma_tb.sv`); `InitFile`/`RomInit` giữ nguyên dạng tương đối so với `build/sim/<ip>/<bench>/<sim>_<cfg>` (sâu 5 cấp), chỉ đổi phần đuôi (`../../../../../dv/axi_mem/init.hex`).
  3. `reggen.outputs(regs_yml, root)`: RTL ghi cạnh file nguồn; header C và bảng trong spec ghi dưới `root` (mặc định gốc repo) vào `sw/include/` và `docs/ip/<ip>/<ip>_spec.md`.
  4. `.dir-locals.el`: thư mục thư viện verilog-mode là `"../<ip>"` (các thư mục RTL nằm cạnh nhau).
  5. Mutation chép `rtl/`, `dv/`, `lint/` và đặt symlink `vendor/`; vẫn dùng `build_root = <tmp>/build/sim/<ip>`, lỗi build không tính là bắt mutant.
  6. `lint/top_fpga.vlt`, `lint/chip_de2115.vlt`: waiver `*/hw/ip/*` và `*/hw/prim/*` thành danh sách `*/rtl/<ip>/*` cho từng IP và prim (không dùng `*/rtl/*` để không waive luôn top).
  7. `make docs` sinh PDF cho `*_spec.md` và `SPEC.md` của mã tham khảo/vendor (giữ tên `SPEC.md` ở `docs/references/opensource/*` và `vendor/*`, theo CLAUDE.md quy tắc 5). Hook pre-commit nhận cả `*_spec.md`.
  8. `top_fpga_spec.md` và `chip_de2115_spec.md` vẫn là file giữ chỗ (`# placeholder`), chưa sinh PDF.
  9. Comment `doc/SPEC.md` trong RTL đổi thành `docs/ip/<ip>/<ip>_spec.md` (hoặc `<ip>_spec.md` khi dòng quá dài); chỉ đổi comment. Ghi chú LỊCH SỬ trong `decisions.md` và nhật ký phiên giữ nguyên văn (đường dẫn cũ), cột trên cho biết cách đọc.
- **Lý do:** gom file cùng loại để tìm và duyệt dễ hơn (mọi RTL ở một nơi, mọi test ở một nơi), tên file duy nhất giúp mở nhiều file cùng lúc trong editor và tìm theo tên; `kind` giữ phân loại ip/prim/top mà không cần thêm cấp thư mục.
- **Đã loại:** giữ `hw/` và chỉ đổi tên file (vẫn nhiều thư mục `doc/`, `dv/` lồng nhau); thêm cấp thư mục theo loại (`rtl/ip/<ip>`, `rtl/prim/<ip>`) vì `kind` trong manifest đủ; đổi tên `SPEC.md` của mã tham khảo và vendor (khung của chúng khác, CLAUDE.md quy tắc 5 đã gọi tên `SPEC.md`).

## [2026-12-19] D106 — clk_sys của FPGA là 40 MHz (PLL 50 MHz × 4 / 5); firmware dựng theo đúng tần số của bitstream
- **Quyết định (theo ủy quyền, phiên 08):** `chip_de2115` tạo clk_sys = 40 MHz bằng `altpll` (`ClkMult = 4`, `ClkDiv = 5`) thay vì 50 MHz của D27. `fpga/de2-115/synth_soc/run.sh` dựng firmware bằng `make -C fw SYS_CLK_HZ=<Hz>` theo clock của từng cấu hình rồi nhúng `.hex` vào ROM (NCO của UART tính lúc dịch: 3020 ở 40 MHz).
- **Lý do:** Ibex small đứng riêng chỉ đạt 45,2 MHz (D100) và toàn SoC 43,87 MHz ở ràng buộc 40 MHz (slack +2,206 ns, Slow 85C); ở 50 MHz nhiều khả năng trượt timing (`soc_50_dev` có trong script nhưng chưa tổng hợp). Cụm SHA-256 và các IP khác đủ nhanh ở 40 MHz.
- **Hệ quả:** băng thông cụm SHA giảm 20% so với tính toán ở 50 MHz (D27); cần tính lại trong spec nếu số liệu thông lượng dùng 50 MHz. Ảnh nạp qua UART cho bitstream 40 MHz phải dựng cùng `SYS_CLK_HZ=40000000` (`build/fw_40000000hz/selftest.elf`).
- **Đã loại:** giữ 50 MHz và tối ưu đường găng của Ibex (chưa làm, có thể quay lại: seed Quartus, PHYSICAL_SYNTHESIS, RV32MSingleCycle/Fast tùy chọn).

## [2026-12-21] D107 — Đích FPGA duy nhất là DE0-Nano (EP4CE22F17C6); bỏ DE2-115; nạp và quan sát qua JTAG
- **Quyết định (người dùng):** chuyển toàn bộ sang kit DE0-Nano, không dùng DE2-115 nữa. Cụm SHA-256 `NumCores = 1`, SRAM 16 KB (`SramWords = 4096`), BootROM 16 KB, `clk_sys` 40 MHz (giữ D106, đo lại Fmax). DE0-Nano không có cổng UART: đường nạp và quan sát chính là JTAG (cầu JTAG → AXI của D80, USB-Blaster có sẵn trên board, như bản cũ ở `~/Study/KLtN/code` dùng JTAG-to-Avalon master); UART0 đưa ra GPIO_0[1:0] (PIN_D3 TX, PIN_C3 RX), chỉ dùng khi gắn module USB-UART ngoài.
- **Lý do:** người dùng chỉ có DE0-Nano. SoC bản DE2-115 (39 670 LE, 810 kbit) vượt EP4CE22 (22 320 LE, 66 M9K ≈ 608 kbit); `n1` là cấu hình nhỏ nhất của cụm (8 647 LE trên EP4CE115, số cũ không dùng để so sánh).
- **Hệ quả:** `chip_de2115` thành `chip_de0nano` (KEY[1:0], SW[3:0], LED[7:0]; `boot_sel_i` = SW[0]); `fpga/de2-115/` thành `fpga/de0-nano/`; số liệu Quartus ở `results/syn_fpga/` là của EP4CE115 và phải chạy lại cho EP4CE22 trước khi dùng. Cần thêm IP `dmi_axi` (master M3), công cụ PC qua `quartus_stp` và console qua bộ đệm trong SRAM (chi tiết chốt ở D108).
- **Đã loại:** giữ DE2-115 song song; thêm module USB-UART làm đường chính.

## [2026-12-21] D108 — Đường nạp và quan sát trên DE0-Nano: Programmer nạp bitstream; chương trình qua `RomInit` hoặc SRAM; dữ liệu qua cầu JTAG → AXI
- **Quyết định (người dùng):** dùng JTAG như dự án cũ (`~/Study/KLtN/code`): Quartus Programmer + USB-Blaster nạp `.sof`; chương trình cho CPU đặt trong BootROM bằng `RomInit` (mức 1, mỗi lần đổi phải tổng hợp lại) hoặc nạp vào SRAM `0x1000_0000` qua cầu JTAG → AXI (mức 2); dữ liệu và kết quả lúc chạy đọc/ghi qua `sw/pc_app/jtag_tool.py` + cầu `dmi_axi` (cầu của D80, master M3). Cùng một cáp USB-Blaster, kênh ảo `sld_virtual_jtag`; không cần module USB-UART (UART chỉ là tùy chọn, D107).
- **Thiết kế cầu (theo kế hoạch đã duyệt, chi tiết chốt khi viết SPEC):** dùng lại `sysdbg_dtm` (DMI 7 bit địa chỉ, 32 bit dữ liệu) + khối mới `dmi_axi`: thanh ghi `ADDR` (tự tăng), `WDATA` (ghi = phát AXI write), `RDATA` (đọc kết quả AXI read), `CMD/STATUS` (busy, lỗi BRESP/RRESP w1c, bit `ndmreset` xung 1 chu kỳ theo D92), `ID`. Nạp chương trình: `CPU_CTRL.hold = 1` (D87) → ghi ảnh vào SRAM → `SCRATCH1` = entry, `SCRATCH0 = JTAG_HANDOFF` → `hold = 0`.
- **Lý do:** DE0-Nano không có cổng UART và người dùng chưa có module USB-UART; JTAG đã chạy được trên kit này ở bản cũ; một cáp cho cả nạp bitstream và truy cập bus.
- **Đã loại:** UART làm đường chính (cần phần cứng ngoài); chỉ nhúng ROM (mỗi lần sửa firmware mất ≈ 7 phút tổng hợp).
- **Còn mở:** công cụ dựng firmware (gcc RISC-V hay assembler Python mở rộng) — chờ team chốt; bootloader C (UART) chỉ cần nếu giữ đường UART.

## [2026-12-22] D109 — Cầu `dmi_axi`: thanh ghi theo tập con System Bus Access của Debug Spec 0.13.2; chỉ 32 bit; console qua bộ đệm vòng trong SRAM (thay bản đồ thanh ghi của D108)
- **Quyết định (người dùng, plan mode):** IP mới `dmi_axi` nhận DMI của `sysdbg_dtm` và là master AXI4 M3. Bản đồ thanh ghi theo Debug Spec 0.13.2 §3.12 (`docs/references/specs/riscv-debug-spec-0.13.2.pdf`):
  - `dmcontrol` (0x10): `dmactive` (bit 0; bằng 0 thì khối SBA bị giữ ở reset) và `ndmreset` (bit 1). Ghi `ndmreset = 1` phát **xung 1 chu kỳ** tới SYSCTRL rồi tự xóa (giữ D92; spec dùng mức). Các bit khác đọc ra 0.
  - `dmstatus` (0x11): chỉ đọc, `version = 2`, `authenticated = 1`.
  - `sbcs` (0x38): `sbversion = 1`, `sbbusyerror` (w1c), `sbbusy`, `sbreadonaddr`, `sbaccess` (chỉ 2 hợp lệ), `sbautoincrement`, `sbreadondata`, `sberror` (w1c), `sbasize = 32`, `sbaccess32 = 1`.
  - `sbaddress0` (0x39), `sbdata0` (0x3C) theo §3.12.19 và §3.12.23.
  - Mã lỗi: 3 lệch địa chỉ, 4 sai cỡ, 2 DECERR, 7 SLVERR hoặc bị hủy do reset hệ thống.
  - AXI: một beat 32 bit (`len = 0`, `size = 2`, `wstrb = 4'hF`), tối đa một giao dịch đang bay. Tự tăng địa chỉ 4 sau mỗi giao dịch bus thành công.
  - Khối chạy ở miền `rst_por`. Cổng `rst_sys_ni` hủy giao dịch đang bay khi crossbar bị reset.
  - Console của firmware là bộ đệm vòng ở địa chỉ cố định trong SRAM; `jtag_tool.py` đọc qua cầu.
- **Lý do:** có đặc tả gốc để dẫn chứng (quy tắc 5.1); OpenOCD có thể dùng lại về sau; 32 bit đủ cho nạp chương trình, đọc digest và thanh ghi; console bằng SRAM không thêm RTL.
- **Đã loại:** thanh ghi riêng `ADDR/WDATA/RDATA/CMD/ID` của D108 (không có chuẩn gốc); FIFO console phần cứng kiểu JTAG UART (thêm RTL và M9K); truy cập 8/16 bit (thêm logic chọn lane và test).
- **Còn mở:** `dmi_rst_no` của DTM chưa nối vào cầu; chưa có bộ đếm timeout bus (crossbar luôn trả DECERR cho vùng trống).

## [2026-12-22] D110 — Manifest có khóa `fpga_rtl` (file chỉ-FPGA) và `fpga_sim` (mô hình primitive Quartus); `ipgen files --fpga` cho tổng hợp (đóng TBD-002 của BLK-SYSDBG-001)
- **Quyết định:** schema manifest thêm hai khóa tùy chọn, tên file phẳng trong `rtl/<ip>/`:
  - `fpga_rtl`: file chỉ dùng khi tổng hợp FPGA (bọc primitive của Quartus, như `sysdbg_vjtag_altera.sv` bọc `sld_virtual_jtag`). Không vào `.f`, không vào mô phỏng; chỉ có trong `ipgen.py files --fpga`, mà `fpga/de0-nano/synth_soc/run.sh` dùng.
  - `fpga_sim`: mô hình mô phỏng của primitive đó (`sld_virtual_jtag_sim.sv`). Chỉ dùng kèm `fpga_rtl`; `util/flow/lint.py` lint cả `fpga_rtl` và `fpga_sim` để file chỉ-FPGA vẫn được Verilator kiểm; không bao giờ tổng hợp.
  - `sysdbg.yml` khai báo hai file trên; `chip_de0nano` đặt `sysdbg_vjtag_altera` nối vào cổng quét `jtag_*` của `top_fpga`.
- **Lý do:** một nguồn cho danh sách file (quy tắc 6.2), không liệt kê file trong script; giữ được lint cho file chỉ-FPGA; đúng đề xuất trong TBD-002 của BLK-SYSDBG-001.
- **Đã loại:** chuyển file bọc sang `rtl/chip_de0nano/` (đổi tên module, sửa nhiều test và tài liệu sysdbg); bọc `sld_virtual_jtag` bằng `ifdef SYNTHESIS_QUARTUS` (bench `vjtag` hiện có không còn thử được bộ bọc); ghi đường dẫn file trong `run.sh` như `synth_ip` đang làm (vi phạm một nguồn).

## [2026-12-22] D111 — Toolchain của máy phát triển mới: env micromamba `soc` + xPack gcc; chỉ đủ cho đường FPGA
- **Quyết định:** cài lại đúng bản ghim của `tools/versions.yml` cho đường FPGA: verilator 5.054, iverilog 13.0, cocotb 2.1.0, cocotbext-axi 0.1.28, pillow 12.1.1, pandoc 3.14, typst 0.15.1, riscv gcc xPack 15.2.0, Quartus 24.1std. Khác nguồn ghim: emacs 30.2 lấy từ conda-forge (không phải apt); font Noto Sans lấy các file tĩnh từ gói Ubuntu `fonts-noto-core` (20201225) vào `~/.local/share/fonts` (không cần sudo); node 18.20.8 thay cho v22 (hình sinh ra trùng từng byte với hình đã commit).
- **Chưa cài:** sby, yosys, fusesoc, openlane, PDK sky130 (formal và ASIC, hoãn theo D97). Formal của `axi_xbar` chưa chạy lại được trên máy này.
- **Lưu ý:** thiếu Noto Sans thì `dgm.py` đo bằng DejaVu, hình phình rộng và báo DGM-FONT; không sửa nguồn hình để né, hãy cài font.
- **Đã loại:** font biến thiên `font-ttf-noto` của conda-forge (đo sai chữ đậm).

## [2026-12-22] D112 — Ứng dụng đo `fw/apps/hash`: bốn đường băm trên cùng dữ liệu; `jtag_tool.py load` reset hệ thống trước khi truy cập bus
- **Quyết định:** đo trên board bằng một ứng dụng nhận file từ PC qua JTAG (`jtag_tool.py hash`) và băm bằng C (`sw/sha256_sw`), assembly RV32IMC viết tay (`sha256_compress.S`, chỉ thay hàm nén), bộ tăng tốc do CPU nạp và qua DMA. Bộ đệm 10 KB; file lớn hơn thì không đo DMA (một lần START là một message, D94) và gửi nhiều khối cho ba đường còn lại.
- **Sửa công cụ:** giữ CPU (`CPU_CTRL.hold`) giữa lúc đang truy cập SRAM để lại giao dịch dở làm kẹt bus (đã gặp trên board: `sbbusyerror`, `rd` không trả lời; `ndmreset` gỡ được). `load` giờ phát `ndmreset` và xóa cờ SBA **trước** mọi truy cập bus, rồi giữ CPU và `ndmreset` lần nữa như cũ.
- **Lý do:** người dùng cần so phần mềm (C và assembly) với phần cứng trên kit thật; DMA dùng được mà không phải đổi RTL.
- **Đã loại:** sửa DMA để ghép nhiều khối (đổi RTL, tổng hợp lại trong khi còn 2 % LE); chế độ VIDEO chia đoạn (digest khác SHA-256 thường).

## [2026-12-22] D113 — Phạm vi ứng dụng: chỉ băm ảnh và text (file), không xử lý video
- **Quyết định:** ứng dụng trên board là băm và kiểm file (ảnh, text) gửi từ PC. Không làm luồng video (hash chain theo frame, Ethernet/UDP, VGA overlay).
- **Lý do:** người dùng chọn.
- **Đã loại:** ứng dụng xác thực video theo frame (D1–D9 và mục tiêu trong `CLAUDE.md`, `soc_spec`).
- **Còn mở:** HMAC có còn là yêu cầu không; chế độ VIDEO của `sha256_cluster` giữ hay bỏ (RTL chưa đổi); sửa mô tả đề tài trong `CLAUDE.md`, `00_overview.md`, `soc_spec` và xác nhận với giảng viên hướng dẫn.

## [2026-12-22] D114 — Báo cáo khóa luận dạng docx sinh bằng script; thêm python-docx và matplotlib
- **Quyết định:** báo cáo `docs/report_pdf/kltn_23520224_23520265.docx` được sinh bởi `docs/report_pdf/kltn_src/build_kltn.py` (python-docx; đồ thị bằng matplotlib; sơ đồ từ `*.dgm.yml` cùng thư mục). Số liệu lấy từ `results/`. Không sửa tay phần số trong docx. Báo cáo không có chương kiểm chứng; PD và UVM (Vivado XSim) ghi ở mức kế hoạch.
- **Số đo bốn đường băm:** `results/board/hash_4duong.csv`, đo bằng `python3 docs/report_pdf/kltn_src/do_hash.py` (soc_40_dev 40 MHz, Quartus 24.1std Build 1077, riscv-none-elf-gcc 15.2.0 -O2).
- **Công cụ:** python-docx 1.2.0, matplotlib 3.11.2 (pip, env soc). Số trang của mục lục cần LibreOffice có Writer (`libreoffice-writer`); máy hiện chỉ có `libreoffice-core`, lần dựng này dùng gói Writer giải nén tạm ngoài repo.
- **Lý do:** người dùng yêu cầu file docx giống báo cáo đồ án trước; sinh bằng script để đo lại thì dựng lại được.
- **Đã loại:** soạn tay trong Word (số liệu dễ lệch nguồn); pandoc từ markdown (không kiểm soát được bìa và bảng theo mẫu).

## [2026-12-25] D115 — Kiểm chứng mức IP chuyển từ cocotb sang UVM 1.2 trên Vivado xsim 2023.2
- **Quyết định:** 17 IP trong `dv/` (trừ `top_fpga` là mức SoC) dùng testbench UVM ở `dv/<ip>/verif/uvm/{common,interface,agent,scoreboard,env,sequence,test,tb}`, theo cấu trúc của dự án mẫu `dma_blk`. Phần dùng chung ở `dv/common/uvm/`.
  - Một lớp test cho mỗi IP; sequence chọn bằng `+SEQ_CLASS`. Tên sequence: `<ip>_<khía cạnh>_seq` (happy) và `<ip>_<khía cạnh>_corner_seq` (biên).
  - Mỗi IP có `dv/<ip>/<ip>_testplan.csv`; cột Status và Covered do `util/flow/uvmflow.py` ghi theo kết quả chạy thật, không điền tay.
  - Lệnh: `make sim IP=<ip> [SUITE=smoke|regress|full] [CONFIG=..] [TEST="<seq> .."]`, `make mutate IP=<ip>`, hoặc `util/frun test-testc=<ip>_test-seqc=<seq> --ip <ip>`.
  - Bench cocotb của 17 IP được gỡ (còn trong git ở `e8276ea`). Giữ `dv/sysdbg/jtag_scan.py` vì test SoC `top_fpga` dùng, và `dv/axi_xbar` phần formal.
  - RTL không đổi. Lỗi còn lại và giới hạn của xsim ghi ở `docs/uvm_bug_report.md`.
- **Lý do:** người dùng yêu cầu môi trường UVM như dự án mẫu của giảng viên; máy có sẵn Vivado 2023.2 kèm UVM 1.2.
- **Đã loại:** chạy UVM bằng Verilator (chưa thử; người dùng chọn Vivado 2023.2); giữ song song hai môi trường (hai nơi khai báo cùng một yêu cầu).
- **Còn mở:** chương kiểm chứng và ma trận truy vết trong 17 SPEC, `CLAUDE.md` mục 4 và 7 còn nhắc test cocotb.
