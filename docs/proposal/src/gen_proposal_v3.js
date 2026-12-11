// Sinh docs/proposal/de_xuat_do_an_v3.docx — chạy: NODE_PATH=<node_modules> node gen_proposal_v2.js <out.docx>
const fs = require('fs');
const { Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell, WidthType, ShadingType,
  HeadingLevel, AlignmentType, LevelFormat, BorderStyle, Footer, PageNumber } = require('docx');

const FONT = "Arial", W = 9638;
function runs(t) { return t.split(/(\*\*[^*]+\*\*)/).filter(Boolean).map(s =>
  s.startsWith("**") ? new TextRun({ text: s.slice(2, -2), bold: true }) : new TextRun(s)); }
const p = (t, o = {}) => new Paragraph({ spacing: { after: 120 }, ...o, children: runs(t) });
const bullet = t => new Paragraph({ numbering: { reference: "b", level: 0 }, spacing: { after: 60 }, children: runs(t) });
const h1 = t => new Paragraph({ heading: HeadingLevel.HEADING_1, children: [new TextRun(t)] });
const h2 = t => new Paragraph({ heading: HeadingLevel.HEADING_2, children: [new TextRun(t)] });
const gap = () => new Paragraph({ spacing: { after: 120 }, children: [] });
const bd = { style: BorderStyle.SINGLE, size: 4, color: "A0A0A0" }, borders = { top: bd, bottom: bd, left: bd, right: bd };
function table(header, rows, widths) {
  const mk = (cells, head) => new TableRow({ tableHeader: head, cantSplit: true, children: cells.map((c, i) => new TableCell({
    width: { size: widths[i], type: WidthType.DXA }, borders, margins: { top: 50, bottom: 50, left: 90, right: 90 },
    shading: head ? { type: ShadingType.CLEAR, fill: "1F3864", color: "auto" } : undefined,
    children: [new Paragraph({ children: head ? [new TextRun({ text: c, bold: true, color: "FFFFFF", size: 20 })]
      : c.split(/(\*\*[^*]+\*\*)/).filter(Boolean).map(s => new TextRun({ text: s.replace(/\*\*/g, ""), bold: s.startsWith("**"), size: 20 })) })],
  })) });
  return new Table({ width: { size: W, type: WidthType.DXA }, columnWidths: widths, rows: [mk(header, true), ...rows.map(r => mk(r, false))] });
}
const mono = lines => lines.map((l, i) => new Paragraph({ keepNext: i < lines.length - 1, keepLines: true, spacing: { after: 0, line: 240 }, children: [new TextRun({ text: l, font: "Courier New", size: 16 })] }));

const arch = [
"  PC (app Python) --- UDP / Gigabit Ethernet ---+",
"                                                |",
"  +-------------- DE2-115 . Cyclone IV E EP4CE115 -------------+",
"  |                                             v              |",
"  |  Ibex RV32IMC --> OBI->AXI bridge       GbE MAC + UDP      |",
"  |                        |                offload            |",
"  |                        |                  |      |         |",
"  |  --- AXI4 Crossbar ----+------------------+      |         |",
"  |   |           |           |           |          | stream  |",
"  |  BootROM/    SDRAM ctrl    DMA      SHA-256 Cluster        |",
"  |  SRAM(M9K)   (128 MB)   (multi-ch,  - N x SHA-256 core     |",
"  |                          SG)        - HMAC engine          |",
"  |                                     - Merkle scheduler     |",
"  |                  |                                         |",
"  |          AXI-to-APB bridge                                 |",
"  |  UART  GPIO  Timer  SPI  PLIC/CLINT  SD host  VGA+overlay  |",
"  +------------------------------------------------------|-----+",
"                                                         v",
"                                   Man hinh VGA: VERIFIED / TAMPERED",
];

