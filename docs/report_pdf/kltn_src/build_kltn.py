#!/usr/bin/env python3
"""Dựng báo cáo khóa luận (docx) từ số liệu trong results/ và hình sinh từ mã.

Tác giả: Phạm Chí Đạt, Đinh Khánh Đăng.
Chạy từ bất kỳ đâu:  python3 docs/report_pdf/kltn_src/build_kltn.py
Phụ thuộc: python-docx, matplotlib, LibreOffice (soffice), poppler (pdftotext).
Đầu ra (sinh tự động): docs/report_pdf/kltn_23520224_23520265.docx
Mục lục và danh mục hình/bảng có số trang lấy từ bản PDF do LibreOffice dựng (dựng hai lượt).
"""
from __future__ import annotations

import csv
import re
import shutil
import subprocess
import tempfile
from datetime import datetime
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
from docx import Document  # noqa: E402
from docx.enum.section import WD_SECTION  # noqa: E402
from docx.enum.table import WD_TABLE_ALIGNMENT  # noqa: E402
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK, WD_TAB_ALIGNMENT, WD_TAB_LEADER  # noqa: E402
from docx.oxml import OxmlElement  # noqa: E402
from docx.oxml.ns import qn  # noqa: E402
from docx.shared import Cm, Pt, RGBColor  # noqa: E402

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = HERE.parent / "kltn_23520224_23520265.docx"
CHARTS = ROOT / "build" / "report_charts"
FONT = "Times New Roman"
MONO = "Courier New"
BLUE = "1F5C7F"
TEXT_CM = 16.0
CLK = 40e6


# --------------------------------------------------------------------------------------------- số liệu
def load_hash() -> list[dict]:
    with (ROOT / "results/board/hash_4duong.csv").open() as f:
        return list(csv.DictReader(f))


def load_soc() -> dict:
    with (ROOT / "results/syn_fpga/soc_summary.csv").open() as f:
        return [r for r in csv.DictReader(f) if r["device"] == "EP4CE22F17C6"][-1]


def load_hier() -> dict:
    out = {}
    pat = re.compile(r";(\s*)\|([^;]+?)\|\s*;\s*(\d+) \(\d+\)\s*;\s*(\d+) \(\d+\)\s*;[^;]*;\s*(\d+)\s*;\s*(\d+)")
    for line in (ROOT / "results/syn_fpga/soc_40_dev_hier.txt").read_text().splitlines():
        m = pat.match(line)
        if m:
            out[m.group(2).split(":")[-1]] = tuple(int(m.group(i)) for i in (3, 4, 5, 6))
    return out


HASH = load_hash()
SOC = load_soc()
HIER = load_hier()
ROW = {r["ten"]: r for r in HASH}
IMG = ROW["anh_mau.png"]
KEYS = (("c", "Phần mềm C"), ("asm", "Phần mềm assembly"), ("cpu", "Phần cứng, CPU nạp"), ("dma", "Phần cứng, DMA"))


def vn(x: float, d: int = 0) -> str:
    s = f"{x:,.{d}f}"
    return s.replace(",", "\0").replace(".", ",").replace("\0", " ")


def cyc(r: dict, k: str) -> int | None:
    return int(r[f"cyc_{k}"]) if r[f"cyc_{k}"] else None


# --------------------------------------------------------------------------------------------- đồ thị
def charts() -> dict[str, Path]:
    CHARTS.mkdir(parents=True, exist_ok=True)
    plt.rcParams.update({"font.family": "DejaVu Serif", "font.size": 11})
    colors = ["#6f6f6f", "#44546a", "#b08000", "#1f4e79"]
    out = {}

    fig, ax = plt.subplots(figsize=(7.2, 3.6))
    vals = [cyc(IMG, k) / int(IMG["byte"]) for k, _ in KEYS]
    bars = ax.bar([n.replace(", ", ",\n").replace("Phần mềm ", "Phần mềm\n") for _, n in KEYS], vals, color=colors)
    ax.set_yscale("log")
    ax.set_ylim(0.5, 800)
    ax.set_ylabel("cycle / byte (thang log)")
    for b, v in zip(bars, vals):
        ax.text(b.get_x() + b.get_width() / 2, v * 1.12, vn(v, 1), ha="center", fontsize=10)
    ax.spines[["top", "right"]].set_visible(False)
    out["cpb"] = CHARTS / "cycle_per_byte.png"
    fig.tight_layout()
    fig.savefig(out["cpb"], dpi=200)
    plt.close(fig)

    sweep = sorted((r for r in HASH if r["loai"] == "quet"), key=lambda r: int(r["byte"]))
    xs = [int(r["byte"]) for r in sweep]
    fig, ax = plt.subplots(figsize=(7.2, 3.9))
    for (k, name), c, mk in zip(KEYS, colors, "osD^"):
        ax.plot(xs, [cyc(r, k) / CLK * 1e3 for r in sweep], marker=mk, color=c, label=name)
    ax.set_xscale("log", base=2)
    ax.set_yscale("log")
    ax.set_xticks(xs, [str(x) for x in xs], rotation=45, fontsize=9)
    ax.set_xlabel("kích thước dữ liệu (byte)")
    ax.set_ylabel("thời gian băm (ms, thang log)")
    ax.grid(True, which="major", alpha=0.3)
    ax.legend(fontsize=9)
    out["sweep"] = CHARTS / "thoi_gian_theo_kich_thuoc.png"
    fig.tight_layout()
    fig.savefig(out["sweep"], dpi=200)
    plt.close(fig)

    blocks = [("Cụm SHA-256", "u_cluster"), ("Ibex", "u_ibex"), ("Crossbar AXI4", "u_xbar"), ("TIMER", "u_timer"),
              ("Mạng APB", "u_apb"), ("GPIO", "u_gpio"), ("DMA", "u_dma"), ("UART", "u_uart"), ("BootROM", "u_rom"),
              ("DTM (JTAG)", "u_dtm"), ("Cầu DMI-AXI", "u_dmi_axi"), ("SRAM (điều khiển)", "u_sram")]
    blocks.sort(key=lambda b: HIER[b[1]][0])
    fig, ax = plt.subplots(figsize=(7.2, 4.0))
    vals = [HIER[i][0] for _, i in blocks]
    ax.barh([n for n, _ in blocks], vals, color="#1f4e79")
    for y, v in enumerate(vals):
        ax.text(v + 80, y, vn(v), va="center", fontsize=9)
    ax.set_xlabel("logic cell (LE)")
    ax.set_xlim(0, 9800)
    ax.spines[["top", "right"]].set_visible(False)
    out["le"] = CHARTS / "tai_nguyen.png"
    fig.tight_layout()
    fig.savefig(out["le"], dpi=200)
    plt.close(fig)
    return out


# --------------------------------------------------------------------------------------------- khung docx
def shade(cell, fill: str):
    tcpr = cell._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), fill)
    tcpr.append(shd)


def field(run, instr: str):
    for tag, attr in (("w:fldChar", "begin"), ("w:instrText", instr), ("w:fldChar", "separate"), ("w:t", "1"),
                      ("w:fldChar", "end")):
        e = OxmlElement(tag)
        if tag == "w:fldChar":
            e.set(qn("w:fldCharType"), attr)
        else:
            e.text = attr
        run._r.append(e)