const C = [
  new Paragraph({ heading: HeadingLevel.TITLE, alignment: AlignmentType.CENTER, children: [new TextRun("Đề xuất đồ án tốt nghiệp")] }),
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 80 }, children: [new TextRun({ text: "Secure Video Provenance SoC", bold: true, size: 30 })] }),
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 80 }, children: [new TextRun({ text: "RISC-V SoC tích hợp bộ tăng tốc SHA-256 cho xác thực luồng video — từ FPGA đến GDSII", italics: true, color: "404040" })] }),
  new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 360 }, children: [new TextRun({ text: "Phiên bản 3 · 11/12/2026 · Đồ án tốt nghiệp hướng nghiên cứu", color: "595959", size: 20 })] }),

  h2("Thay đổi so với v2"),
  bullet("Sửa giao diện Ethernet: board chỉ hỗ trợ **RGMII** và MII (theo DE2-115 User Manual v2.3), **không có GMII**. MAC được viết theo chuẩn RGMII, MII 100 Mbps làm phương án dự phòng."),
  bullet("Hỗ trợ **3 chế độ dữ liệu**: video 720p RGB565, video 1080p YUV420 và **FILE** (text hoặc file bất kỳ)."),
  bullet("Chốt bus **AXI4** (+ AXI4-Stream, APB), PDK **SKY130**, app PC bằng **Python + OpenCV**."),
  bullet("Thông số DE2-115 đã được đối chiếu với manual chính thức."),
  h1("1. Ý tưởng và động lực"),
  p("SoC dùng để ký số và chống giả mạo luồng video. PC gửi video hoặc file sang board qua Gigabit Ethernet. Bộ tăng tốc SHA-256 băm từng frame theo thời gian thực ngay khi dữ liệu đi vào. Các frame được nối thành chuỗi hash giống blockchain rồi ký bằng HMAC. Kết quả hiện trên màn hình VGA và gửi về PC: frame nguyên vẹn thì báo **VERIFIED**, frame bị sửa, chèn hoặc xóa thì báo **TAMPERED**."),
  p("Hệ thống hỗ trợ 3 chế độ dữ liệu:"),
  table(["Chế độ", "Cách băm", "Hiển thị"], [
    ["VIDEO_720P_RGB565", "Băm từng frame (~55 MB/s ở 30 fps), hash chain, ký HMAC", "VGA 720p đầy đủ + overlay"],
    ["VIDEO_1080P_YUV420", "Băm từng frame ở độ phân giải gốc (~93 MB/s ở 30 fps)", "VGA chỉ hiện preview thu nhỏ; video đầy đủ xem trên app PC"],
    ["FILE (text/file bất kỳ)", "SHA-256 / HMAC chuẩn của cả file, khớp sha256sum", "Mã hash trên VGA và PC"],
  ], [2600, 4238, 2800]),
  gap(),
  bullet("**Có ứng dụng thật.** Chuẩn C2PA về nguồn gốc nội dung, chống deepfake, camera giám sát và bodycam đều cần chứng minh video không bị chỉnh sửa."),
  bullet("**Bắt buộc phải có tăng tốc phần cứng.** Video 720p30 RGB565 tốn khoảng 55 MB/s, 1080p30 YUV420 khoảng 93 MB/s. Ibex chạy SHA-256 bằng phần mềm chỉ đạt cỡ 1 MB/s."),
  bullet("**Có bài toán kiến trúc.** SHA-256 xử lý tuần tự, nên nhiều lõi không làm nhanh việc băm một luồng dữ liệu. Phải song song hóa theo frame, tile hoặc cây Merkle. Đồng thời phải tối ưu đường dữ liệu theo kiểu zero-copy để không cạn băng thông SDRAM."),

  h1("2. Nền tảng phần cứng: Terasic DE2-115"),
  table(["Thành phần", "Thông số", "Vai trò trong đồ án"], [
    ["FPGA", "Cyclone IV E EP4CE115F29C7, 114.480 LE, 432 khối M9K (~3,9 Mbit), 4 PLL", "Toàn bộ SoC, cụm SHA 4–8 lõi"],
    ["SDRAM", "128 MB (32M x 32-bit), thêm 2 MB SRAM và 8 MB flash", "Frame buffer, bộ nhớ chương trình lớn"],
    ["Ethernet", "2× 10/100/1000, PHY Marvell 88E1111, chỉ RGMII/MII (jumper JP1/JP2)", "Nhận video/file từ PC, gửi kết quả về"],
    ["Khe SD", "SD card socket, hỗ trợ SPI và SD 4-bit", "Nguồn dữ liệu thứ hai (file lưu sẵn)"],
    ["VGA", "DAC video ADV7123", "Hiển thị video + overlay kết quả"],
    ["Khác", "RS-232, switch, nút bấm, LED, LED 7 đoạn, LCD 16x2, EPCS64", "Debug, console, hiển thị trạng thái"],
  ], [1600, 4438, 3600]),
  p("Nguồn: DE2-115 User Manual v2.3 (Terasic, 2017).", { spacing: { before: 80, after: 120 } }),

  h1("3. Kiến trúc tổng thể"),
  ...mono(arch), gap(),
  table(["Khối", "Phương án", "Độ khó"], [
    ["CPU", "Ibex RV32IMC (lowRISC) + bridge OBI→AXI4. Firmware bare-metal C, ngắt qua PLIC/CLINT", "★★★"],
    ["Bus", "AXI4 32-bit có burst cho đường dữ liệu chính, APB cho ngoại vi. Tự viết crossbar và bridge, kiểm chứng formal", "★★★★"],
    ["SHA-256", "Lõi 1 round/cycle, tối ưu critical path (precompute W+K, CSA). Cụm N lõi + HMAC + Merkle scheduler, nhận AXI-Stream", "★★★★"],
    ["GbE MAC + UDP", "MAC RGMII tự viết (125 MHz, truyền ở cả 2 sườn clock), kiểm CRC, lọc/bóc tách UDP bằng phần cứng, đưa payload thẳng vào SHA và DMA", "★★★★★"],
    ["SDRAM ctrl", "Controller cho bus 32-bit, có arbiter cho DMA/VGA/CPU", "★★★★"],
    ["DMA", "Nhiều kênh, scatter-gather, memory↔stream", "★★★"],
    ["SD host", "SPI mode trước, nâng lên SD 4-bit nếu còn thời gian", "★★★"],
    ["VGA", "Đọc frame buffer, chèn overlay chữ VERIFIED/TAMPERED và mã hash", "★★"],
    ["Phần mềm", "Driver/HAL C cho SoC. App PC bằng Python (OpenCV + UDP) để gửi video, sửa frame cố ý và hiển thị kết quả", "★★"],
    ["Kiểm chứng", "cocotb + hashlib làm golden model, test vector NIST CAVP, Verilator/Questa, SBY formal cho AXI, đo coverage", "★★★★"],
    ["Physical design", "OpenLane2/OpenROAD trên SKY130 (sky130_fd_sc_hd): synth → floorplan → PnR → CTS → STA → DRC/LVS → GDSII", "★★★★★"],
  ], [1700, 6638, 1300]),
  h2("Hai cấu hình"),
  bullet("**Cấu hình FPGA (DE2-115):** đầy đủ SDRAM, GbE, SD, VGA, dùng để demo end-to-end."),
  bullet("**Cấu hình ASIC (SKY130):** Ibex + bus + cụm SHA + DMA + SRAM macro + UART/SPI/QSPI. Không gồm SDRAM, MAC, VGA. Đây là phần lõi để đi đến GDSII."),

  h1("4. Luồng dữ liệu và ngân sách băng thông"),
  bullet("**Đường hash-on-the-fly:** GbE → MAC → UDP offload → (1) cụm SHA để băm trực tiếp, (2) DMA → SDRAM làm frame buffer. CPU không chạm vào từng gói."),
  bullet("**Đường hiển thị:** SDRAM → VGA controller → màn hình, có overlay."),
  bullet("Gigabit Ethernet: tối đa ~125 MB/s, thực tế qua UDP khoảng 100–115 MB/s → đủ cho 720p30 RGB565 (~55 MB/s) hoặc 1080p30 YUV420 (~93 MB/s)."),
  bullet("Mỗi lõi SHA-256 ở 100 MHz đạt ~98 MB/s (64 byte/65 cycle). 4 lõi ~390 MB/s, vượt xa đường vào → accelerator không phải nút thắt."),
  bullet("SDRAM 32-bit là tài nguyên chung giữa ghi frame, đọc VGA và CPU → cần arbiter. Đây là lý do băm trực tiếp từ stream thay vì đọc lại từ SDRAM."),

  h1("5. Các chỉ số đánh giá"),
  bullet("Thông lượng accelerator đo riêng (dữ liệu nạp sẵn) và thông lượng end-to-end (từ PC đến lúc có kết quả)."),
  bullet("Speedup so với chạy SHA-256 bằng phần mềm trên Ibex (dự kiến 100–500 lần)."),
  bullet("FPGA: LE, M9K, Fmax. ASIC: diện tích µm², công suất, Fmax, throughput/area. So sánh với các công trình liên quan (Chaves 2006, McEvoy 2006, secworks/sha256, OpenTitan HMAC)."),
  bullet("Độ chính xác: 100% test vector NIST CAVP đều pass. Phát hiện đúng frame bị sửa, chèn hoặc xóa trong demo."),

  h1("6. Toolchain"),
  table(["Mục đích", "Công cụ", "Trạng thái"], [
    ["FPGA synth/PnR", "Quartus Prime 24.1 std", "Đã có"],
    ["Mô phỏng", "Questa FSE, Verilator, Icarus", "Đã có"],
    ["Testbench", "cocotb 2.1 + Python hashlib (Icarus 13, Verilator 5.054)", "Đã cài"],
    ["Formal", "SymbiYosys (SBY), EQY", "Đã có"],
    ["Lint", "Verible, Verilator lint", "Đã có"],
    ["Phần mềm", "riscv-none-elf-gcc 15.2, Spike (Ibex cosim)", "Đã có"],
    ["ASIC", "OpenLane 2.3.10, PDK SKY130, OpenROAD/Magic/Netgen/KLayout", "OpenLane + PDK đã cài; bộ tool qua Nix"],
  ], [2400, 5238, 2000]),

  h1("7. Lộ trình khoảng 3 tuần"),
  table(["Giai đoạn", "Nội dung", "Kết quả đầu ra"], [
    ["Ngày 1–2", "Spec chi tiết: memory map, register map, giao diện. Cài cocotb/OpenLane2/PDK. Chạy Ibex hello-world trong Verilator", "Spec v1, môi trường sẵn sàng"],
    ["Ngày 3–5", "Lõi SHA-256, HMAC, cụm SHA. Testbench cocotb với test vector NIST. Formal cho handshake", "SHA cluster pass 100% vector"],
    ["Ngày 6–8", "Bridge OBI→AXI, AXI crossbar, APB bridge, UART/GPIO/Timer/PLIC, DMA, SDRAM controller. Firmware C. Mô phỏng toàn SoC", "SoC chạy firmware trong mô phỏng"],
    ["Ngày 9–12", "Bring-up trên DE2-115: Ibex + UART → SDRAM → GbE MAC/UDP → SD → VGA. Viết app PC", "Từng khối chạy trên board"],
    ["Ngày 13–14", "Demo end-to-end, đo thông lượng và tài nguyên", "Demo video + số đo"],
    ["Ngày 15–19", "Physical design cấu hình ASIC: synth, floorplan, PnR, CTS, sửa timing, DRC/LVS", "GDSII sạch DRC/LVS"],
    ["Ngày 20–21", "Viết báo cáo, slide, quay video demo", "Báo cáo hoàn chỉnh"],
  ], [1500, 5338, 2800]),

  h1("8. Rủi ro và hướng giảm thiểu"),
  table(["Rủi ro", "Hướng giảm thiểu"], [
    ["Quartus không đọc được hết SystemVerilog của Ibex", "Chuyển sang Verilog bằng sv2v hoặc Yosys + slang trước khi đưa vào Quartus. Kiểm tra ngay ngày 1–2"],
    ["Timing RGMII (125 MHz DDR) trên Cyclone IV C7", "Dùng PLL dịch pha và thanh ghi DDIO, đặt constraint SDC chặt. Có thể lùi về MII 100 Mbps bằng jumper JP1/JP2"],
    ["Băng thông SDRAM không đủ", "Hash-on-the-fly từ stream, arbiter ưu tiên VGA, giảm độ phân giải"],
    ["OpenLane không đóng được timing hoặc diện tích", "Giảm số lõi SHA trong bản ASIC, hạ clock mục tiêu, dùng macro SRAM OpenRAM"],
    ["Debug trên board mất nhiều thời gian", "Mô phỏng toàn SoC trước khi nạp, dùng SignalTap, bring-up từng khối một"],
  ], [3400, 6238]),

  h1("9. Các quyết định đã chốt"),
  table(["Mã", "Quyết định"], [
    ["D2", "Physical design: OpenLane2 / OpenROAD"],
    ["D3", "CPU: Ibex RV32IMC (không tự viết)"],
    ["D4", "HDL: SystemVerilog"],
    ["D5", "Đồ án tốt nghiệp hướng nghiên cứu"],
    ["D6", "Nguồn video: PC qua Ethernet (+ thẻ SD)"],
    ["D7", "Board: Terasic DE2-115 (thay DE0-Nano)"],
    ["D8", "Gigabit Ethernet trên board, tự viết MAC + UDP offload"],
    ["D9", "Dùng khe SD trên board"],
    ["D10", "3 chế độ dữ liệu: video 720p RGB565, video 1080p YUV420, FILE (text/file bất kỳ)"],
    ["D11", "App PC: Python + OpenCV"],
    ["D12", "Bus chính: AXI4 (+ AXI4-Stream, APB)"],
    ["D13", "PDK: SKY130 (sky130_fd_sc_hd)"],
  ], [1000, 8638]),
  h2("Câu hỏi còn mở"),
  bullet("Hạn nộp và template báo cáo của trường."),
];