class Report:
    def __init__(self, pages: dict[str, int]):
        self.pages = pages
        self.d = Document()
        self.headings: list[tuple[int, str]] = []
        self.figs: list[str] = []
        self.tabs: list[str] = []
        self.chapter = 0
        self.nfig = self.ntab = 0
        self.setup()

    def setup(self):
        zoom = self.d.settings.element.find(qn("w:zoom"))
        if zoom is not None:
            zoom.set(qn("w:percent"), "100")
        s = self.d.sections[0]
        s.page_width, s.page_height = Cm(21), Cm(29.7)
        s.left_margin, s.right_margin = Cm(3), Cm(2)
        s.top_margin, s.bottom_margin = Cm(2), Cm(2)
        s.different_first_page_header_footer = True
        p = s.footer.paragraphs[0]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        field(p.add_run(), "PAGE")
        st = self.d.styles
        normal = st["Normal"]
        normal.font.name, normal.font.size = FONT, Pt(13)
        normal.element.rPr.rFonts.set(qn("w:eastAsia"), FONT)
        pf = normal.paragraph_format
        pf.line_spacing, pf.space_after, pf.space_before = 1.3, Pt(4), Pt(0)
        for name, size, before, after in (("Heading 1", 16, 0, 14), ("Heading 2", 14, 12, 6), ("Heading 3", 13, 8, 4)):
            h = st[name]
            h.font.name, h.font.size, h.font.bold = FONT, Pt(size), True
            h.font.italic = False
            h.font.color.rgb = RGBColor(0, 0, 0) if name != "Heading 3" else RGBColor.from_string(BLUE)
            rf = h.element.get_or_add_rPr().get_or_add_rFonts()
            for a in ("w:ascii", "w:hAnsi", "w:cs", "w:eastAsia"):
                rf.set(qn(a), FONT)
            for a in ("w:asciiTheme", "w:hAnsiTheme", "w:cstheme", "w:eastAsiaTheme"):
                rf.attrib.pop(qn(a), None)
            h.paragraph_format.space_before, h.paragraph_format.space_after = Pt(before), Pt(after)
            h.paragraph_format.keep_with_next = True

    # --- đoạn văn
    def para(self, text="", align=WD_ALIGN_PARAGRAPH.JUSTIFY, size=None, bold=False, italic=False, indent=True,
             after=None, before=None, keep=False):
        p = self.d.add_paragraph()
        p.alignment = align
        if indent and align == WD_ALIGN_PARAGRAPH.JUSTIFY:
            p.paragraph_format.first_line_indent = Cm(1)
        if after is not None:
            p.paragraph_format.space_after = Pt(after)
        if before is not None:
            p.paragraph_format.space_before = Pt(before)
        if keep:
            p.paragraph_format.keep_with_next = True
        self.rich(p, text, size=size, bold=bold, italic=italic)
        return p

    def rich(self, p, text, size=None, bold=False, italic=False, color=None):
        """**đậm** và `mã`."""
        for part in re.split(r"(\*\*[^*]+\*\*|`[^`]+`)", text):
            if not part:
                continue
            b, mono = bold, False
            if part.startswith("**"):
                part, b = part[2:-2], True
            elif part.startswith("`"):
                part, mono = part[1:-1], True
            r = p.add_run(part)
            r.bold, r.italic = b, italic
            if size:
                r.font.size = Pt(size)
            if mono:
                r.font.name = MONO
                r.font.size = Pt((size or 13) - 1.5)
            if color:
                r.font.color.rgb = RGBColor.from_string(color)

    def bullets(self, items, style="List Bullet"):
        for it in items:
            p = self.d.add_paragraph(style=style)
            p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
            self.rich(p, it)

    def page_break(self):
        self.d.add_paragraph().add_run().add_break(WD_BREAK.PAGE)

    def chapter_head(self, title):
        self.chapter += 1
        self.nfig = self.ntab = 0
        text = f"CHƯƠNG {self.chapter}. {title}"
        h = self.d.add_heading(text, 1)
        h.alignment = WD_ALIGN_PARAGRAPH.CENTER
        h.paragraph_format.page_break_before = True
        self.headings.append((1, text))

    def front_head(self, title, toc=True):
        h = self.d.add_heading(title, 1)
        h.alignment = WD_ALIGN_PARAGRAPH.CENTER
        h.paragraph_format.page_break_before = True
        if toc:
            self.headings.append((1, title))

    def h2(self, text):
        self.d.add_heading(text, 2)
        self.headings.append((2, text))

    def h3(self, text):
        self.d.add_heading(text, 3)
        self.headings.append((3, text))

    def figure(self, path: Path, caption: str, width=TEXT_CM):
        p = self.d.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.keep_with_next = True
        p.paragraph_format.line_spacing = 1.0
        p.add_run().add_picture(str(path), width=Cm(width))
        self.nfig += 1
        cap = f"Hình {self.chapter}.{self.nfig}. {caption}"
        self.para(cap, WD_ALIGN_PARAGRAPH.CENTER, size=12, italic=True, after=10)
        self.figs.append(cap)

    def table(self, caption, header, rows, widths, size=11.5, first_bold=False):
        self.ntab += 1
        cap = f"Bảng {self.chapter}.{self.ntab}. {caption}"
        self.para(cap, WD_ALIGN_PARAGRAPH.CENTER, size=12, italic=True, keep=True)
        self.tabs.append(cap)
        self.grid(header, rows, widths, size, first_bold)
        self.para("", after=2)

    def grid(self, header, rows, widths, size=11.5, first_bold=False):
        t = self.d.add_table(rows=1, cols=len(header))
        t.style = "Table Grid"
        t.alignment = WD_TABLE_ALIGNMENT.CENTER
        t.autofit = False
        for i, row in enumerate([header] + rows):
            cells = t.rows[0].cells if i == 0 else t.add_row().cells
            trpr = t.rows[i]._tr.get_or_add_trPr()
            trpr.append(OxmlElement("w:cantSplit"))
            if i == 0:
                trpr.append(OxmlElement("w:tblHeader"))
            for j, (cell, val) in enumerate(zip(cells, row)):
                cell.width = Cm(widths[j])
                p = cell.paragraphs[0]
                p.paragraph_format.line_spacing, p.paragraph_format.space_after = 1.1, Pt(2)
                if i == 0:
                    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
                    p.paragraph_format.keep_with_next = True
                    shade(cell, BLUE)
                    self.rich(p, val, size=size, bold=True, color="FFFFFF")
                else:
                    if len(rows) <= 8 and i < len(rows):
                        p.paragraph_format.keep_with_next = True
                    self.rich(p, val, size=size, bold=first_bold and j == 0)
        for j, col in enumerate(t._tbl.tblGrid.findall(qn("w:gridCol"))):
            col.set(qn("w:w"), str(int(widths[j] * 567)))

    def code(self, text: str, size=10):
        t = self.d.add_table(rows=1, cols=1)
        t.style = "Table Grid"
        t.alignment = WD_TABLE_ALIGNMENT.CENTER
        t.rows[0]._tr.get_or_add_trPr().append(OxmlElement("w:cantSplit"))
        cell = t.rows[0].cells[0]
        cell.width = Cm(TEXT_CM)
        shade(cell, "F2F2F2")
        for i, line in enumerate(text.strip("\n").split("\n")):
            p = cell.paragraphs[0] if i == 0 else cell.add_paragraph()
            p.paragraph_format.line_spacing, p.paragraph_format.space_after = 1.1, Pt(0)
            if i == 0:
                p.paragraph_format.space_before = Pt(3)
            r = p.add_run(line)
            r.font.name, r.font.size = MONO, Pt(size)
        self.para("", after=2)

    def toc_line(self, text, level, key):
        p = self.d.add_paragraph()
        pf = p.paragraph_format
        pf.space_after, pf.line_spacing = Pt(1), 1.15
        pf.left_indent = Cm(0.6 * (level - 1))
        pf.tab_stops.add_tab_stop(Cm(TEXT_CM - 0.05), WD_TAB_ALIGNMENT.RIGHT, WD_TAB_LEADER.DOTS)
        r = p.add_run(f"{text}\t{self.pages.get(key, '')}")
        r.font.size = Pt(12 if level > 1 else 13)
        r.bold = level == 1


# --------------------------------------------------------------------------------------------- nội dung
def cover(b: Report):
    c = WD_ALIGN_PARAGRAPH.CENTER
    for t in ("ĐẠI HỌC QUỐC GIA THÀNH PHỐ HỒ CHÍ MINH", "TRƯỜNG ĐẠI HỌC CÔNG NGHỆ THÔNG TIN",
              "KHOA KỸ THUẬT MÁY TÍNH"):
        b.para(t, c, bold=True, after=0)
    p = b.d.add_paragraph()
    p.alignment = c
    p.paragraph_format.space_before = Pt(20)
    p.add_run().add_picture(str(HERE / "data/logo_uit.png"), width=Cm(3.8))
    b.para("BÁO CÁO KHÓA LUẬN TỐT NGHIỆP", c, size=18, bold=True, before=24, after=18)
    b.para("Đề tài: THIẾT KẾ SOC RISC-V TÍCH HỢP BỘ TĂNG TỐC SHA-256 VÀ DMA TRÊN FPGA DE0-NANO "
           "ĐỂ BĂM ẢNH VÀ VĂN BẢN", c, size=16, bold=True, after=20)
    b.para("GVHD: TS. TRẦN QUANG NGUYÊN", c, bold=True, after=28)
    b.para("Nhóm sinh viên thực hiện:", indent=False)
    for name, mssv in (("1. Đinh Khánh Đăng", "23520224"), ("2. Phạm Chí Đạt", "23520265")):
        p = b.para(f"{name}\tMSSV: {mssv}", indent=False, align=WD_ALIGN_PARAGRAPH.LEFT)
        p.paragraph_format.tab_stops.add_tab_stop(Cm(8))
    b.para("Mã nguồn, firmware, kết quả đo và tài liệu của đề tài được lưu tại GitHub:", c, before=24, after=0)
    b.para("https://github.com/DinhKhanhDang27/kltn_final1", c, italic=True)
    b.para("Tp. Hồ Chí Minh, 12/2026", c, before=36)


def front(b: Report):
    b.front_head("NHẬN XÉT CỦA GIÁO VIÊN HƯỚNG DẪN", toc=False)
    for _ in range(18):
        b.para("." * 125, WD_ALIGN_PARAGRAPH.LEFT, size=12, after=2)
    b.para("…….., ngày …… tháng …… năm 20……", WD_ALIGN_PARAGRAPH.RIGHT, before=12)
    b.para("Người nhận xét\n(Ký tên và ghi rõ họ tên)", WD_ALIGN_PARAGRAPH.RIGHT)

    b.front_head("BẢNG PHÂN CÔNG, ĐÁNH GIÁ THÀNH VIÊN", toc=False)
    b.grid(["Họ và tên", "MSSV", "Phân công", "Đánh giá"],
           [["Đinh Khánh Đăng", "23520224", "(nhóm điền)\n\n\n\n\n", ""],
            ["Phạm Chí Đạt", "23520265", "(nhóm điền)\n\n\n\n\n", ""]], [3.4, 2.4, 8.2, 2.0])

    img_x = cyc(IMG, "c") / cyc(IMG, "dma")
    b.front_head("TÓM TẮT")
    b.para("Đề tài xây dựng một hệ thống trên chip (SoC) gồm vi xử lý RISC-V Ibex, bus AXI4, bộ tăng tốc SHA-256 "
           "và bộ truy cập bộ nhớ trực tiếp (DMA), chạy trên bo mạch Terasic DE0-Nano. Ảnh và văn bản được gửi từ "
           "máy tính xuống SoC qua cáp USB-Blaster (JTAG), được băm trên bo mạch, và giá trị băm được so với giá trị "
           "máy tính tính bằng thư viện chuẩn.")
    b.para("Cùng một dữ liệu được băm theo bốn cách: phần mềm C, phần mềm assembly RISC-V, bộ tăng tốc do CPU nạp "
           f"dữ liệu và bộ tăng tốc qua DMA. Cả bốn cho cùng một giá trị băm trong mọi trường hợp đã đo. Với ảnh "
           f"mẫu {vn(int(IMG['byte']))} byte ở xung nhịp 40 MHz, DMA cần {vn(cyc(IMG, 'dma'))} chu kỳ, nhanh hơn "
           f"phần mềm C {vn(img_x)} lần và nhanh hơn phần mềm assembly "
           f"{vn(cyc(IMG, 'asm') / cyc(IMG, 'dma'))} lần.")
    b.para(f"Toàn bộ SoC dùng {vn(int(SOC['le']))}/22 320 phần tử logic của EP4CE22F17C6 và đạt Fmax "
           f"{vn(float(SOC['fmax_clk_sys_slow85c_mhz']), 1)} MHz. Báo cáo cũng nêu định hướng physical design (SKY130) và "
           "kiểm chứng UVM cho giai đoạn tiếp theo. Phần kiểm chứng (verification) chưa nằm trong phạm vi báo cáo "
           "này.")


def lists(b: Report, headings, figs, tabs):
    b.front_head("MỤC LỤC", toc=False)
    for level, text in headings:
        if level <= 2:
            b.toc_line(text, level, text)
    for title, items in (("DANH MỤC HÌNH ẢNH", figs), ("DANH MỤC BẢNG", tabs)):
        b.front_head(title, toc=False)
        for t in items:
            b.toc_line(t, 2, t)
    b.front_head("DANH MỤC TỪ VIẾT TẮT", toc=False)
    b.grid(["Từ viết tắt", "Ý nghĩa"], [
        ["AXI4, AXI4-Stream", "Advanced eXtensible Interface (chuẩn bus AMBA của Arm)"],
        ["APB", "Advanced Peripheral Bus"], ["DMA", "Direct Memory Access, truy cập bộ nhớ trực tiếp"],
        ["DMI, DTM", "Debug Module Interface, Debug Transport Module (RISC-V Debug)"],
        ["FPGA, LE, M9K", "Field-Programmable Gate Array; phần tử logic; khối RAM 9 Kbit"],
        ["HMAC", "Hash-based Message Authentication Code"], ["JTAG", "Joint Test Action Group (IEEE 1149.1)"],
        ["PD", "Physical Design"], ["SoC, IP", "System on Chip; khối thiết kế tái sử dụng"],
        ["STA, SDC", "Static Timing Analysis; tệp ràng buộc timing"],
        ["UVM", "Universal Verification Methodology"]], [4.5, 11.5])