const doc = new Document({
  creator: "DatPC", title: "Đề xuất đồ án SHA-256 SoC v2",
  styles: {
    default: { document: { run: { font: FONT, size: 22 } } },
    paragraphStyles: [
      { id: "Title", name: "Title", basedOn: "Normal", run: { font: FONT, size: 40, bold: true, color: "1F3864" }, paragraph: { spacing: { before: 0, after: 120 }, keepNext: true } },
      { id: "Heading1", name: "Heading 1", basedOn: "Normal", next: "Normal", quickFormat: true, run: { font: FONT, size: 30, bold: true, color: "1F3864" }, paragraph: { spacing: { before: 320, after: 140 }, keepNext: true, outlineLevel: 0 } },
      { id: "Heading2", name: "Heading 2", basedOn: "Normal", next: "Normal", quickFormat: true, run: { font: FONT, size: 24, bold: true, color: "2F5496" }, paragraph: { spacing: { before: 200, after: 100 }, keepNext: true, outlineLevel: 1 } },
    ],
  },
  numbering: { config: [{ reference: "b", levels: [{ level: 0, format: LevelFormat.BULLET, text: "•", alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 540, hanging: 270 } } } }] }] },
  sections: [{
    properties: { page: { size: { width: 11906, height: 16838 }, margin: { top: 1134, bottom: 1134, left: 1134, right: 1134 } } },
    footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.CENTER, children: [new TextRun({ children: ["Trang ", PageNumber.CURRENT], size: 18, color: "808080" })] })] }) },
    children: C,
  }],
});
Packer.toBuffer(doc).then(b => fs.writeFileSync(process.argv[2], b));