def ch1(b: Report):
    b.chapter_head("TỔNG QUAN VỀ ĐỀ TÀI")
    b.h2("1.1. Đặt vấn đề")
    b.para("SHA-256 là hàm băm được dùng rộng rãi để kiểm tra tính toàn vẹn dữ liệu và làm nền cho chữ ký số. Khi "
           "chạy hoàn toàn bằng phần mềm trên vi xử lý nhúng nhỏ, thuật toán tốn nhiều chu kỳ: mỗi khối 64 byte phải "
           "qua 64 vòng tính với nhiều phép xoay bit và cộng 32 bit, trong khi CPU không làm được việc khác.")
    b.para("Cách giải quyết là đồng thiết kế phần cứng và phần mềm: đưa phần nén của SHA-256 xuống một bộ tăng tốc "
           "phần cứng, để CPU chỉ cấu hình và đọc kết quả. Tuy nhiên, nếu CPU vẫn phải tự chuyển từng word dữ liệu vào "
           "bộ tăng tốc thì việc chuyển dữ liệu trở thành nút thắt. Vì vậy đề tài bổ sung DMA để đọc dữ liệu từ bộ "
           "nhớ và đẩy thẳng vào bộ băm, và đo để trả lời câu hỏi: mỗi bước cải tiến mang lại bao nhiêu.")
    b.h2("1.2. Mục tiêu và phạm vi")
    b.bullets([
        "Thiết kế SoC RISC-V có bộ tăng tốc SHA-256 và DMA, chạy trên FPGA DE0-Nano.",
        "Băm **ảnh và văn bản** (tệp bất kỳ) gửi từ máy tính; giá trị băm phải trùng với thư viện chuẩn.",
        "So sánh bốn cách băm trên cùng phần cứng và cùng dữ liệu: C, assembly, CPU nạp, DMA.",
        "Định hướng physical design và kiểm chứng UVM ở mức IP và SoC cho giai đoạn tiếp theo.",
    ])
    b.para("**Ngoài phạm vi:** xử lý luồng video, Ethernet, hiển thị VGA; phần kiểm chứng UVM (chưa thực hiện nên "
           "không trình bày kết quả verification); physical design (mới ở mức kế hoạch).")
    b.h2("1.3. Cơ sở lý thuyết SHA-256")
    b.para("SHA-256 (FIPS 180-4) nhận dữ liệu độ dài bất kỳ và cho ra giá trị băm 256 bit. Thuật toán có tính tất "
           "định, một chiều và hiệu ứng thác lũ: đổi một bit đầu vào làm giá trị băm khác hẳn. Quá trình gồm hai "
           "giai đoạn:")
    b.bullets([
        "**Đệm (padding):** thêm bit 1, các bit 0 và 64 bit độ dài sao cho tổng độ dài là bội của 512 bit.",
        "**Nén:** mỗi khối 512 bit mở rộng thành 64 word (message schedule), rồi 64 vòng cập nhật tám biến a…h bằng "
        "các hàm Ch, Maj, Σ0, Σ1; kết quả cộng vào trạng thái và làm đầu vào cho khối kế tiếp.",
    ])
    b.h2("1.4. RISC-V và lõi Ibex")
    b.para("RISC-V là kiến trúc tập lệnh mở. Đề tài dùng lõi **Ibex** của lowRISC (mã nguồn mở, giấy phép Apache 2.0) "
           "ở cấu hình `small`: RV32IMC, pipeline hai tầng, chế độ Machine, có hệ thống ngắt. Ibex dùng giao tiếp OBI, "
           "được chuyển sang AXI4 bằng cầu `obi_axi_bridge` do nhóm viết.")
    b.h2("1.5. Bus AXI4 và DMA")
    b.para("AXI4 tách kênh địa chỉ, dữ liệu và phản hồi, hỗ trợ burst (nhiều word cho một địa chỉ). AXI4-Stream là "
           "kênh dữ liệu một chiều không có địa chỉ. DMA trong đề tài là một master đọc bộ nhớ theo burst qua AXI4 và "
           "đẩy dữ liệu ra AXI4-Stream vào bộ băm, không cần CPU can thiệp từng word.")
    b.h2("1.6. Thiết bị và công cụ")
    b.table("Thiết bị và công cụ sử dụng", ["Thành phần", "Chi tiết"], [
        ["Bo mạch", "Terasic DE0-Nano, FPGA Cyclone IV E EP4CE22F17C6 (22 320 LE, 66 khối M9K), thạch anh 50 MHz"],
        ["Kết nối PC", "USB-Blaster tích hợp trên bo (cáp mini-USB)"],
        ["Tổng hợp, nạp", f"Quartus Prime Lite {SOC['quartus']}"],
        ["Mô phỏng khi phát triển", "Verilator 5.054, Icarus Verilog 13.0, cocotb 2.1.0"],
        ["Firmware", "riscv-none-elf-gcc (xPack) 15.2.0"],
        ["Công cụ PC", "Python 3.12: `jtag_tool.py` (nạp chương trình, đọc ghi bus, băm tệp)"],
    ], [4.0, 12.0])
    b.h2("1.7. So với đồ án SoC DE0-Nano trước")
    b.para("Đề tài tiếp nối đồ án môn Thiết kế hệ thống SoC của nhóm. Bảng dưới nêu khác biệt về kiến trúc; số liệu "
           "hiệu năng của hai đồ án không so trực tiếp vì khác điều kiện đo.")
    b.table("Khác biệt so với đồ án trước", ["Nội dung", "Đồ án trước", "Khóa luận này"], [
        ["Vi xử lý", "Lõi RISC-V tự viết", "Ibex RV32IMC (mã nguồn mở, có ngắt)"],
        ["Bus", "Avalon-MM, Platform Designer", "AXI4 crossbar và APB, RTL tự viết, không phụ thuộc công cụ hãng"],
        ["Bộ băm", "Từng khối 512 bit; firmware tự đệm", "Nhận luồng byte, phần cứng tự đệm; thêm HMAC"],
        ["Chuyển dữ liệu", "CPU ghi từng word", "CPU ghi hoặc DMA"],
        ["Kết nối PC", "JTAG UART, JTAG Master của Altera", "Cầu JTAG → AXI tự viết và công cụ PC"],
        ["Hướng tiếp", "FPGA", "FPGA, sau đó ASIC (physical design) và UVM"],
    ], [3.2, 5.4, 7.4])


def ch2(b: Report):
    b.chapter_head("THIẾT KẾ HỆ THỐNG")
    b.h2("2.1. Kiến trúc tổng quan")
    b.para("SoC gồm một lõi dùng chung `top_fpga` (không chứa thành phần riêng của hãng FPGA) và một lớp mỏng theo bo "
           "mạch `chip_de0nano` (PLL 50 → 40 MHz, đồng bộ reset, ánh xạ chân, khối `sld_virtual_jtag`). Hình 2.1 là "
           "đường dữ liệu khi băm một tệp: PC ghi tệp vào SRAM qua JTAG, sau đó dữ liệu vào bộ băm bằng CPU hoặc DMA.")
    b.figure(HERE / "kltn_tong_quan.png", "Đường dữ liệu từ PC tới bộ tăng tốc SHA-256", 10.5)
    b.figure(ROOT / "docs/ip/chip_de0nano/chip_de0nano_block.png", "Lớp bo mạch chip_de0nano")
    b.h2("2.2. Bus và bản đồ địa chỉ")
    b.para("Mạng AXI4 (crossbar 4 master × 5 slave, phân xử round-robin) nối CPU, DMA và cầu JTAG với bộ nhớ. Ngoại "
           "vi nằm trên mạng APB sau một cầu AXI → APB. Địa chỉ không thuộc slave nào trả lỗi `DECERR` thay vì treo bus.")
    b.figure(ROOT / "docs/ip/top_fpga/top_fpga_bus.png", "Mạng AXI4 của SoC")
    b.table("Bản đồ địa chỉ", ["Địa chỉ", "Khối", "Ghi chú"], [
        ["`0x0000_0000`", "BootROM 16 KB", "Bootloader"], ["`0x1000_0000`", "SRAM 16 KB", "Chương trình và dữ liệu"],
        ["`0x4000_0000`", "UART", "115 200 baud"], ["`0x4000_1000`", "GPIO", "LED, công tắc"],
        ["`0x4000_2000`", "TIMER", "Hai timer và watchdog"], ["`0x4000_6000`", "SYSCTRL", "ID, reset, giữ CPU"],
        ["`0x4000_7000`", "Cụm SHA-256", "Thanh ghi, đường CPU nạp"], ["`0x4000_8000`", "INTMAP", "Gom ngắt"],
        ["`0x5001_0000`", "DMA", "Thanh ghi điều khiển"], ["`0x8000_0000`", "Dự trữ SDRAM", "Hiện trả `SLVERR`"],
    ], [3.8, 4.8, 7.4])
    b.figure(ROOT / "docs/ip/top_fpga/top_fpga_apb.png", "Mạng APB và các slot ngoại vi")
    b.figure(ROOT / "docs/ip/top_fpga/top_fpga_irq_rst.png", "Ngắt và reset của SoC")

    b.h2("2.3. Các khối chức năng")
    b.h3("2.3.1. Vi xử lý và bộ nhớ")
    b.para("Ibex được bọc trong `ibex_wrapper`, có hai cổng AXI4 riêng cho lệnh và dữ liệu. BootROM và SRAM dùng cùng "
           "IP `axi_mem`, được Quartus suy ra thành khối M9K. Bootloader trong ROM quyết định nguồn chương trình: ảnh "
           "nạp qua JTAG, qua UART, hoặc ứng dụng nhúng trong ROM.")
    b.figure(ROOT / "docs/ip/ibex_wrapper/ibex_wrapper_block.png", "Khối ibex_wrapper", 14)
    b.h3("2.3.2. Lõi SHA-256 (sha256)")
    b.para("Lõi nhận thông điệp dạng luồng byte 32 bit, **tự đệm theo FIPS 180-4**, nén mỗi vòng một chu kỳ và trả "
           "giá trị băm 256 bit. Nhờ bộ đệm kép, khi dữ liệu vào liên tục mỗi khối 64 byte chỉ tốn 65 chu kỳ. Lõi gồm "
           "`sha256_padder` (đệm), `sha256_core` (64 vòng nén) và `sha256_engine` (ghép và giao tiếp).")
    b.figure(ROOT / "docs/ip/sha256/sha256_engine_block.png", "Khối sha256_engine", 9.5)
    b.h3("2.3.3. Cụm SHA-256 (sha256_cluster)")
    b.para("Cụm bọc quanh lõi băm: nhận dữ liệu từ **hai nguồn** (AXI4-Stream của DMA hoặc thanh ghi do CPU ghi), xếp "
           "kết quả vào FIFO để CPU đọc qua APB, và hỗ trợ HMAC với khóa lưu trong phần cứng. Trên DE0-Nano cụm được "
           "cấu hình một lõi (`NumCores = 1`) để vừa tài nguyên.")
    b.figure(ROOT / "docs/ip/sha256_cluster/sha256_cluster_block.png", "Khối sha256_cluster", 11)
    b.h3("2.3.4. DMA")
    b.para("DMA một kênh đọc từ bộ nhớ ra luồng (MEM2STREAM). Firmware ghi địa chỉ nguồn, độ dài, thông tin kèm theo "
           "(`tuser`) rồi ghi `START`. DMA đọc theo burst tối đa 16 word, không vượt biên 4 KB, đảo byte cho đúng thứ "
           "tự của SHA-256, đánh dấu word cuối bằng `tkeep` và `tlast`. Một lần khởi động tương ứng một thông điệp trọn "
           "vẹn.")
    b.figure(ROOT / "docs/ip/dma/dma_block.png", "Khối DMA")
    b.h3("2.3.5. Cầu JTAG → AXI")
    b.para("DE0-Nano không có cổng UART, nên đề tài dùng chính cáp USB-Blaster: `sld_virtual_jtag` nối TAP của FPGA "
           "vào `sysdbg_dtm` (chuyển miền clock TCK sang clock hệ thống) và `dmi_axi` (master AXI4 theo tập con System "
           "Bus Access của đặc tả RISC-V Debug 0.13.2). Qua đó PC đọc ghi mọi địa chỉ trên bus, nạp chương trình và "
           "gửi dữ liệu cần băm.")
    b.figure(ROOT / "docs/ip/dmi_axi/dmi_axi_block.png", "Khối dmi_axi", 14)

    b.h2("2.4. Nguồn gốc các khối IP")
    b.table("Khối tự thiết kế và khối dùng lại", ["Khối", "Nguồn", "Vai trò"], [
        ["`sha256`, `sha256_cluster`", "Nhóm thiết kế", "Bộ tăng tốc"], ["`dma`", "Nhóm thiết kế", "Chuyển dữ liệu"],
        ["`axi_xbar`, `axi_apb_bridge`, `axi_mem`, `obi_axi_bridge`", "Nhóm thiết kế", "Bus và bộ nhớ"],
        ["`sysdbg`, `dmi_axi`", "Nhóm thiết kế", "Cầu JTAG"],
        ["`uart`, `gpio`, `timer`, `sysctrl`, `intmap`", "Nhóm thiết kế", "Ngoại vi"],
        ["Ibex", "lowRISC, Apache 2.0", "Vi xử lý"],
        ["`sld_virtual_jtag`, `altpll`", "Primitive của Intel", "Chỉ ở lớp bo mạch"],
    ], [7.0, 4.5, 4.5])

    b.h2("2.5. Phần mềm")
    b.h3("2.5.1. Ứng dụng băm trên bo mạch")
    b.para("Ứng dụng `fw/apps/hash` chạy từ SRAM. PC và ứng dụng trao đổi qua một vùng nhớ chung (`hashbox`): PC ghi "
           "khối dữ liệu, độ dài, cờ khối cuối rồi tăng số thứ tự; ứng dụng băm theo cả bốn cách, đếm chu kỳ bằng "
           "thanh ghi `mcycle` và trả kết quả. Bộ đệm dữ liệu dài 10 KB; tệp lớn hơn được gửi nhiều khối.")
    b.h3("2.5.2. Trình tự dùng DMA")
    b.code("""
CTRL của cụm  = SOFT_RST, rồi EN            // nguồn AXI4-Stream
DMA_SRC_ADDR  = địa chỉ dữ liệu trong SRAM
DMA_LEN       = số byte
DMA_TUSER_LO/HI = 0                         // chế độ FILE, không HMAC
DMA_CTRL      = START
chờ cụm có kết quả; đọc RES_META, RES_DIGEST0..7
kiểm DMA_STATUS.err = 0 và DMA_BYTES_DONE = số byte
""")
    b.h3("2.5.3. Hàm nén viết bằng assembly")
    b.para("Bản assembly (`sha256_compress.S`, RV32IMC) chỉ thay hàm nén; phần đệm dùng chung với bản C. Lịch thông "
           "điệp được tính trước vào 256 byte trên ngăn xếp; 64 vòng trải theo nhóm 8 để tám biến a…h chỉ đổi vai giữa "
           "các thanh ghi `s0`–`s7`, không phải chép. RV32IMC không có lệnh xoay bit nên mỗi phép xoay gồm hai lệnh "
           "dịch và hai lệnh XOR. Trích macro một vòng:")
    b.code("""
.macro XROTR rd, rs, n          /* rd ^= rotr(rs, n) */
  srli t2, \\rs, \\n
  xor  \\rd, \\rd, t2
  slli t2, \\rs, 32 - \\n
  xor  \\rd, \\rd, t2
.endm
/* Ch(e,f,g) = ((f ^ g) & e) ^ g */
  xor  t0, \\f, \\g
  and  t0, t0, \\e
  xor  t0, t0, \\g
  add  \\h, \\h, t0
""")
    b.h3("2.5.4. Công cụ trên PC")
    b.para("`jtag_tool.py` điều khiển `quartus_stp` để quét Virtual JTAG. Lệnh `hash <tệp>` nạp ứng dụng băm, gửi tệp, "
           "đọc bốn giá trị băm và số chu kỳ, rồi so với `hashlib.sha256` của Python.")


def ch3(b: Report, ch):
    b.chapter_head("THỰC NGHIỆM TRÊN FPGA VÀ ĐÁNH GIÁ")
    b.h2("3.1. Quy trình triển khai")
    b.code("""
source env.sh
bash fpga/de0-nano/synth_soc/run.sh soc_40_dev          # tổng hợp
quartus_pgm -c USB-Blaster -m jtag -o "p;fpga/de0-nano/synth_soc/out_soc_40_dev/soc_40_dev.sof"
make -C fw OUT=$PWD/build/fw_40000000hz SYS_CLK_HZ=40000000
python3 sw/pc_app/jtag_tool.py hash <tệp>
""")
    b.h2("3.2. Tài nguyên và timing")
    b.table("Tài nguyên của toàn SoC trên EP4CE22F17C6", ["Tài nguyên", "Đã dùng", "Có sẵn", "Tỉ lệ"], [
        ["Phần tử logic (LE)", vn(int(SOC["le"])), "22 320", f"{vn(int(SOC['le']) / 223.2)} %"],
        ["Flip-flop", vn(int(SOC["registers"])), "22 320", f"{vn(int(SOC['registers']) / 223.2)} %"],
        ["Bit bộ nhớ", vn(int(SOC["memory_bits"])), "608 256", f"{vn(int(SOC['memory_bits']) / 6082.56)} %"],
        ["Khối M9K", SOC["m9k"], "66", f"{vn(int(SOC['m9k']) / 0.66)} %"],
        ["Nhân 9 bit", "2", "132", "2 %"],
    ], [5.5, 3.8, 3.8, 2.9])
    b.figure(ch["le"], "Phần tử logic theo khối (kết quả fitter)", 14)
    b.table("Timing (mô hình Slow 1200 mV 85 °C)", ["Đại lượng", "Giá trị"], [
        ["Xung nhịp hệ thống", "40 MHz"], ["Fmax đạt được", f"{vn(float(SOC['fmax_clk_sys_slow85c_mhz']), 2)} MHz"],
        ["Slack setup", f"+{vn(float(SOC['setup_slack_slow85c_ns']), 3)} ns"],
    ], [8.0, 8.0])
    b.para("Bộ tăng tốc là khối lớn nhất. FPGA đã dùng gần hết phần tử logic nên muốn thêm khối (ví dụ bộ điều khiển "
           "SDRAM) phải giải phóng tài nguyên trước.")

    b.h2("3.3. Phương pháp đo")
    b.bullets([
        "Bốn cách chạy trong cùng một chương trình, trên cùng vùng dữ liệu trong SRAM, ở 40 MHz; đếm bằng `mcycle`.",
        "**C** và **assembly:** gồm đệm và nén, `-O2`.",
        "**CPU nạp:** CPU ghi từng word vào thanh ghi của cụm và chờ kết quả.",
        "**DMA:** gồm cấu hình DMA, chuyển dữ liệu và chờ kết quả.",
        "Thời gian truyền tệp từ PC qua JTAG **không** tính.",
        "Kết quả đúng khi giá trị băm trùng `hashlib.sha256` trên PC.",
    ])
    b.h2("3.4. Kết quả băm văn bản và ảnh")
    b.figure(HERE / "data/anh_mau.png", f"Ảnh mẫu dùng để băm ({vn(int(IMG['byte']))} byte, PNG)", 9)
    rows = []
    for name, label in (("abc.txt", "Chuỗi “abc”"), ("van_ban_mau.txt", "Văn bản tiếng Việt"),
                        ("README.md", "README.md"), ("naming_and_coding.md", "Tài liệu quy tắc"),
                        ("anh_mau.png", "Ảnh PNG")):
        r = ROW[name]
        rows.append([label, vn(int(r["byte"]))] + [vn(cyc(r, k)) if cyc(r, k) else "–" for k, _ in KEYS])
    b.table("Số chu kỳ băm văn bản và ảnh", ["Dữ liệu", "Byte", "C", "Assembly", "CPU nạp", "DMA"], rows,
            [4.2, 1.9, 2.6, 2.6, 2.4, 2.3], size=11)
    b.para("Mọi giá trị băm ở bảng trên trùng với PC. Tệp lớn hơn bộ đệm 10 KB (tài liệu quy tắc) không đo DMA vì một "
           "lần khởi động DMA là một thông điệp trọn vẹn.")
    b.table("Giá trị băm đo được", ["Dữ liệu", "SHA-256"], [
        [label, f"`{ROW[n]['sha256']}`"] for n, label in
        (("abc.txt", "“abc”"), ("van_ban_mau.txt", "Văn bản"), ("anh_mau.png", "Ảnh PNG"))], [2.6, 13.4], size=10.5)
    b.para("Giá trị băm của “abc” trùng ví dụ chuẩn trong tài liệu của NIST (`ba7816bf…f20015ad`). Đảo một bit của ảnh "
           "làm giá trị băm khác hoàn toàn, và bo mạch lẫn PC đều cho giá trị mới giống nhau "
           "(`results/board/de0nano_hash_png_2026-12-22.txt`).")

    b.h2("3.5. So sánh bốn cách")
    n = int(IMG["byte"])
    b.table(f"So sánh trên ảnh {vn(n)} byte ở 40 MHz",
            ["Cách băm", "Chu kỳ", "Thời gian", "Chu kỳ/byte", "Thông lượng", "So với C"],
            [[name, vn(cyc(IMG, k)), f"{vn(cyc(IMG, k) / CLK * 1e3, 2)} ms", vn(cyc(IMG, k) / n, 1),
              f"{vn(n / (cyc(IMG, k) / CLK) / 1e6, 2)} MB/s", f"{vn(cyc(IMG, 'c') / cyc(IMG, k), 1)}×"]
             for k, name in KEYS], [4.3, 2.4, 2.4, 2.2, 2.7, 2.0], size=11)
    b.figure(ch["cpb"], "Chu kỳ trên byte của bốn cách băm (ảnh mẫu)", 14)
    b.para(f"**Assembly so với C:** nhanh hơn {vn(cyc(IMG, 'c') / cyc(IMG, 'asm'), 2)} lần. Trình biên dịch ở `-O2` đã "
           "tạo mã khá tốt, phần lợi của viết tay đến từ việc giữ trạng thái trong thanh ghi.")
    b.para(f"**CPU nạp so với phần mềm:** nhanh hơn C {vn(cyc(IMG, 'c') / cyc(IMG, 'cpu'), 1)} lần. Lõi phần cứng chỉ "
           "cần khoảng 1 chu kỳ/byte, phần còn lại là thời gian CPU đọc SRAM, ghi thanh ghi và kiểm tra FIFO cho từng "
           "word.")
    b.para(f"**DMA:** nhanh hơn CPU nạp {vn(cyc(IMG, 'cpu') / cyc(IMG, 'dma'), 1)} lần và hơn C "
           f"{vn(cyc(IMG, 'c') / cyc(IMG, 'dma'))} lần, đạt gần tốc độ của lõi băm (65 chu kỳ cho 64 byte). Đây là kết "
           "quả quan trọng nhất: bộ tăng tốc chỉ phát huy khi đường dữ liệu đủ nhanh.")

    b.h2("3.6. Ảnh hưởng của kích thước dữ liệu")
    sweep = sorted((r for r in HASH if r["loai"] == "quet"), key=lambda r: int(r["byte"]))
    b.table("Số chu kỳ theo kích thước (dữ liệu ngẫu nhiên)",
            ["Byte", "C", "Assembly", "CPU nạp", "DMA", "C / DMA"],
            [[vn(int(r["byte"]))] + [vn(cyc(r, k)) for k, _ in KEYS] + [f"{vn(cyc(r, 'c') / cyc(r, 'dma'))}×"]
             for r in sweep], [2.4, 2.9, 2.9, 2.6, 2.4, 2.4], size=11)
    b.figure(ch["sweep"], "Thời gian băm theo kích thước dữ liệu", 15)
    r0 = sweep[0]
    b.para(f"Với dữ liệu nhỏ, chi phí cố định (cấu hình, đệm, đọc kết quả) chiếm phần lớn nên DMA chỉ hơn CPU nạp "
           f"{vn(cyc(r0, 'cpu') / cyc(r0, 'dma'), 1)} lần ở {r0['byte']} byte. Kích thước càng tăng, lợi ích của DMA "
           "càng rõ và tiến tới giới hạn của lõi băm.")

    b.h2("3.7. Kết quả trên màn hình")
    log = (ROOT / "results/board/de0nano_hash_4duong_2026-12-22.txt").read_text()
    block = log[log.index("file : pics/"):log.index("rc=0")]
    lines = ['$ python3 sw/pc_app/jtag_tool.py hash "pics/Screenshot from 2026-12-22 21-50-40.png"']
    lines += [ln.replace("    ", " ") for ln in block.strip().splitlines()]
    b.para("Màn hình dưới đây trích nguyên văn từ log khi băm ảnh mẫu trên bo mạch (một lần chạy riêng nên số chu kỳ "
           "lệch vài chu kỳ so với bảng ở trên):")
    b.code("\n".join(lines), size=8)
    b.para("Ngoài phép băm, chương trình tự kiểm `selftest` nạp qua JTAG cũng đạt trên bo mạch (SRAM, timer, SHA-256, "
           "DMA, ngắt, GPIO), log ở `results/board/`.")
    b.h2("3.8. Nhận xét")
    b.bullets([
        "Phần mềm trên SoC cần khoảng 290 chu kỳ/byte, cao hơn khoảng ba lần số đo mô phỏng lõi Ibex với bộ nhớ lý "
        "tưởng (99 chu kỳ/byte). Nhóm cho rằng nguyên nhân là SoC không có cache, lệnh và dữ liệu đều đi qua crossbar; "
        "giả thuyết này chưa được kiểm chứng.",
        "Phép đo DMA giới hạn ở 10 KB do SRAM chỉ có 16 KB. Muốn đo tệp lớn cần SDRAM.",
        "Truyền dữ liệu qua JTAG đạt khoảng 10 KB/s, là giới hạn chính khi thao tác với tệp lớn.",
    ])


def ch4(b: Report):
    b.chapter_head("ĐỊNH HƯỚNG PHYSICAL DESIGN VÀ KIỂM CHỨNG UVM")
    b.para("Giai đoạn tiếp theo có hai hướng chạy song song: kiểm chứng ở mức IP và SoC bằng UVM, và physical design "
           "cho cấu hình ASIC. Nội dung chương này là **kế hoạch, chưa thực hiện**.")
    b.h2("4.1. Định hướng physical design")
    b.h3("4.1.1. Công nghệ và cấu hình đích")
    b.table("Cấu hình ASIC dự kiến", ["Hạng mục", "Lựa chọn dự kiến"], [
        ["Công nghệ, thư viện", "SkyWater SKY130, `sky130_fd_sc_hd`"], ["Công cụ", "OpenLane2 2.3.10 (Yosys, OpenROAD)"],
        ["Khối giữ lại", "Ibex, crossbar, APB, cụm SHA-256, DMA, SRAM, ROM, UART, GPIO, TIMER, SYSCTRL, INTMAP"],
        ["Số lõi băm", "1 hoặc 2 (tài liệu SoC dự kiến 2; chốt theo ngân sách diện tích)"],
        ["Bộ nhớ", "ROM 2 KB, SRAM 8 KB dạng macro (OpenRAM hoặc DFFRAM)"],
        ["Debug", "TAP JTAG 5 chân thay cho `sld_virtual_jtag`"],
        ["Ngoài phạm vi ASIC", "PLL, thành phần riêng của Intel"],
    ], [4.5, 11.5])
    b.figure(HERE / "kltn_pd.png", "Luồng physical design dự kiến", 6.5)
    b.h3("4.1.2. Việc cần làm trên RTL trước khi PD")
    b.bullets([
        "Lõi `top_fpga` đã viết không dùng primitive của Intel và một miền clock hệ thống (cùng miền TCK cho JTAG); cần "
        "tạo `top_asic` và lớp pad.",
        "Thay `axi_mem` (suy ra M9K) bằng macro SRAM, có lớp bọc giữ nguyên giao tiếp.",
        "Xem lại các FIFO và kho khóa HMAC dùng nhiều flip-flop: đây là phần tốn diện tích trong cụm băm.",
        "Với SRAM 8 KB, bộ đệm dữ liệu của ứng dụng băm phải nhỏ lại, hoặc tăng SRAM.",
        "Viết SDC: clock hệ thống, clock TCK bất đồng bộ, ràng buộc vào/ra.",
    ])
    b.h3("4.1.3. Thứ tự thực hiện và rủi ro")
    b.table("Các bước physical design", ["Bước", "Nội dung", "Điều kiện qua"], [
        ["1", "Làm cứng riêng `sha256` rồi `sha256_cluster`", "DRC, LVS sạch; có Fmax, diện tích"],
        ["2", "Tổng hợp toàn SoC, ước lượng diện tích", "Chốt số lõi và dung lượng SRAM"],
        ["3", "Floorplan với macro SRAM và cụm băm, PDN", "Không nghẽn đi dây"],
        ["4", "Placement, CTS, routing, STA nhiều corner", "Slack không âm"],
        ["5", "DRC, LVS, antenna, mô phỏng netlist", "Sạch; netlist băm đúng"],
    ], [1.4, 8.6, 6.0])
    b.para("Rủi ro chính: macro SRAM cho SKY130, hỗ trợ cú pháp SystemVerilog của luồng tổng hợp mã nguồn mở (có thể "
           "phải chuyển qua `sv2v`), và diện tích bị chi phối bởi flip-flop. Chưa có số liệu ASIC nào; mọi tần số và "
           "diện tích sẽ lấy từ kết quả chạy thật.")

    b.h2("4.2. Định hướng kiểm chứng UVM (Vivado)")
    b.para("Kiểm chứng UVM dự kiến chạy bằng trình mô phỏng XSim của Vivado (hỗ trợ UVM 1.2, coverage chức năng và "
           "coverage mã). Vivado chỉ dùng cho mô phỏng; tổng hợp FPGA vẫn bằng Quartus. Thiết kế dưới kiểm chứng ở mức "
           "SoC là `top_fpga`, vốn không chứa khối của Intel. Trong quá trình phát triển các IP đã được mô phỏng bằng "
           "cocotb; môi trường UVM là phần làm mới và chưa bắt đầu.")
    b.figure(HERE / "kltn_uvm.png", "Môi trường UVM dự kiến ở mức IP cho cụm SHA-256", 7.5)
    b.h3("4.2.1. Kế hoạch mức IP")
    b.table("Kế hoạch UVM mức IP", ["IP", "Agent", "Kiểm và coverage chính"], [
        ["`sha256_cluster`", "APB, AXI4-Stream",
         "Digest so với reference model; độ dài quanh mốc đệm 55, 56, 64 byte; `tkeep`; nhiều khối; FIFO đầy; "
         "`soft_rst`; HMAC"],
        ["`dma`", "APB, AXI4 slave bộ nhớ, AXI4-Stream", "`LEN` mọi phần dư 4; biên 4 KB; backpressure; `RRESP` lỗi"],
        ["`axi_xbar`", "4 AXI master, 5 AXI slave", "Định tuyến, thứ tự, phân xử, `DECERR`"],
        ["`dmi_axi`", "DMI, AXI slave", "Lỗi bus, bận, reset giữa giao dịch"],
    ], [3.4, 4.0, 8.6])
    b.h3("4.2.2. Kế hoạch mức SoC")
    b.bullets([
        "Dùng lại agent mức IP ở chế độ passive trên bus AXI4 và AXI4-Stream bên trong SoC.",
        "Agent JTAG/DMI nạp firmware và dữ liệu như công cụ PC; agent UART, GPIO quan sát đầu ra.",
        "Test do firmware dẫn dắt; scoreboard so digest do CPU đọc được với reference model.",
        "Kịch bản tranh chấp bus: CPU, DMA và JTAG cùng truy cập SRAM; reset khi đang có giao dịch (trên bo mạch nhóm "
        "đã gặp bus kẹt khi giữ CPU giữa một giao dịch và phải reset hệ thống để gỡ).",
    ])
    b.table("Lộ trình UVM", ["Thứ tự", "Nội dung", "Sản phẩm"], [
        ["1", "Dựng XSim, biên dịch RTL (kể cả Ibex)", "RTL elaborate sạch trên Vivado"],
        ["2", "Môi trường `sha256_cluster`", "Testbench, coverage, báo cáo"],
        ["3", "Môi trường `dma`, `axi_xbar`, `dmi_axi`", "Coverage từng IP"],
        ["4", "Môi trường SoC", "Test hệ thống, coverage tổng"],
    ], [1.8, 7.4, 6.8])
    b.para("Rủi ro: RTL mới chạy với Verilator, Icarus và Quartus, chưa biên dịch trên Vivado, nên bước 1 có thể phát "
           "sinh chỉnh sửa. UVM nên đóng băng RTL trước khi chạy physical design.")


def ch5(b: Report):
    b.chapter_head("KẾT LUẬN VÀ HƯỚNG PHÁT TRIỂN")
    b.h2("5.1. Kết quả đạt được")
    b.bullets([
        "SoC RISC-V với crossbar AXI4, bộ tăng tốc SHA-256, DMA và cầu JTAG → AXI chạy được trên DE0-Nano ở 40 MHz.",
        "Băm đúng ảnh và văn bản gửi từ PC; bốn cách băm cho cùng giá trị và trùng thư viện chuẩn.",
        f"DMA nhanh hơn phần mềm C {vn(cyc(IMG, 'c') / cyc(IMG, 'dma'))} lần trên ảnh mẫu.",
        "Công cụ PC nạp chương trình và dữ liệu qua một cáp USB, không cần cổng UART.",
    ])
    b.h2("5.2. Hạn chế")
    b.bullets([
        "Chưa có kiểm chứng UVM; báo cáo chưa trình bày phần verification.",
        "FPGA gần đầy phần tử logic; chưa dùng được SDRAM 32 MB.",
        "DMA đo được tới 10 KB và chỉ băm thông điệp liền khối.",
        "Truyền qua JTAG chậm (khoảng 10 KB/s).",
        "HMAC có trong phần cứng nhưng chưa được thử trên bo mạch.",
    ])
    b.h2("5.3. Hướng phát triển")
    b.bullets([
        "Kiểm chứng UVM mức IP và SoC trên Vivado.",
        "Physical design cấu hình ASIC trên SKY130 đến GDSII.",
        "Thử HMAC để xác thực nguồn gốc ảnh và văn bản.",
        "Tăng tốc đường truyền từ PC (UART tốc độ cao hoặc trình điều khiển JTAG riêng) và thêm SDRAM nếu cần tệp lớn.",
    ])
    b.front_head("TÀI LIỆU THAM KHẢO")
    refs = [
        "NIST, FIPS PUB 180-4, Secure Hash Standard (SHS).",
        "NIST, FIPS PUB 198-1, The Keyed-Hash Message Authentication Code (HMAC).",
        "NIST, SHA-256 Example Values (CSRC, Cryptographic Standards and Guidelines).",
        "RISC-V International, RISC-V External Debug Support, Version 0.13.2.",
        "Arm, AMBA AXI and ACE Protocol Specification, IHI 0022, Issue H.c.",
        "Arm, AMBA AXI-Stream Protocol Specification, IHI 0051, Issue B.",
        "Arm, AMBA APB Protocol Specification, IHI 0024, Issue E.",
        "Terasic, DE0-Nano User Manual, v1.9.",
        "lowRISC, Ibex Documentation, https://ibex-core.readthedocs.io",
        "OpenLane2 Documentation, https://openlane2.readthedocs.io",
        "SkyWater SKY130 PDK Documentation, https://skywater-pdk.readthedocs.io",
    ]
    for i, t in enumerate(refs, 1):
        p = b.para(f"[{i}] {t}", indent=False)
        p.paragraph_format.left_indent, p.paragraph_format.first_line_indent = Cm(1), Cm(-1)
    b.front_head("PHỤ LỤC. NGUỒN SỐ LIỆU")
    b.grid(["Số liệu", "Tệp trong kho mã"], [
        ["Chu kỳ và giá trị băm (mục 3.4–3.6)", f"`results/board/hash_4duong.csv` (commit {IMG['commit']})"],
        ["Tài nguyên, timing (mục 3.2)", "`results/syn_fpga/soc_summary.csv`, `soc_40_dev_hier.txt`"],
        ["Log bo mạch", "`results/board/`"],
        ["Số đo mô phỏng phần mềm (mục 3.8)", "`results/sw/sha256_sw/summary.csv`"],
        ["Script đo", "`docs/report_pdf/kltn_src/do_hash.py`"],
    ], [6.5, 9.5], size=11)


def build(pages: dict[str, int], lists_data, ch, path: Path) -> Report:
    b = Report(pages)
    cover(b)
    front(b)
    lists(b, *lists_data)
    # phần thân ghi lại danh sách tiêu đề; TÓM TẮT đã có trong danh sách từ front()
    ch1(b)
    ch2(b)
    ch3(b, ch)
    ch4(b)
    ch5(b)
    b.d.core_properties.author = "Phạm Chí Đạt, Đinh Khánh Đăng"
    b.d.core_properties.title = "Khóa luận: SoC RISC-V với bộ tăng tốc SHA-256 và DMA"
    cp = b.d.core_properties
    cp.comments = ""
    cp.created = cp.modified = datetime.now()
    b.d.save(path)
    return b


def find_pages(docx: Path, keys: list[str]) -> dict[str, int]:
    """Số trang của mỗi tiêu đề/chú thích: trang PDF cuối cùng chứa nó (mục lục đứng trước phần thân).

    Cần LibreOffice có Writer. Không chuyển được thì trả về rỗng (mục lục thiếu số trang, script báo rõ)."""
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["soffice", "--headless", "--convert-to", "pdf", "--outdir", tmp, str(docx)], check=False,
                       capture_output=True)
        pdf = Path(tmp) / (docx.stem + ".pdf")
        if not pdf.exists():
            print("CẢNH BÁO: soffice không chuyển được docx sang PDF (thiếu libreoffice-writer?)")
            return {}
        text = subprocess.run(["pdftotext", "-layout", str(pdf), "-"], check=True, capture_output=True,
                              text=True).stdout
        shutil.copy(pdf, CHARTS / "xem_truoc.pdf")
    norm = lambda s: re.sub(r"\s+", "", s)  # noqa: E731
    pages = [[norm(line) for line in pg.splitlines()] for pg in text.split("\f")]
    out = {}
    for k in keys:
        head = norm(k)[:30]
        for i, lines in enumerate(pages, 1):
            if any(ln.startswith(head) and "...." not in ln for ln in lines):
                out[k] = i
    return out


def main():
    ch = charts()
    b = build({}, ([], [], []), ch, OUT)
    data = (b.headings, b.figs, b.tabs)
    build({}, data, ch, OUT)
    keys = [t for _, t in data[0]] + data[1] + data[2]
    pages = find_pages(OUT, keys)
    build(pages, data, ch, OUT)
    again = find_pages(OUT, keys)
    if again != pages:
        build(again, data, ch, OUT)
    missing = [k for k in keys if k not in again]
    print("ghi", OUT.relative_to(ROOT), "| không tìm được số trang:", missing or "không")


if __name__ == "__main__":
    main()
