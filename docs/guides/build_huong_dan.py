#!/usr/bin/env python3
"""Sinh tài liệu "Hướng dẫn nạp FPGA và sử dụng" (.docx rồi .pdf từ chính file docx bằng LibreOffice).

Tác giả: Phạm Chí Đạt.
Chạy từ bất kỳ đâu:  python3 docs/guides/build_huong_dan.py
Phụ thuộc: python-docx (pip install python-docx), PyYAML, LibreOffice (soffice) và poppler (pdftotext, pdftoppm).
Đầu ra (sinh tự động, không sửa tay): huong_dan_nap_va_su_dung_fpga.docx và .pdf cạnh script này.

Nội dung viết ngay trong file này. Số liệu lấy từ repo lúc dựng: bảng thanh ghi từ rtl/*/*_regs.yml,
kết quả tổng hợp SoC từ results/syn_fpga/soc_summary.csv (đọc lúc dựng; thiếu dòng thì ghi "chưa có dòng trong CSV").
Mục lục là bảng tĩnh: số trang lấy từ PDF do LibreOffice dựng (dựng nhiều lượt), Word có thể lệch vài trang.
"""
from __future__ import annotations

import csv
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml
from docx import Document
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK, WD_TAB_ALIGNMENT, WD_TAB_LEADER
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
OUT_DOCX = HERE / "huong_dan_nap_va_su_dung_fpga.docx"
OUT_PDF = HERE / "huong_dan_nap_va_su_dung_fpga.pdf"

AUTHOR = "Phạm Chí Đạt"
DATE = "2026-12-22"
VERSION = "0.3"
TITLE = "Hướng dẫn nạp FPGA và sử dụng"

FONT = "Noto Sans"
MONO = "Noto Sans Mono"

# Nhãn trạng thái (đặt ở đầu mọi mục)
V = "Đã kiểm chứng bằng mô phỏng"
D = "Dự kiến — chưa chạy trên board"
K = "Kế hoạch — chưa có IP"
R = "Tham chiếu mã nguồn / kết quả dựng (không phải kết quả chạy board)"
LABEL_COLOR = {V: "1B6E3C", D: "A15C00", K: "6B3FA0", R: "1F4E79"}
LABEL_FILL = {V: "E3F4EA", D: "FFF1DC", K: "EEE6F7", R: "E3ECF6"}


# ------------------------------------------------------------------------------------------------------------------
# Dựng tài liệu
# ------------------------------------------------------------------------------------------------------------------
class Builder:
    def __init__(self, toc_entries: list, pages: dict):
        self.doc = Document()
        self.toc_entries = toc_entries      # [(mức, nhãn số, tiêu đề)] từ lượt dựng trước
        self.pages = pages                  # {nhãn số: trang}
        self.headings: list = []
        self.cnt = [0, 0, 0]
        self._setup()

    # ---- thiết lập chung -------------------------------------------------------------------------------------------
    def _setup(self):
        d = self.doc
        s = d.sections[0]
        s.page_width, s.page_height = Cm(21.0), Cm(29.7)
        s.orientation = WD_ORIENT.PORTRAIT
        s.left_margin = s.right_margin = Cm(2.2)
        s.top_margin, s.bottom_margin = Cm(2.2), Cm(2.0)
        st = d.styles
        self._font(st["Normal"], FONT, 10)
        st["Normal"].paragraph_format.space_after = Pt(5)
        st["Normal"].paragraph_format.line_spacing = 1.12
        sizes = {1: (17, "1F3A5F"), 2: (13, "1F3A5F"), 3: (11, "2D4B73")}
        for lvl, (sz, col) in sizes.items():
            h = st[f"Heading {lvl}"]
            self._font(h, FONT, sz, bold=True, color=col)
            h.paragraph_format.space_before = Pt({1: 18, 2: 12, 3: 8}[lvl])
            h.paragraph_format.space_after = Pt({1: 6, 2: 4, 3: 3}[lvl])
            h.paragraph_format.keep_with_next = True
        for name in ("List Bullet", "List Number"):
            self._font(st[name], FONT, 10)
        d.core_properties.author = AUTHOR
        d.core_properties.last_modified_by = AUTHOR
        d.core_properties.title = f"{TITLE} — SoC RISC-V Ibex + bộ tăng tốc SHA-256 trên DE0-Nano"
        d.core_properties.subject = "Hướng dẫn người dùng cuối"
        d.core_properties.comments = ""
        d.core_properties.keywords = ""
        # chân trang: tên tài liệu, số trang
        self._font(st["Footer"], FONT, 8, color="666666")
        f = s.footer.paragraphs[0]
        f.alignment = WD_ALIGN_PARAGRAPH.CENTER
        r = f.add_run(f"{TITLE} · v{VERSION} · {AUTHOR} · trang ")
        self._fmt(r, 8, "666666")
        self._field(f, "PAGE", 8)

    @staticmethod
    def _font(style, name, size, bold=None, color=None):
        style.font.name = name
        style.font.size = Pt(size)
        if bold is not None:
            style.font.bold = bold
        if color:
            style.font.color.rgb = RGBColor.from_string(color)
        rpr = style.element.get_or_add_rPr()
        rf = rpr.find(qn("w:rFonts"))
        if rf is None:
            rf = OxmlElement("w:rFonts")
            rpr.append(rf)
        for a in ("w:ascii", "w:hAnsi", "w:cs", "w:eastAsia"):
            rf.set(qn(a), name)
        for a in ("w:asciiTheme", "w:hAnsiTheme", "w:cstheme", "w:eastAsiaTheme"):
            if rf.get(qn(a)) is not None:
                del rf.attrib[qn(a)]

    @staticmethod
    def _fmt(run, size=None, color=None, bold=None, mono=False, italic=None):
        if size:
            run.font.size = Pt(size)
        if color:
            run.font.color.rgb = RGBColor.from_string(color)
        if bold is not None:
            run.font.bold = bold
        if italic is not None:
            run.font.italic = italic
        if mono:
            run.font.name = MONO
            rpr = run._r.get_or_add_rPr()
            rf = rpr.find(qn("w:rFonts"))
            if rf is None:
                rf = OxmlElement("w:rFonts")
                rpr.append(rf)
            for a in ("w:ascii", "w:hAnsi", "w:cs", "w:eastAsia"):
                rf.set(qn(a), MONO)

    @staticmethod
    def _field(par, instr, size):
        r = par.add_run()
        Builder._fmt(r, size, "666666")
        for t, txt in (("begin", None), (None, instr), ("end", None)):
            if t:
                e = OxmlElement("w:fldChar")
                e.set(qn("w:fldCharType"), t)
            else:
                e = OxmlElement("w:instrText")
                e.set(qn("xml:space"), "preserve")
                e.text = txt
            r._r.append(e)

    @staticmethod
    def _shade(par_or_cell_pr, fill):
        shd = OxmlElement("w:shd")
        shd.set(qn("w:val"), "clear")
        shd.set(qn("w:color"), "auto")
        shd.set(qn("w:fill"), fill)
        par_or_cell_pr.append(shd)

    # ---- khối cơ bản -----------------------------------------------------------------------------------------------
    def rich(self, par, text, size=None):
        """`code` thành chữ đơn cách, **đậm**."""
        for part in re.split(r"(`[^`]+`|\*\*[^*]+\*\*)", text):
            if not part:
                continue
            if part.startswith("`"):
                self._fmt(par.add_run(part[1:-1]), (size or 10) - 0.8, "7A1F3D", mono=True)
            elif part.startswith("**"):
                self._fmt(par.add_run(part[2:-2]), size, bold=True)
            else:
                self._fmt(par.add_run(part), size)

    def p(self, text, after=None, align=None, size=None, keep=False):
        par = self.doc.add_paragraph()
        self.rich(par, text, size)
        if after is not None:
            par.paragraph_format.space_after = Pt(after)
        if align:
            par.alignment = align
        if keep:
            par.paragraph_format.keep_with_next = True
        return par

    def bullets(self, items, style="List Bullet"):
        for it in items:
            par = self.doc.add_paragraph(style=style)
            par.paragraph_format.space_after = Pt(2)
            self.rich(par, it)

    def steps(self, items):
        """Danh sách bước đánh số thủ công (mỗi khối bắt đầu lại từ 1)."""
        for i, it in enumerate(items, 1):
            par = self.doc.add_paragraph()
            par.paragraph_format.left_indent = Cm(1.6)
            par.paragraph_format.first_line_indent = Cm(-1.6)
            par.paragraph_format.space_after = Pt(3)
            par.paragraph_format.tab_stops.add_tab_stop(Cm(1.6))
            self._fmt(par.add_run(f"Bước {i}.\t"), bold=True, color="1F3A5F")
            self.rich(par, it)

    def code(self, text, title=None):
        lines = text.strip("\n").split("\n")
        if title:
            par = self.doc.add_paragraph()
            par.paragraph_format.space_after = Pt(0)
            par.paragraph_format.keep_with_next = True
            self._fmt(par.add_run(title), 8, "555555", italic=True)
        for i, ln in enumerate(lines):
            par = self.doc.add_paragraph()
            pf = par.paragraph_format
            pf.space_before = Pt(0)
            pf.space_after = Pt(6 if i == len(lines) - 1 else 0)
            pf.line_spacing = 1.0
            pf.left_indent = Cm(0.2)
            pf.keep_together = True
            if i < len(lines) - 1:
                pf.keep_with_next = True
            ppr = par._p.get_or_add_pPr()
            bd = OxmlElement("w:pBdr")
            left = OxmlElement("w:left")
            for k, v in (("val", "single"), ("sz", "18"), ("space", "4"), ("color", "5B7DB1")):
                left.set(qn(f"w:{k}"), v)
            bd.append(left)
            ppr.append(bd)
            self._shade(ppr, "F2F4F7")
            self._fmt(par.add_run(ln if ln else " "), 8.5, "1A1A1A", mono=True)

    def note(self, kind, text):
        """kind: warn (cảnh báo ⚠) | info | tbc (điểm cần xác nhận)"""
        fill, col, tag = {
            "warn": ("FDECEA", "9B1C1C", "⚠ Cảnh báo. "),
            "info": ("E8F1FB", "1F4E79", "Ghi chú. "),
            "tbc": ("FFF8DC", "7A5B00", "Cần xác nhận. "),
        }[kind]
        t = self.doc.add_table(rows=1, cols=1)
        t.alignment = WD_TABLE_ALIGNMENT.CENTER
        c = t.rows[0].cells[0]
        c.width = Cm(16.6)
        self._shade(c._tc.get_or_add_tcPr(), fill)
        self._cell_borders(c, col, left_only=True)
        par = c.paragraphs[0]
        par.paragraph_format.space_after = Pt(2)
        self._fmt(par.add_run(tag), 9.5, col, bold=True)
        self.rich(par, text, 9.5)
        self.doc.add_paragraph().paragraph_format.space_after = Pt(2)

    @staticmethod
    def _cell_borders(cell, color, left_only=False):
        tcpr = cell._tc.get_or_add_tcPr()
        b = OxmlElement("w:tcBorders")
        for edge in ("top", "left", "bottom", "right"):
            e = OxmlElement(f"w:{edge}")
            if left_only and edge != "left":
                e.set(qn("w:val"), "nil")
            else:
                e.set(qn("w:val"), "single")
                e.set(qn("w:sz"), "24" if left_only else "4")
                e.set(qn("w:color"), color)
            b.append(e)
        tcpr.append(b)

    def table(self, header, rows, widths, size=9, mono_cols=(), header_fill="1F3A5F", zebra=True):
        t = self.doc.add_table(rows=1, cols=len(header))
        t.style = "Table Grid"
        t.alignment = WD_TABLE_ALIGNMENT.CENTER
        t.autofit = False
        # lặp hàng tiêu đề ở trang sau
        trpr = t.rows[0]._tr.get_or_add_trPr()
        th = OxmlElement("w:tblHeader")
        th.set(qn("w:val"), "true")
        trpr.append(th)
        for i, h in enumerate(header):
            c = t.rows[0].cells[i]
            c.width = Cm(widths[i])
            self._shade(c._tc.get_or_add_tcPr(), header_fill)
            par = c.paragraphs[0]
            par.paragraph_format.space_after = Pt(1)
            self._fmt(par.add_run(h), size, "FFFFFF", bold=True)
        for ri, row in enumerate(rows):
            cells = t.add_row().cells
            cant = OxmlElement("w:cantSplit")
            cant.set(qn("w:val"), "true")
            t.rows[-1]._tr.get_or_add_trPr().append(cant)
            for i, val in enumerate(row):
                c = cells[i]
                c.width = Cm(widths[i])
                if zebra and ri % 2 == 1:
                    self._shade(c._tc.get_or_add_tcPr(), "F5F7FA")
                par = c.paragraphs[0]
                par.paragraph_format.space_after = Pt(1)
                par.paragraph_format.line_spacing = 1.0
                if i in mono_cols:
                    self._fmt(par.add_run(str(val)), size - 0.5, "7A1F3D", mono=True)
                else:
                    self.rich(par, str(val), size)
        # cố định độ rộng cột
        grid = t._tbl.tblGrid
        for i, gc in enumerate(grid.findall(qn("w:gridCol"))):
            gc.set(qn("w:w"), str(int(widths[i] * 567)))
        self.doc.add_paragraph().paragraph_format.space_after = Pt(2)
        return t

    # ---- tiêu đề + nhãn ---------------------------------------------------------------------------------------------
    def label(self, lab):
        par = self.doc.add_paragraph()
        par.paragraph_format.space_after = Pt(4)
        par.paragraph_format.keep_with_next = True
        ppr = par._p.get_or_add_pPr()
        self._shade(ppr, LABEL_FILL[lab])
        self._fmt(par.add_run(f"[{lab}]"), 9, LABEL_COLOR[lab], bold=True)

    def sec(self, level, title, lab, numbered=True):
        if numbered:
            self.cnt[level - 1] += 1
            for j in range(level, 3):
                self.cnt[j] = 0
            num = ".".join(str(x) for x in self.cnt[:level])
        else:
            num = ""
        full = f"{num} {title}".strip()
        title = title.replace("`", "")
        full = f"{num} {title}".strip()
        self.headings.append((level, num, title))
        self.doc.add_heading(full, level=level)
        self.label(lab)

    def h1(self, title, lab, **kw):
        self.sec(1, title, lab, **kw)

    def h2(self, title, lab):
        self.sec(2, title, lab)

    def h3(self, title, lab):
        self.sec(3, title, lab)

    def pagebreak(self):
        self.doc.add_paragraph().add_run().add_break(WD_BREAK.PAGE)

    # ---- bìa và mục lục -------------------------------------------------------------------------------------------
    def cover(self):
        d = self.doc
        for _ in range(5):
            d.add_paragraph()
        par = d.add_paragraph()
        self._fmt(par.add_run("ĐỒ ÁN: SoC RISC-V (Ibex) + BỘ TĂNG TỐC SHA-256"), 11, "5B7DB1", bold=True)
        par = d.add_paragraph()
        par.paragraph_format.space_after = Pt(4)
        self._fmt(par.add_run("Hướng dẫn nạp FPGA\nvà sử dụng"), 30, "1F3A5F", bold=True)
        par = d.add_paragraph()
        par.paragraph_format.space_after = Pt(30)
        self._fmt(par.add_run("Kit Terasic DE0-Nano (Cyclone IV E EP4CE22F17C6) · giai đoạn 1: SoC tối thiểu chạy được"), 12, "444444")
        t = d.add_table(rows=0, cols=2)
        t.alignment = WD_TABLE_ALIGNMENT.LEFT
        for k, v in (("Tác giả", AUTHOR), ("Ngày", DATE), ("Phiên bản", VERSION),
                     ("Trạng thái", "Bản nháp. Chưa nạp thử trên board thật: mọi mô tả hành vi trên board đều là dự kiến.")):
            cells = t.add_row().cells
            cells[0].width, cells[1].width = Cm(3.2), Cm(13.0)
            self._fmt(cells[0].paragraphs[0].add_run(k), 10.5, "666666", bold=True)
            self._fmt(cells[1].paragraphs[0].add_run(v), 10.5)
        grid = t._tbl.tblGrid
        for gc, w in zip(grid.findall(qn("w:gridCol")), (3.2, 13.0)):
            gc.set(qn("w:w"), str(int(w * 567)))
        d.add_paragraph()
        self.note("info", "Mỗi mục của tài liệu mở đầu bằng một nhãn trạng thái. Đọc phần \"Cách đọc tài liệu\" ngay sau mục lục trước khi làm theo.")
        self.pagebreak()

    def toc(self):
        d = self.doc
        par = d.add_paragraph()
        par.paragraph_format.space_after = Pt(8)
        self._fmt(par.add_run("Mục lục"), 17, "1F3A5F", bold=True)
        for lvl, num, title in self.toc_entries:
            if lvl > 2:
                continue
            par = d.add_paragraph()
            pf = par.paragraph_format
            pf.space_after = Pt(1.5 if lvl == 2 else 2)
            pf.space_before = Pt(5 if lvl == 1 else 0)
            pf.left_indent = Cm(0.0 if lvl == 1 else 0.8)
            pf.tab_stops.add_tab_stop(Cm(16.6), WD_TAB_ALIGNMENT.RIGHT, WD_TAB_LEADER.DOTS)
            pg = self.pages.get(num or title, "")
            self._fmt(par.add_run(f"{num} {title}".strip() + f"\t{pg}"), 10 if lvl == 1 else 9.5, bold=(lvl == 1))
        self.pagebreak()


# ------------------------------------------------------------------------------------------------------------------
# Dữ liệu lấy từ repo
# ------------------------------------------------------------------------------------------------------------------
def regs_from_yml(ip: str):
    y = yaml.safe_load((ROOT / "rtl" / ip / f"{ip}_regs.yml").read_text(encoding="utf-8"))
    rows = []
    for r in y.get("registers", []):
        off = r.get("offset", 0)
        desc = str(r.get("desc", "")).strip().replace("\n", " ")
        if len(desc) > 125:
            cut = desc[:125]
            desc = cut[: cut.rfind(" ")] + " …"
        rows.append((f"0x{int(off):03X}", str(r["name"]), desc))
    return rows


def synth_rows():
    p = ROOT / "results/syn_fpga/soc_summary.csv"
    got = {}
    if p.exists():
        for r in csv.DictReader(p.read_text(encoding="utf-8").splitlines()):
            if r.get("design", "").startswith("soc_"):
                got[r["design"]] = r  # lấy dòng mới nhất
    return got


# ------------------------------------------------------------------------------------------------------------------
# Nội dung
# ------------------------------------------------------------------------------------------------------------------
def content(b: Builder):
    b.cover()
    b.toc()

    # =================================================================================================================
    b.h1("Cách đọc tài liệu", R, numbered=False)
    b.p("Tài liệu viết cho người dùng cuối muốn nạp SoC lên board DE0-Nano và dùng nó. Ngày 2026-12-22 bitstream `soc_40_dev` "
        "đã chạy trên board thật: nạp selftest qua JTAG cho `SELFTEST PASS` (log `results/board/de0nano_jtag_selftest_2026-12-22.txt`, "
        "mục \"Nạp và quan sát qua JTAG\"). Đường UART, ứng dụng nhúng (`soc_40_demo`) và nạp vào EPCS **chưa chạy trên board**. "
        "Vì vậy mọi mục đều được gắn nhãn để phân biệt điều đã có bằng chứng với điều mới là mô tả theo thiết kế.")
    b.table(["Nhãn", "Ý nghĩa", "Cách đọc"], [
        [f"**[{V}]**", "Có kết quả thật trong `results/` hoặc log mô phỏng, trích đúng nguồn.", "Hành vi đã thấy trên mô phỏng RTL; chưa chứng minh trên board."],
        [f"**[{D}]**", "Mô tả điều mong đợi theo thiết kế và mã nguồn. Chưa ai chạy.", "Coi là giả thuyết; báo lại nếu board khác đi."],
        [f"**[{K}]**", "Tính năng giai đoạn 2, chưa có RTL hoặc phần mềm.", "Chỉ để hình dung; có thể đổi."],
        [f"**[{R}]**", "Trích từ mã nguồn, tệp cấu hình hoặc kết quả dựng/tổng hợp đã lưu.", "Đúng với mã tại commit ghi kèm; không nói gì về board."],
    ], [3.3, 7.0, 6.3], size=9)
    b.p("Nhãn đặt ở đầu mục chi phối cả mục; khi một mục lẫn nhiều loại, từng đoạn có nhãn riêng ngay trong lời văn. "
        "Mọi nguồn dẫn bằng đường dẫn tương đối từ gốc repo. Mục \"Điểm cần xác nhận\" liệt kê chỗ repo còn mâu thuẫn hoặc chưa rõ; "
        "đừng coi các chỗ đó là đã chốt.")
    b.p("Quy ước trình bày: lệnh nằm trong khối mã có nền xám; chữ `đơn cách màu đỏ tía` là tên tệp, lệnh, thanh ghi. "
        "Khung đỏ ⚠ là thao tác dễ sai.")

    # =================================================================================================================
    b.h1("Giới thiệu hệ thống", R)
    b.h2("Mục tiêu và hai giai đoạn", R)
    b.p("Đồ án xây một SoC dựa trên lõi RISC-V Ibex (RV32IMC) kèm bộ tăng tốc băm SHA-256 và HMAC-SHA256, chạy trên board DE0-Nano "
        "(FPGA Cyclone IV E EP4CE22F17C6), với ứng dụng cuối là xác thực video: băm từng frame, nối thành chuỗi băm và so với bản gốc "
        "để báo VERIFIED hoặc TAMPERED (nguồn: `docs/system/soc_spec.md`, `notes/00_overview.md`, quyết định D77–D104 trong `notes/decisions.md`). "
        "Công việc chia hai giai đoạn.")
    b.table(["", "Giai đoạn 1 — SoC tối thiểu chạy được", "Giai đoạn 2 — ứng dụng xác thực video"], [
        ["Trạng thái", "RTL đã có và đã ghép; chạy được trên mô phỏng; đã tổng hợp bitstream, `soc_40_dev` đã chạy selftest trên board (2026-12-22)", "**Chưa có IP** (RTL) và chưa có ứng dụng PC"],
        ["Thành phần", "Ibex; ROM bootloader; SRAM 16 KB; UART; GPIO; TIMER (2 timer + watchdog); SYSCTRL; INTMAP; DMA 1 kênh; cụm SHA-256 1 lõi",
         "SDRAM 128 MB; GbE MAC + UDP; VGA overlay; thẻ SD; ứng dụng PC (menu CLI Python, webcam)"],
        ["Người dùng làm gì", "Nạp bitstream, xem console UART, nạp và chạy chương trình thử/chương trình riêng, dùng bộ tăng tốc từ firmware", "Chạy `sha_soc.py` trên PC, gửi video qua UDP, xem VERIFIED/TAMPERED trên VGA"],
        ["Tài liệu này", "Mục 2 đến 9, 11", "Mục 10 (kế hoạch)"],
    ], [2.6, 7.2, 6.8], size=9)
    b.note("info", "Clock hệ thống của bitstream giai đoạn 1 là **40 MHz** (PLL 50 MHz × 4 / 5), không phải 50 MHz như SPEC SoC (REQ-CLK-001): "
           "Ibex mới đạt Fmax 45,2 MHz khi tổng hợp riêng (D100, `results/syn_fpga/ip_summary.csv`). Cấu hình 50 MHz vẫn có (`soc_50_dev`) nhưng chưa tổng hợp; Fmax của cả SoC ở 40 MHz là 43,87 MHz (mục 3.4), thấp hơn 50 MHz nên nhiều khả năng không đạt timing.")

    b.h2("Các khối của SoC giai đoạn 1", R)
    b.table(["Khối", "Vai trò", "Địa chỉ cơ sở"], [
        ["Ibex (RV32IMC)", "CPU; cổng lệnh và dữ liệu qua cầu OBI→AXI vào crossbar AXI 4 master × 5 slave", "—"],
        ["BootROM", "Bootloader (và tùy chọn ứng dụng nhúng); ROM 16 KB, bootloader chiếm tối đa 4 KB", "`0x0000_0000`"],
        ["SRAM", "16 KB; chạy chương trình nạp qua UART; 2 KB trên cùng dành cho dữ liệu/ngăn xếp bootloader", "`0x1000_0000`"],
        ["UART0", "Console 115200 8N1", "`0x4000_0000`"],
        ["GPIO", "26 bit ra (LED), 21 bit vào (SW, KEY)", "`0x4000_1000`"],
        ["TIMER", "2 timer + watchdog; ghép 64 bit làm `mtime` cho Ibex", "`0x4000_2000`"],
        ["SYSCTRL", "ID, lý do reset, reset mềm, scratch, giữ CPU", "`0x4000_6000`"],
        ["Cụm SHA-256", "1 lõi SHA-256 (tham số `NumCores`; DE0-Nano dùng 1), HMAC, FIFO kết quả; đường CPU qua cửa sổ thanh ghi", "`0x4000_7000`"],
        ["INTMAP", "Gom ngắt mức thành `irq_fast`, ngắt phần mềm", "`0x4000_8000`"],
        ["DMA", "1 kênh MEM2STREAM: đọc bộ nhớ, đẩy vào cụm SHA-256", "`0x5001_0000`"],
        ["SDRAM (chỗ giữ)", "Slave `axi_null_slave`, trả SLVERR cho tới giai đoạn 2", "`0x8000_0000`"],
    ], [3.4, 9.6, 3.6], size=9)
    b.p("Nguồn: `docs/system/soc_spec.md` (mục Bản đồ địa chỉ), D101 (ghép SoC), `fw/common/soc_map.h`.", size=9)

    b.h2("Nguồn ngắt INTMAP", R)
    b.table(["Chỉ số", "Nguồn", "Ngắt nhanh Ibex (`mie`)", "Ghi chú"], [
        ["0", "UART", "mie[16]", ""], ["1", "GPIO", "mie[17]", ""], ["2", "TIMER", "mie[18]", "`mcause` = 0x80000012"],
        ["5", "Cụm SHA-256", "mie[21]", ""], ["6", "DMA", "mie[22]", "`mcause` = 0x80000016"],
        ["3, 4, 7, 8, 9", "SPI, SD, MAC RX, VGA vsync, MAC error", "—", "Chưa có IP"],
    ], [2.6, 5.2, 4.2, 4.6], size=9)
    b.p("Tất cả là ngắt mức; ngắt nhanh n của Ibex là `mie[16 + n]`. Ngắt phần mềm qua `INTMAP.SW_IRQ`, ngắt timer lấy từ TIMER ở chế độ 64 bit.", size=9)

    # =================================================================================================================
    b.h1("Chuẩn bị", D)
    b.p("Danh sách dưới đây là điều kiện để làm các mục sau. USB-Blaster trên board DE0-Nano đã tích hợp sẵn (cổng mini-USB), "
        "không cần mua thêm cáp lập trình.")
    b.h2("Phần cứng", D)
    b.table(["Thiết bị", "Dùng để", "Lưu ý"], [
        ["Board Terasic DE0-Nano", "Chạy SoC", "Cyclone IV E EP4CE22F17C6"],
        ["Cáp USB A → mini-USB (USB-Blaster)", "Nạp bitstream qua JTAG", "Cắm vào cổng mini-USB của DE0-Nano (USB-Blaster tích hợp)"],
        ["Module USB-UART 3,3 V (CP2102, CH340, FT232…), tùy chọn", "Console UART với PC", "DE0-Nano không có cổng UART: nối TX/RX của module vào GPIO_0[1:0] (PIN_C3 là RXD của SoC, PIN_D3 là TXD) và GND chung. Đường nạp chính là JTAG (D107; `jtag_tool.py`, xem mục nạp qua JTAG)"],
        ["Nguồn 5 V của board (cổng mini-USB, cùng cổng USB-Blaster)", "Cấp điện", "Cấp qua cáp USB"],
        ["PC Linux (Ubuntu) có cổng USB", "Quartus Programmer, Python", "Tài liệu viết cho Linux; Windows chưa được xét"],
    ], [5.0, 4.4, 7.2], size=9)
    b.h2("Phần mềm", D)
    b.table(["Phần mềm", "Phiên bản (theo `tools/versions.yml`)", "Dùng để", "Cài đặt"], [
        ["Quartus Prime Lite", "24.1std (Build 1077), cài ở `~/altera_lite/24.1std`", "Tổng hợp, `quartus_pgm`, Programmer GUI", "`source env.sh` thêm `quartus/bin` vào `PATH` nếu thư mục tồn tại"],
        ["xPack riscv-none-elf-gcc", "15.2.0-1", "Dựng firmware (`make fw`)", "Đã có trong `env.sh`"],
        ["Python 3", "3.12 (môi trường conda `soc`)", "`boot_tool.py`, các script", "—"],
        ["pyserial", "mới nhất", "`boot_tool.py` mở cổng nối tiếp", "`pip install pyserial`"],
        ["picocom / screen", "bất kỳ", "Xem console UART", "`sudo apt install picocom`"],
        ["sv2v", "0.0.13", "Chuyển SystemVerilog cho Quartus (script tổng hợp gọi)", "Đã có trong `env.sh`"],
    ], [3.4, 4.6, 4.4, 4.2], size=8.5)
    b.h2("Quyền truy cập thiết bị trên Linux", D)
    b.p("USB-Blaster và cổng nối tiếp cần quyền mà người dùng thường không có sẵn. Hai việc dưới đây cần `sudo` và **chưa được thử** "
        "(mục còn mở trong `notes/open_questions.md`).")
    b.p("**USB-Blaster (udev).** Tạo tệp `/etc/udev/rules.d/51-usbblaster.rules` với luật chuẩn của Altera/Intel cho các mã USB 09fb:6001, 09fb:6010 (USB-Blaster) "
        "và 09fb:6810 (USB-Blaster II); thêm dòng tương tự cho 6002, 6003 nếu cáp của bạn thuộc loại đó:", keep=True)
    b.code('''# USB-Blaster
SUBSYSTEM=="usb", ATTR{idVendor}=="09fb", ATTR{idProduct}=="6001", MODE="0666"
SUBSYSTEM=="usb", ATTR{idVendor}=="09fb", ATTR{idProduct}=="6010", MODE="0666"
# USB-Blaster II
SUBSYSTEM=="usb", ATTR{idVendor}=="09fb", ATTR{idProduct}=="6810", MODE="0666"''', "/etc/udev/rules.d/51-usbblaster.rules")
    b.code('''sudo udevadm control --reload-rules
sudo udevadm trigger
# rút cáp USB rồi cắm lại''', "Nạp lại luật")
    b.p("**Cổng nối tiếp.** Thêm người dùng vào nhóm `dialout` (Ubuntu) rồi đăng nhập lại:")
    b.code('''sudo usermod -aG dialout $USER
# đăng xuất rồi đăng nhập lại; kiểm: id | grep dialout''')
    b.h2("Kiểm tra môi trường", D)
    b.code('''source env.sh
quartus_pgm --version                   # có Quartus Programmer trong PATH
jtagconfig                              # thấy USB-Blaster khi board đã cắm và bật nguồn
riscv-none-elf-gcc --version            # 15.2.0
python3 -c "import serial; print(serial.__version__)"
ls -l /dev/ttyUSB*                      # cổng USB-UART xuất hiện sau khi cắm''')
    b.p("Kết quả mong đợi: `jtagconfig` in một dòng dạng `1) USB-Blaster [1-x.y]` rồi tên chip `EP4CE22`. Chưa chạy, nên chưa có dòng mẫu thật.")

    # =================================================================================================================
    b.h1("Dựng bitstream", R)
    b.p("Quy trình đi từ mã nguồn trong repo tới tệp `.sof`. Firmware bootloader được nhúng vào ROM của bitstream, nên phải dựng firmware trước.")
    b.h2("Dựng firmware (ảnh ROM)", R)
    b.p("`run.sh` tự dựng firmware đúng tần số `clk_sys` của từng cấu hình (D100–D105): `make -C fw OUT=build/fw_<Hz>hz SYS_CLK_HZ=<Hz>`, rồi nhúng `rom_dev.hex` hoặc `rom_demo.hex` của thư mục đó vào ROM. "
        "Với cấu hình 40 MHz ảnh nằm ở `build/fw_40000000hz/` (NCO của UART tính lúc dịch từ `SYS_CLK_HZ`, nên baud trên board đúng 115 200). Người dùng không cần chạy `make fw` trước khi tổng hợp. "
        "Chỉ khi muốn tự dựng riêng (ví dụ để nạp qua UART):")
    b.code('''source env.sh
make -C fw OUT=$PWD/build/fw_40000000hz SYS_CLK_HZ=40000000   # boot.elf, selftest.elf, selftest.img, rom_dev.hex, rom_demo.hex''')
    b.p("Số liệu dựng đã lưu ở `results/fw/summary.csv` (commit 96d02b4-dirty, riscv-none-elf-gcc 15.2.0, cấu hình FPGA: ROM 16 KB, BootMax 4 KB, SRAM 64 KB, baud 115200). "
        "Lần ghi đó dựng cho **sysclk = 50 MHz** bằng `make fw` mặc định, trước khi mở rộng `selftest` (D103):")
    b.table(["Tệp", "Kích thước", "Ghi chú"], [
        ["`boot.elf`", "1928 byte mã+dữ liệu, 256 byte `.bss`", "Giới hạn 4096 byte (BootMax)"],
        ["`selftest.elf` (chạy từ SRAM)", "4796 byte mã+dữ liệu, 4116 byte `.bss`", "Ảnh nạp `selftest.img` 4796 byte, vừa cửa sổ nạp 63 488 byte"],
        ["`selftest_rom.elf` (nhúng ROM)", "4668 byte mã+dữ liệu", "Dùng cho `rom_demo.hex`"],
        ["`rom_dev.hex`", "4096 từ 32 bit", "Chỉ bootloader"],
        ["`rom_demo.hex`", "4096 từ 32 bit", "Bootloader + ứng dụng selftest nhúng"],
    ], [4.6, 6.2, 5.8], size=9)
    b.p("`results/fw/summary.csv` chưa được ghi lại sau D103 và chưa có dòng cho bản 40 MHz. Bản dựng hiện có ở `build/fw_40000000hz/` (không nằm trong `results/`): `riscv-none-elf-size selftest.elf` cho 4804 byte mã, 4116 byte `.bss`, `selftest.img` 4804 byte; "
        "`config.stamp` ghi `-DSYS_CLK_HZ=40000000 -DBAUD=115200`.", size=9)
    b.note("warn", "Firmware dựng bằng `make fw` mặc định dùng **SYS_CLK_HZ = 50 000 000**. Nạp ảnh đó (qua UART) vào bitstream `soc_40_*` thì baud UART lệch 20 % (khoảng 92 kbit/s thay vì 115 200) và terminal hiện ký tự rác. "
           "Ảnh `selftest` để nạp qua UART cho bitstream 40 MHz phải là bản dựng với `SYS_CLK_HZ=40000000`: `build/fw_40000000hz/selftest.elf`.")

    b.h2("Các cấu hình bitstream", R)
    b.p("`fpga/de0-nano/synth_soc/run.sh` khai báo ba cấu hình (đọc trực tiếp từ script):")
    b.table(["Cấu hình", "PLL (`ClkMult`/`ClkDiv`)", "`clk_sys`", "Ảnh ROM", "Dùng khi"], [
        ["`soc_40_dev`", "4 / 5", "40 MHz", "`rom_dev.hex` (chỉ bootloader)", "Phát triển: nạp chương trình qua UART"],
        ["`soc_40_demo`", "4 / 5", "40 MHz", "`rom_demo.hex` (bootloader + selftest)", "Demo chạy thẳng không cần PC (SW[0] = 0)"],
        ["`soc_50_dev`", "1 / 1", "50 MHz", "`rom_dev.hex`", "Thử 50 MHz; chưa tổng hợp, Fmax SoC đo ở 40 MHz là 43,87 MHz nên có thể trượt timing"],
    ], [2.8, 3.4, 2.0, 4.8, 3.6], size=9)
    b.h2("Chạy tổng hợp", R)
    b.steps([
        "Nạp môi trường: `source env.sh` (cần `quartus_sh`, `sv2v` trong `PATH`).",
        "Chạy script với một cấu hình (không chỉ định thì chạy cả ba). Script tự dựng firmware đúng clock rồi chạy Quartus.",
        "Chờ Quartus chạy xong. Log ở `fpga/de0-nano/synth_soc/out_<cấu hình>.log`, log dựng firmware ở `out_fw_<cấu hình>.log`.",
        "Lấy `.sof` ở `fpga/de0-nano/synth_soc/out_<cấu hình>/<cấu hình>.sof`.",
    ])
    b.code('''source env.sh
bash fpga/de0-nano/synth_soc/run.sh soc_40_dev       # hoặc soc_40_demo''')
    b.p("Đầu ra: `.sof` như trên, thống kê vào `results/syn_fpga/soc_summary.csv` và `results/syn_fpga/<cấu hình>_hier.txt`.")
    sof_dev = ROOT / "fpga/de0-nano/synth_soc/out_soc_40_dev/soc_40_dev.sof"
    sof_demo = ROOT / "fpga/de0-nano/synth_soc/out_soc_40_demo/soc_40_demo.sof"
    if sof_dev.exists() and sof_demo.exists():
        b.p("Khi dựng tài liệu này, hai tệp `.sof` của `soc_40_dev` và `soc_40_demo` đã tồn tại trong `fpga/de0-nano/synth_soc/`.", size=9)
    else:
        b.p("Khi dựng tài liệu này, thư mục `out_soc_40_*` **chưa có trong cây làm việc** (đã dọn; không commit file build), nên chưa có `.sof` sẵn: "
            "chạy lệnh trên để tạo lại (số liệu tổng hợp vẫn còn trong `results/syn_fpga/`).", size=9)
    b.note("info", "Số liệu tổng hợp dưới đây giống nhau cho `soc_40_dev` và `soc_40_demo`: chỉ khác nội dung ROM, không khác cấu trúc logic.")

    b.h2("Kết quả tổng hợp", R)
    rows = synth_rows()
    out = []
    for name in ("soc_40_dev", "soc_40_demo", "soc_50_dev"):
        r = rows.get(name)
        if r:
            out.append([f"`{name}`", r["clk_sys_mhz"], r["le"], r["registers"], r["m9k"], r["mult9"], r["fmax_clk_sys_slow85c_mhz"], r["setup_slack_slow85c_ns"]])
        else:
            out.append([f"`{name}`", "—", "chưa có dòng trong CSV", "—", "—", "—", "—", "—"])
    b.table(["Cấu hình", "clk (MHz)", "LE", "FF", "M9K", "MULT9", "Fmax Slow 85C (MHz)", "Slack (ns)"], out,
            [2.6, 1.5, 3.0, 1.4, 1.2, 1.7, 2.8, 2.2], size=8.5)
    ref = rows.get("soc_40_dev")
    if ref:
        mem_bits = f"{int(ref['memory_bits']):,}".replace(",", " ")
        b.p(f"Nguồn: `results/syn_fpga/soc_summary.csv` (dòng mới nhất của mỗi cấu hình). Commit `{ref['commit']}`, {ref['device']}, Quartus Prime {ref['quartus']}, "
            f"tham số `{ref['params']}` (ROM theo từng cấu hình), lệnh `{ref['cmd']}`. Bộ nhớ trên chip: {mem_bits} bit"
            ". Fmax là của miền `clk_sys` ở góc Slow 85C; slack dương nghĩa là đạt ràng buộc 40 MHz.", size=9)
    b.p("Số liệu đã có từ các IP lẻ (cùng Quartus 24.1, đo trên EP4CE115F29C7 của board cũ trước D107, chưa đo lại trên EP4CE22F17C6; `results/syn_fpga/ip_summary.csv`): Ibex + cầu 5354 LE, 2009 FF, 0 M9K, **Fmax 45,2 MHz** (ràng buộc 50 MHz); "
        "`axi_mem` làm SRAM 64 KB: 151 LE, 64 M9K, Fmax 141,5 MHz; `axi_mem` làm ROM: 106 LE, Fmax 320 MHz. Đây là số của từng khối, không phải của cả SoC.", size=9)

    # =================================================================================================================
    b.h1("Nạp FPGA", D)
    b.p("Nạp vào SRAM cấu hình của FPGA qua JTAG: nhanh, mất khi tắt nguồn. Cách giữ lại sau khi tắt nguồn (EPCS) ở mục 4.4.")
    b.h2("Chuẩn bị board", D)
    b.steps([
        "Cắm nguồn 12 V, cắm cáp USB A → mini-USB từ PC vào cổng USB-Blaster của board.",
        "Bật công tắc nguồn của board. DE0-Nano không có công tắc RUN/PROG: nạp JTAG trực tiếp qua cổng mini-USB.",
        "Đặt SW[0] theo mục đích (xem mục 7.1): **1** ở lại bộ nạp UART để nạp chương trình qua PC; **0** chạy ứng dụng nhúng nếu ROM có ứng dụng hợp lệ (bitstream `soc_40_demo`); nếu không có thì vẫn vào bộ nạp.",
        "Kiểm tra cáp: chạy `jtagconfig`; phải thấy USB-Blaster và EP4CE22.",
    ])
    b.h2("Bằng Quartus Programmer (giao diện)", D)
    b.p("Mở Programmer: `quartus_pgmw` (hoặc từ Quartus: Tools → Programmer). Cửa sổ chính có khung Hardware Setup, ô Mode, danh sách tệp, các nút bên trái.")
    b.steps([
        "Nhấn **Hardware Setup…** (góc trên trái). Trong tab Hardware Settings, ô *Currently selected hardware* chọn **USB-Blaster [x-y]**; nhấn Close. Nếu danh sách trống: xem mục 11.",
        "Ô **Mode** chọn **JTAG**.",
        "Nhấn **Add File…**, chọn `fpga/de0-nano/synth_soc/out_soc_40_dev/soc_40_dev.sof` (hoặc `soc_40_demo.sof`).",
        "Trong bảng danh sách, đánh dấu ô **Program/Configure** của dòng tệp (thiết bị hiển thị là EP4CE22).",
        "Nhấn **Start**. Thanh **Progress** chạy tới 100 % (Successful) trong vài giây; cửa sổ Messages báo cấu hình thành công.",
    ])
    b.p("Mong đợi trên board sau khi nạp: nếu SoC khởi động đúng thì LED[7] sáng (SoC ra khỏi reset). "
        "Không có gì hiện lên VGA hay màn hình LCD ở giai đoạn 1. Điều này chưa được xác nhận trên board.")
    b.h2("Bằng dòng lệnh", D)
    b.code('''source env.sh
quartus_pgm -l                              # liệt kê cáp, ví dụ: 1) USB-Blaster [1-2]
jtagconfig                                  # thấy chip trên chuỗi JTAG
quartus_pgm -c USB-Blaster -m JTAG -o "p;fpga/de0-nano/synth_soc/out_soc_40_dev/soc_40_dev.sof"''')
    b.p("Nếu tên cáp in ra khác `USB-Blaster` (có thêm `[1-2]`), dùng đúng chuỗi đó sau `-c`, đặt trong dấu nháy. Mong đợi cuối lệnh: dòng "
        "`Info: Quartus Prime Programmer was successful. 0 errors` (dạng thông điệp dự kiến theo Quartus; chưa chạy).")
    b.note("warn", "Nạp xong, SoC chạy lại từ đầu theo reset của bitstream. Nếu muốn thấy banner đầu tiên, hãy mở terminal UART **trước** khi nạp; hoặc nhấn KEY[0] sau khi mở terminal.")
    b.h2("Giữ bitstream sau khi tắt nguồn (EPCS, tùy chọn)", D)
    b.p("DE0-Nano có flash cấu hình nối tiếp (EPCS16) cho chế độ AS: bitstream nạp vào đó sẽ tự nạp lại mỗi lần bật nguồn. Cần tệp `.pof` "
        "(Quartus: File → Convert Programming Files; Programming file type = POF, Configuration device = EPCS16, nạp từ `.sof`), "
        "nạp `.pof` bằng Programmer ở chế độ **Active Serial Programming**, rồi cấp nguồn lại. "
        "Các bước và tên thiết bị cần đối chiếu DE0-Nano User Manual.")
    b.note("tbc", "**Repo chưa có** thiết kế, tệp `.pof` hay script cho đường AS/EPCS (không tìm thấy `*.pof` hay `*.cdf`). Đây chỉ là hướng dẫn tổng quát của Quartus, chưa được thử với dự án này.")

    # =================================================================================================================
    b.h1("Giao diện trên board", R)
    b.p("Nguồn: `rtl/chip_de0nano/chip_de0nano.sv` và `fpga/de0-nano/DE0_Nano_pins.qsf`. Mọi chân I/O là 3,3 V LVTTL.")
    b.table(["Đầu vào/ra board", "Chân FPGA", "Nối tới SoC", "Ý nghĩa với người dùng"], [
        ["`KEY[0]`", "PIN_J15", "Reset nguồn (mức thấp khi nhấn), cùng PLL locked", "**Nhấn = reset SoC**; nhả = SoC khởi động lại, bootloader chạy lại"],
        ["`KEY[1]`", "PIN_E1", "`gpio_in[4]` (nhấn = 1)", "Nút bấm cho firmware người dùng; selftest không dùng"],
        ["`SW[3:1]`", "T8, B9, M15", "`gpio_in[3:1]`", "Công tắc DIP cho firmware người dùng"],
        ["`SW[0]`", "PIN_M1", "`gpio_in[0]` và `boot_sel_i`", "**Chọn khởi động**: 0 = chạy ứng dụng nhúng nếu hợp lệ; 1 = vào bộ nạp"],
        ["`LED[6:0]`", "A15, A13, B13, A11, D1, F3, B1", "`gpio_out[6:0]`", "LED do firmware điều khiển qua GPIO"],
        ["`LED[7]`", "PIN_L3", "`rst_sys_no` (mức cao khi hết reset)", "**Sáng khi SoC đang chạy**; tắt khi đang giữ reset (nhấn KEY[0], watchdog, reset mềm)"],
        ["`UART_RXD`", "PIN_C3 (GPIO_0[1])", "`uart_rx_i`", "Tùy chọn: dữ liệu từ module USB-UART ngoài (3,3 V) vào SoC"],
        ["`UART_TXD`", "PIN_D3 (GPIO_0[0])", "`uart_tx_o`", "Tùy chọn: dữ liệu từ SoC ra module USB-UART ngoài"],
        ["`CLOCK_50`", "PIN_R8", "PLL → `clk_sys`", "Dao động 50 MHz của board"],
    ], [2.5, 2.4, 4.7, 7.0], size=8.5)
    b.p("UART không có flow control. DE0-Nano không có cổng UART, Ethernet, VGA, SD trên board; SDRAM chưa được dùng ở giai đoạn 1; "
        "các chân không dùng được đặt là đầu vào ba trạng thái có pull-up yếu (`RESERVE_ALL_UNUSED_PINS` trong `synth_soc/run.sh`).")
    b.note("warn", "SW[0] vừa là bit `gpio_in[17]` vừa chọn khởi động. Bootloader chỉ đọc nó **một lần lúc reset**; đổi SW[0] sau đó không có tác dụng cho tới lần reset sau (nhấn KEY[0]).")

    # =================================================================================================================
    b.h1("Nạp và quan sát qua JTAG", R)
    b.p("Đây là đường chính trên DE0-Nano (board không có cổng UART): chỉ cần cáp USB của USB-Blaster. Cầu `sysdbg_dtm` + `dmi_axi` "
        "đọc/ghi bus AXI qua `sld_virtual_jtag` (D108, D109). Đã chạy trên board ngày 2026-12-22 (`results/board/de0nano_jtag_selftest_2026-12-22.txt`).")
    b.code('''source env.sh
quartus_pgm -c USB-Blaster -m jtag -o "p;fpga/de0-nano/synth_soc/out_soc_40_dev/soc_40_dev.sof"
python3 sw/pc_app/jtag_tool.py idcode                                  # IDCODE 0x15d17db3, SYSCTRL 0x53595343
python3 sw/pc_app/jtag_tool.py load build/fw_40000000hz/selftest.elf --console 8''')
    b.table(["Lệnh", "Ý nghĩa"], [
        ["`idcode`", "Đọc IDCODE, `dmstatus` và ID của SYSCTRL qua bus"],
        ["`rd`, `wr`", "Đọc hoặc ghi word trên bus (địa chỉ căn 4 byte)"],
        ["`load <elf>`", "Giữ CPU, reset hệ thống, ghi ảnh vào SRAM, đọc lại kiểm, bàn giao cho bootloader rồi thả CPU"],
        ["`console --elf <elf>`", "Đọc bộ đệm console `jcons` trong SRAM (firmware dựng với `CONSOLE=jtag`, mặc định)"],
        ["`reset`", "Phát `ndmreset` (`--hold`: giữ CPU)"],
    ], [4.0, 12.6], size=9)
    b.note("warn", "Bitstream nạp bằng `quartus_pgm -m jtag` mất khi tắt nguồn: cấp điện lại thì nạp lại. Chỉ một chương trình "
           "dùng cáp một lúc: đóng Programmer, SignalTap trước khi chạy `jtag_tool.py`.")

    # =================================================================================================================
    b.h1("Console UART", R)
    b.h2("Cài đặt terminal", D)
    b.table(["Thông số", "Giá trị"], [
        ["Tốc độ", "115200 baud"], ["Khung", "8 bit dữ liệu, không parity, 1 bit stop (8N1)"],
        ["Điều khiển luồng", "Không (tắt cả RTS/CTS và XON/XOFF)"], ["Cổng", "`/dev/ttyUSB0` (xem `dmesg | tail` sau khi cắm bộ chuyển)"],
    ], [4.0, 12.6], size=9)
    b.code('''picocom -b 115200 /dev/ttyUSB0                       # thoát: Ctrl-A rồi Ctrl-X
screen /dev/ttyUSB0 115200                           # thoát: Ctrl-A rồi K
python3 -m serial.tools.miniterm /dev/ttyUSB0 115200 # thoát: Ctrl-]''')
    b.note("warn", "Chỉ một chương trình giữ cổng nối tiếp một lúc. Đóng terminal trước khi chạy `boot_tool.py`, và ngược lại.")
    b.h2("Banner khởi động", V)
    b.p("Bootloader (`fw/boot/bootloader.c`) in ba dòng rồi bắt đầu gửi ký tự `C`. Văn bản dưới đây là nội dung đã quan sát ở đầu ra UART trong mô phỏng SoC "
        "(bench `top_fpga`, `dev`, test `test_ts1_banner`, SW[0] = 1, ROM `rom_dev.hex`); mô phỏng dùng baud cao hơn (1 562 500) cho nhanh, nội dung văn bản giống; trên board thật là 115 200 8N1 ở clk 40 MHz:")
    b.code(r'''\r\nsvp-boot 1\r\nreset: por\r\nuart\r\nC''', "Nội dung byte (\\r\\n là xuống dòng)")
    b.code('''
svp-boot 1
reset: por
uart
C''', "Cách hiện trên terminal")
    b.p("Test chỉ khẳng định có chuỗi `svp-boot 1` và byte `C`; các dòng còn lại lấy từ log mô phỏng đã quan sát (ghi trong nhật ký phiên 08, không lưu vào `results/`) và khớp với mã bootloader. "
        "Với ROM demo và SW[0] = 0 banner kết thúc bằng `app` thay vì `uart` (xem mục 7.3).", size=9)
    b.p(f"**[{D}]** Việc thấy đúng các dòng này trên terminal thật chưa được kiểm; nếu baud lệch (mục 11) sẽ thấy ký tự rác.")
    b.h2("Ý nghĩa từng dòng và ký tự 'C'", R)
    b.table(["Dòng", "Ý nghĩa"], [
        ["`svp-boot 1`", "Tên và phiên bản giao thức bộ nạp"],
        ["`reset: por`", "Lý do reset, đọc từ `SYSCTRL.RESET_CAUSE`: `por` = bật nguồn hoặc nhấn KEY[0]; `wdt` = watchdog; `sw` = reset mềm (`SOFT_RESET`); `dm` = yêu cầu debug (`ndmreset`). Có thể in nhiều lý do cách nhau bằng dấu cách; `none` nếu không có cờ nào"],
        ["`uart`", "Bộ nạp UART đang chờ ảnh. Các dòng khác có thể thay thế: `app` (sẽ chạy ứng dụng nhúng), `no app` (không có ứng dụng hợp lệ, sau đó vẫn vào `uart`), `jtag` (nhận bàn giao JTAG), `jtag entry bad`"],
        ["`C` (lặp mỗi 250 ms)", "Ký tự (0x43) báo \"sẵn sàng nhận ảnh\": gửi ngay khi vào bộ nạp rồi mỗi 250 ms. `boot_tool.py` chờ đúng byte này (tối đa 30 s) rồi bắt đầu gửi header. Văn bản của board không chứa chữ `C` hoa nào khác để PC không nhầm"],
    ], [3.6, 13.0], size=9)
    b.p("Trên terminal sẽ thấy một hàng `CCCCCCC…` dài ra theo thời gian khi đang chờ; dừng khi board nhận được header hợp lệ.")

    # =================================================================================================================
    b.h1("Các chế độ khởi động", R)
    b.h2("Chọn chế độ khi reset", R)
    b.p("Bootloader quyết định **một lần sau mỗi reset** (`main()` trong `fw/boot/bootloader.c`), theo thứ tự ưu tiên:")
    b.table(["Điều kiện (kiểm theo thứ tự)", "Kết quả", "Dòng in"], [
        ["`SCRATCH0` = JTAG_HANDOFF (`0x4A544147`) và `SCRATCH1` là địa chỉ hợp lệ, căn 4, trong cửa sổ", "Nhảy tới địa chỉ trong `SCRATCH1`", "`jtag`"],
        ["`SCRATCH0` = JTAG_HANDOFF nhưng `SCRATCH1` sai", "Rơi xuống bộ nạp UART", "`jtag entry bad`, `uart`"],
        ["SW[0] = 0 **và** `SCRATCH0` ≠ STAY_LOADER (`0x4C4F4144`) **và** ROM có ứng dụng hợp lệ", "Chạy ứng dụng nhúng", "`app`"],
        ["SW[0] = 0, không có ứng dụng hợp lệ", "Vào bộ nạp UART", "`no app`, `uart`"],
        ["SW[0] = 1 (hoặc `SCRATCH0` = STAY_LOADER)", "Vào bộ nạp UART", "`uart`"],
    ], [8.2, 4.6, 3.8], size=9)
    b.p("`SCRATCH0` được xóa sau khi đọc, nên cờ chỉ có tác dụng một lần. Hành vi chọn nguồn đã được kiểm bằng mô phỏng ở hai trường hợp (xem 7.2 và 7.3).")

    b.h2("Chế độ (a): bộ nạp UART (SW[0] = 1)", V)
    b.p("Dùng khi phát triển: nạp một chương trình từ PC vào SRAM rồi chạy. Mô phỏng SoC đã chứng minh luồng này (Phụ lục B): "
        "bench `dev` test `test_ts2_load_selftest` nạp `selftest.elf` bản mở rộng bằng đúng giao thức và thấy `SELFTEST PASS`; `test_ts3_block_nak_retry` làm hỏng một khối, board NAK rồi nhận lại; "
        "`test_ts4_bad_magic` gửi header sai magic, board trả CAN. **Chưa thử với cổng UART thật.**")
    b.steps([
        "Đặt **SW[0] = 1**, nhấn rồi nhả **KEY[0]** (reset). Đóng mọi terminal đang mở cổng UART.",
        "Chạy lệnh nạp (xem dưới). Công cụ in thông tin ảnh rồi `chờ board (nhấn reset nếu cần)...`.",
        "Nếu board chưa ở bộ nạp, nhấn KEY[0] trong vòng 30 s để board in banner và gửi `C`.",
        "Công cụ gửi header, các khối 256 byte, END; thanh tiến độ `N/M byte` chạy; khi xong in `xong: ...` và ứng dụng bắt đầu chạy.",
        "Muốn xem đầu ra của ứng dụng ngay, thêm `--monitor <giây>`; hoặc mở picocom sau khi nạp xong.",
    ])
    b.p("Với bitstream `soc_40_dev` dùng ảnh dựng cùng `SYS_CLK_HZ=40000000` (xem mục 3.1):")
    b.code('''python3 sw/pc_app/boot_tool.py load build/fw_40000000hz/selftest.elf --port /dev/ttyUSB0 --monitor 5''')
    b.table(["Tùy chọn", "Mặc định", "Ý nghĩa"], [
        ["`image`", "(bắt buộc)", "`.elf` (lấy địa chỉ nạp và entry từ ELF) hoặc `.bin`"],
        ["`--port`", "(bắt buộc)", "Cổng nối tiếp, ví dụ `/dev/ttyUSB0`"],
        ["`--baud`", "115200", "Phải khớp baud firmware"],
        ["`--addr`, `--entry`", "ELF: từ tệp; `.bin`: `0x10000000`, entry = addr + `0x80`", "Địa chỉ nạp và nhảy tới"],
        ["`--ready-timeout`", "30 s", "Thời gian chờ ký tự `C`"],
        ["`--monitor N`", "0", "In đầu ra của ứng dụng N giây sau khi nạp"],
        ["`-v`", "tắt", "Hiện log chi tiết (NAK, hủy phiên)"],
    ], [3.6, 5.4, 7.6], size=9)
    b.p("Đầu ra dự kiến của công cụ (dạng chuỗi theo mã `boot_tool.py`; số cụ thể phụ thuộc ảnh):", keep=True)
    b.code('''ảnh <N> byte, nạp tại 0x10000000, entry 0x10000080, crc32 0x........
chờ board (nhấn reset nếu cần)...
<N>/<N> byte
xong: <số khối> lượt gửi khối, 0 NAK, 0 lần thử lại phiên

selftest start
sysctrl_id: ok
...''', "Minh họa dự kiến; giá trị trong <> điền khi chạy")
    b.h3("Giao thức nạp (tóm tắt)", R)
    b.p("Nguồn: `docs/system/boot_spec.md` mục giao thức nạp UART, `fw/common/boot_proto.yml`, `sw/pc_app/boot_tool.py`. Số nhiều byte trên dây là little-endian.")
    b.table(["Pha", "PC gửi", "Board trả", "Ghi chú"], [
        ["Chờ", "—", "`C` mỗi 250 ms", "PC đợi `C`"],
        ["Header", "24 byte: magic `SVBT`, load_addr, entry, length, image_crc32, header_crc32", "`ACK` hoặc `CAN` + mã lỗi", "header_crc32 là CRC32 của 20 byte đầu"],
        ["Khối (lặp)", "`STX`, seq (1 byte), len (2 byte), dữ liệu ≤ 256 byte, CRC32 của seq+len+dữ liệu", "`ACK`+seq hoặc `NAK`+seq", "Sai CRC hoặc seq: NAK, PC gửi lại; trùng seq: ACK lại, không ghi lại"],
        ["Kết thúc", "`END` (0x04)", "`ACK`, rồi chuỗi `GO`", "Board tính lại CRC32 toàn ảnh trên bộ nhớ rồi nhảy tới entry"],
    ], [2.0, 6.6, 3.8, 4.2], size=8.5)
    b.p("Mã điều khiển: `STX` 0x02, `END` 0x04, `ACK` 0x06, `NAK` 0x15, `CAN` 0x18, `C` 0x43. Thời gian chờ giữa hai byte: 2 s. 8 lần NAK liên tiếp: board hủy phiên bằng `CAN 8`. PC thử lại cả phiên tối đa 3 lần.")
    b.h3("Thông báo lỗi và cách xử lý", R)
    b.table(["Mã", "Tên", "Ý nghĩa", "Cách xử lý"], [
        ["1", "ERR_MAGIC", "Magic header sai", "Thường do nhiễu đường truyền hoặc baud sai; thử nạp lại"],
        ["2", "ERR_HDR_CRC", "CRC header sai", "Như trên"],
        ["3", "ERR_RANGE", "Đoạn nạp ngoài cửa sổ SRAM, đè vùng BootRam (2 KB trên cùng của SRAM), hoặc load_addr không căn 4", "Lỗi ảnh/cấu hình: ELF phải liên kết bằng `link_sram.ld` (vùng `0x1000_0000`). Công cụ báo lỗi ngay, không thử lại"],
        ["4", "ERR_LENGTH", "length = 0 hoặc lớn hơn cửa sổ lớn nhất", "Ảnh rỗng hoặc quá lớn (cửa sổ nạp 63 488 byte); báo ngay"],
        ["5", "ERR_ENTRY", "entry ngoài ảnh hoặc không căn 4", "Kiểm `--entry` hoặc `e_entry` của ELF; báo ngay"],
        ["6", "ERR_IMG_CRC", "CRC toàn ảnh sai", "Bộ nhớ ghi sai hoặc nhiễu; công cụ tự thử lại phiên"],
        ["7", "ERR_TIMEOUT", "Chờ byte quá 2 s", "Dây UART lỏng, PC dừng gửi; nạp lại"],
        ["8", "ERR_SEQ", "8 khối lỗi liên tiếp", "Đường truyền nhiễu hoặc baud lệch; kiểm dây và `--baud`"],
    ], [1.0, 2.8, 6.0, 6.8], size=8.5)
    b.p("Thông báo ở PC: `LỖI: nạp thất bại sau 3 phiên: ...` hoặc `LỖI: board từ chối ảnh (...)`; `board không gửi 'C' (đang ở bộ nạp chưa? SW[0], reset, dây UART)` nếu quá `--ready-timeout`.")

    b.h2("Chế độ (b): ứng dụng nhúng trong ROM (SW[0] = 0)", V)
    b.p("Dùng bitstream `soc_40_demo` (ROM dựng từ `rom_demo.hex`: bootloader + ứng dụng `selftest` nhúng). Không cần PC ngoài một terminal để xem kết quả. "
        "Bench `demo` đã chạy hai test PASS: `test_ts5_embedded_app` (SW[0] = 0 chạy thẳng ứng dụng nhúng, in toàn bộ selftest mở rộng và `SELFTEST PASS`, không có `FAIL`) và "
        "`test_ts6_sw17_stays_in_loader` (SW[0] = 1 vẫn ở bộ nạp, không chạy `selftest`).")
    b.steps([
        "Nạp `soc_40_demo.sof` (mục 4).",
        "Đặt SW[0] = 0, nhấn KEY[0] để reset.",
        "Mở terminal 115200 8N1: thấy banner (với dòng `app`), rồi ngay sau đó đầu ra selftest và `SELFTEST PASS`.",
    ])
    b.code(r'''\r\nsvp-boot 1\r\nreset: por\r\napp\r\n''', "Banner quan sát trong mô phỏng với ứng dụng nhúng (\\r\\n là xuống dòng); sau đó là đầu ra selftest ở mục 7.5")
    b.code('''
svp-boot 1
reset: por
app

selftest start
...
SELFTEST PASS''', "Cách hiện trên terminal (giữa là các dòng mục kiểm, xem 7.5)")
    b.p("Nếu ROM không có ứng dụng hợp lệ (bitstream `soc_40_dev`) thì với SW[0] = 0 banner có `no app` rồi `uart`: vẫn vào bộ nạp.", size=9)

    b.h2("Chế độ (c): bàn giao JTAG và STAY_LOADER", R)
    b.p("Hai cơ chế dành cho công cụ debug: (1) **STAY_LOADER**: phần mềm ghi `0x4C4F4144` vào `SYSCTRL.SCRATCH0` rồi reset mềm; lần khởi động sau bootloader ở lại bộ nạp UART dù SW[0] = 0 (hữu ích để thoát khỏi ứng dụng nhúng mà không đổi công tắc). "
        "(2) **JTAG_HANDOFF** (`0x4A544147`): ảnh đã được ghi vào SRAM qua JTAG, `SCRATCH1` là entry, bootloader nhảy tới đó. Cả hai chỉ có tác dụng một lần.")
    b.note("tbc", "Công cụ phía PC là `sw/pc_app/jtag_tool.py load` (xem mục nạp qua JTAG); đã chạy trên board ngày 2026-12-22 (`results/board/`).")

    b.h2("Chế độ (d): selftest", V)
    b.p("`selftest` (`fw/apps/selftest/main.c`) in một dòng `<tên>: ok` hoặc `<tên>: FAIL` cho mỗi mục, cuối cùng `SELFTEST PASS` chỉ khi mọi mục `ok`, sau đó CPU dừng ở `wfi`. "
        "Chạy được từ SRAM (nạp qua UART) hoặc nhúng ROM.")
    b.table(["Mục", "Kiểm gì", "Trạng thái"], [
        ["`sysctrl_id`", "`SYSCTRL.ID` = `0x53595343` (\"SYSC\"); in `id`, `version`, `target`, `boot_mode`", "Mô phỏng SoC"],
        ["`sram`", "Mẫu 0, 1, AA, 55, địa chỉ-trong-địa chỉ trên 4 KB SRAM; bit chạy; ghi byte và nửa word", "Mô phỏng SoC"],
        ["`timer`", "Một lần đếm 1000 tick 1 µs = 1 ms đo bằng `mcycle`, sai số ±10 %; in `1ms: cycles=.. expect~..`", "Mô phỏng SoC"],
        ["`cluster_id`", "`SHA256_CLUSTER.ID` = `0x53484132` (\"SHA2\"); in `cluster_cfg`", "Mô phỏng SoC"],
        ["`sha256_abc`", "SHA-256(\"abc\") đường CPU = `ba7816bf…f20015ad` (NIST FIPS 180-4)", "Mô phỏng SoC"],
        ["`sha256_448bit`", "Chuỗi 56 byte NIST hai block = `248d6a61…19db06c1`", "Mô phỏng SoC"],
        ["`dma_abc`, `dma_301`, `dma_1001`", "DMA đọc SRAM đẩy vào cụm SHA-256, độ dài 3, 301, 1001 byte; kiểm cờ, BYTES_DONE, digest khớp `hashlib`", "Mô phỏng SoC"],
        ["`dma_irq`", "Như `dma_abc` nhưng chờ bằng ngắt (INTMAP nguồn 6, `mcause` = 0x80000016)", "Mô phỏng SoC"],
        ["`irq_soft`", "Ngắt phần mềm qua `INTMAP.SW_IRQ`, `mcause` = 0x80000003", "Mô phỏng SoC"],
        ["`irq_timer64`", "Ngắt timer 64 bit, `mcause` = 0x80000007", "Mô phỏng SoC"],
        ["`irq_intmap_timer`", "Ngắt TIMER0 qua INTMAP nguồn 2, `mcause` = 0x80000012", "Mô phỏng SoC"],
        ["`gpio`", "Ghi `DATA_OUT`, `OUT_SET/CLR/TGL`, đọc lại `DATA_OUT_RB`; **không kiểm gpio_in**; in `gpio_num_out`", "Mô phỏng SoC"],
    ], [3.8, 9.8, 3.0], size=8.5)
    b.note("info", "Cột trạng thái: toàn bộ 12 mục của bản `selftest` mở rộng (D103) đã in `ok` và kết thúc bằng `SELFTEST PASS` trên SoC mô phỏng "
           "(test `test_ts2_load_selftest` nạp qua UART và `test_ts5_embedded_app` nhúng ROM; `results/sim/top_fpga/summary.csv`: bench `dev` 4 PASS, bench `demo` 2 PASS). "
           "Đây là mô phỏng RTL, không phải board: các số đo thời gian (mục `timer`) và baud khác trên board.")
    b.p("Đầu ra đã quan sát trong mô phỏng SoC (các dòng `<tên>: ok` và dòng số liệu thật; mô phỏng chạy clk 50 MHz nên `1ms: cycles=50016`; trên board 40 MHz dự kiến khoảng 40 000; "
        "bốn dòng `id/version/target/boot_mode` in giá trị theo phần cứng, chưa ghi lại nên để `<..>`):", keep=True)
    b.code('''
selftest start
  id=0x53595343
  version=0x<..>
  target=0x<..>
  boot_mode=0x<..>
sysctrl_id: ok
sram: ok
  1ms: cycles=50016 expect~50000 count=1000
timer: ok
  cluster_id=0x53484132
  cluster_cfg=0x0a030404
cluster_id: ok
sha256_abc: ok
sha256_448bit: ok
dma_abc: ok
dma_301: ok
dma_1001: ok
dma_irq: ok
irq_soft: ok
irq_timer64: ok
irq_intmap_timer: ok
  gpio_num_out=0x00000020
gpio: ok
SELFTEST PASS''', "Đầu ra selftest quan sát trong mô phỏng SoC (nhật ký phiên 08); dòng <..> chưa ghi lại")
    b.p("Dòng `FAIL` kèm các dòng thụt lề cung cấp giá trị thanh ghi để chẩn đoán (ví dụ `meta`, `len`, `digest`, `dma_status`). Cuối cùng là `SELFTEST FAIL`.")

    # =================================================================================================================
    b.h1("Dùng bộ tăng tốc SHA-256 từ firmware", R)
    b.p("Hai đường đưa dữ liệu vào cụm SHA-256 từ firmware người dùng; ví dụ lấy từ `fw/apps/selftest/main.c`. Offset thanh ghi: Phụ lục A, định nghĩa trong `sw/include/sha256_cluster_regs.h`; "
        "địa chỉ cơ sở trong `fw/common/soc_map.h`.")
    b.h2("Đường CPU (cửa sổ cluster `0x4000_7000`)", V)
    b.p("CPU ghi từng word vào `CPU_DATA` kèm `CPU_MSG_CTRL` (SOF, LAST, số byte hợp lệ ở word cuối), rồi đọc kết quả từ FIFO kết quả. Mục `sha256_abc` và `sha256_448bit` dùng đường này và đã chạy trong mô phỏng SoC.")
    b.code('''#include "sha256_cluster_regs.h"
#include "soc_map.h"
#include "mmio.h"
#define CL(off) (CLUSTER_BASE + (off))

/* 1. Cấu hình: reset mềm, bật, nguồn CPU (src_sel = 1) */
wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_SOFT_RST_MASK);
wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_EN_MASK | SHA256_CLUSTER_CTRL_SRC_SEL_MASK);
wr32(CL(SHA256_CLUSTER_ERR_FLAGS_OFFSET), 0xFu);        /* w1c: xóa cờ lỗi */
wr32(CL(SHA256_CLUSTER_CPU_MSG_ID_OFFSET), 0x1234u);

/* 2. Với mỗi word của message (byte đầu ở bit 31:24); chờ còn chỗ trong FIFO */
while ((rd32(CL(SHA256_CLUSTER_CPU_FIFO_LVL_OFFSET)) & SHA256_CLUSTER_CPU_FIFO_LVL_FREE_MASK) == 0) { }
wr32(CL(SHA256_CLUSTER_CPU_MSG_CTRL_OFFSET), ctrl);     /* SOF ở word đầu, LAST ở word cuối, LAST_KEEP = số byte hợp lệ */
wr32(CL(SHA256_CLUSTER_CPU_DATA_OFFSET), word);

/* 3. Chờ kết quả, đọc META (lấy phần tử ra khỏi FIFO), độ dài và 8 word digest */
while (rd32(CL(SHA256_CLUSTER_STATUS_OFFSET)) & SHA256_CLUSTER_STATUS_RES_EMPTY_MASK) { }
uint32_t meta = rd32(CL(SHA256_CLUSTER_RES_META_OFFSET));
for (int i = 0; i < 8; i++)
  dig[i] = rd32(CL(SHA256_CLUSTER_RES_DIGEST0_OFFSET) + 4u * i);''', "Trích và rút gọn từ sha_cpu và sha_result trong fw/apps/selftest/main.c")
    b.p("Digest đọc ra là 8 word, word 0 là 4 byte đầu của digest (big-endian). Với \"abc\": `ba7816bf 8f01cfea 414140de 5dae2223 b00361a3 96177a9c b410ff61 f20015ad`.")
    b.h2("Đường DMA (thanh ghi `0x5001_0000`)", V)
    b.p("DMA đọc message trong bộ nhớ (SRAM) và đẩy vào cụm SHA-256 qua AXI4-Stream (cụm đặt `src_sel = 0`). Kết quả vẫn lấy từ FIFO kết quả của cụm. "
        "Mục `dma_abc`, `dma_301`, `dma_1001`, `dma_irq` của selftest dùng đường này và đã PASS trong mô phỏng SoC (chưa chạy trên board).")
    b.code('''#define DMA(off) (DMA_BASE + (off))        /* 0x5001_0000 */
wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_SOFT_RST_MASK);
wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_EN_MASK);   /* nguồn AXIS */
wr32(DMA(DMA_SRC_ADDR_OFFSET), (uint32_t)(uintptr_t)msg);            /* địa chỉ message */
wr32(DMA(DMA_LEN_OFFSET), len);                                       /* số byte */
wr32(DMA(DMA_TUSER_LO_OFFSET), tuser_lo);                             /* frame_id, stream_id, mode, hmac, keyslot */
wr32(DMA(DMA_TUSER_HI_OFFSET), tuser_hi);
wr32(DMA(DMA_CTRL_OFFSET), DMA_CTRL_START_MASK);
while (!(rd32(DMA(DMA_STATUS_OFFSET)) & DMA_STATUS_DONE_MASK)) { }   /* hoặc chờ ngắt DMA */
/* rồi đọc kết quả từ FIFO kết quả của cụm như ở đường CPU */''', "Rút gọn từ dma_hash trong fw/apps/selftest/main.c")
    b.p("Ghép `tuser`: `frame_id` ở `tuser[52:21]`, `stream_id` ở `[20:5]`; selftest dùng `tuser_lo = (frame_id << 21) | (stream_id << 5)` và `tuser_hi = frame_id >> 11` (mode FILE = 0, không HMAC, keyslot 0). Chi tiết ở `docs/system/soc_spec.md` mục `tuser`.")
    b.h2("Bản đồ địa chỉ và ngắt dành cho người viết firmware", R)
    b.table(["Vùng", "Địa chỉ", "Ghi chú"], [
        ["ROM", "`0x0000_0000`", "Chỉ đọc; 16 KB; vùng bootloader 4 KB đầu"],
        ["SRAM", "`0x1000_0000` … `0x1000_3FFF`", "16 KB; chương trình nạp qua UART nằm ở `0x1000_0000`; 2 KB cuối dành cho bootloader"],
        ["UART0 / GPIO / TIMER", "`0x4000_0000` / `_1000` / `_2000`", "Cửa sổ 4 KB mỗi ngoại vi"],
        ["SYSCTRL / SHA-256 / INTMAP", "`0x4000_6000` / `_7000` / `_8000`", "Cửa sổ 4 KB"],
        ["DMA", "`0x5001_0000`", "Slave AXI riêng, 64 KB"],
        ["Địa chỉ không ánh xạ", "—", "Truy cập trả lỗi bus (`DECERR`/`SLVERR`); SDRAM chưa có"],
    ], [4.2, 5.2, 7.2], size=9)
    b.p("Ngắt: bật nguồn ở `INTMAP.ENABLE`, bật bit `mie[16+n]` và `mstatus.MIE`; xóa cờ tại nguồn (w1c) trong trình xử lý. Trình xử lý khai báo `__attribute__((interrupt))` với tên `isr_fastN` như trong `selftest`.")

    # =================================================================================================================
    b.h1("Viết và nạp chương trình riêng", D)
    b.p("Dùng khung có sẵn trong `fw/`: `crt0.S` (khởi động, bảng vector, `mtvec`), `link_sram.ld` (liên kết vào SRAM `0x1000_0000`), thư viện `fw/lib` "
        "(`uart`, `timer`, `crc32`, `mmio.h`, `trap`). Quy trình sau theo cấu trúc `fw/Makefile`, chưa thử với chương trình ngoài `selftest`.")
    b.steps([
        "Tạo thư mục ứng dụng, ví dụ `fw/apps/hello/main.c`, với `main()` gọi `uart_init()` rồi `uart_puts(\"hello\\r\\n\")`; dùng `#include \"uart.h\"` và `\"soc_map.h\"`.",
        "Thêm quy tắc dựng cho ứng dụng vào `fw/Makefile` theo mẫu `selftest.elf` (cùng `COMMON`, `link_sram.ld`, `CFLAGS`). Lưu ý: tệp này hiện chưa có quy tắc tổng quát cho ứng dụng thứ hai.",
        "Dựng: `make -C fw OUT=$PWD/build/fw_40000000hz SYS_CLK_HZ=40000000` (cùng giá trị clock với bitstream đã nạp). Kết quả ở `build/fw_40000000hz/`.",
        "Nạp ở chế độ bộ nạp UART (SW[0] = 1): `python3 sw/pc_app/boot_tool.py load build/fw_40000000hz/<ứng dụng>.elf --port /dev/ttyUSB0 --monitor 5`.",
    ])
    b.note("warn", "Ảnh phải nằm trong SRAM ở dải nạp được (`0x1000_0000` đến trước vùng BootRam 2 KB cuối SRAM) và entry căn 4 byte. Vượt dải sẽ bị bộ nạp từ chối với mã `ERR_RANGE`.")
    b.p("Mọi chương trình nạp qua UART mất khi reset hoặc tắt nguồn; nhúng vào ROM đòi dựng lại bitstream (`rom_demo.hex` là mẫu, chưa có quy trình tổng quát).")

    # =================================================================================================================
    b.h1("Giai đoạn 2: xác thực video qua UDP", K)
    b.p("Mọi nội dung mục này là kế hoạch, chưa có RTL (GbE MAC, UDP, VGA, SDRAM, SD) và chưa có ứng dụng PC. Mô tả theo `docs/system/soc_spec.md`, D10, D16, D17.")
    b.h2("Luồng dữ liệu dự kiến", K)
    b.steps([
        "PC đọc video (tệp hoặc webcam 1280×720 MJPEG @30 fps, D17), giải nén, đổi sang RGB565 720p (~55 MB/s) hoặc dùng 1080p YUV420.",
        "PC chia frame thành gói UDP cổng 5000: header 24 byte + tối đa 1408 byte dữ liệu (22 block × 64 byte); gói IP 1460 byte, không phân mảnh.",
        "GbE MAC của board đẩy dữ liệu vào cụm SHA-256 theo luồng; mỗi frame chia đoạn 4 KB, băm Merkle hai tầng.",
        "Phần mềm trên Ibex nối digest frame thành chuỗi băm (`C_i`) và tính tag HMAC cho khóa nằm trong keyring (không đọc ngược ra được).",
        "Board gửi gói `RESULT` (status, digest, chain, tag) về PC và hiển thị lớp phủ VERIFIED hoặc TAMPERED trên VGA.",
    ])
    b.h2("Khung UDP dự kiến (cổng 5000, 24 byte, big-endian)", K)
    b.table(["Byte", "Trường", "Mô tả"], [
        ["0–1", "magic", "`0x5356` (\"SV\")"], ["2", "version", "1"], ["3", "type", "0 DATA, 1 CMD, 0x80 RESULT, 0x81 ACK/NACK"],
        ["4", "mode", "0 FILE, 1 720P_RGB565 (gồm webcam), 2 1080P_YUV420"], ["5", "flags", "[0] SOF, [1] EOF, [2] HMAC, [3] END_STREAM, [5:4] keyslot"],
        ["6–7", "stream_id", "ID luồng"], ["8–11", "frame_id", "Số thứ tự frame (FILE luôn 0)"], ["12–15", "offset", "Offset payload trong message"],
        ["16–19", "msg_len", "Tổng độ dài message (khi SOF = 1)"], ["20–21", "payload_len", "Độ dài payload gói này"], ["22–23", "seq", "Số thứ tự gói (mod 65536)"],
    ], [2.2, 3.2, 11.2], size=9)
    b.p("Gói kết quả `RESULT`: header, `status` (0 OK, 1 VERIFIED, 2 TAMPERED, 3 LOST, 4 ERROR), `digest` 32 B, `chain` 32 B, `tag` 32 B (chỉ ở END_STREAM). Mất gói bị đánh dấu LOST, board gửi NACK và PC gửi lại cả frame.")
    b.h2("Các chế độ dự kiến của ứng dụng PC", K)
    b.table(["Chế độ", "Nguồn dữ liệu", "Kịch bản"], [
        ["File", "Tệp bất kỳ hoặc văn bản", "Băm thuần; so với `hashlib` trên PC"],
        ["Webcam", "Webcam laptop 720p30", "SIGN: sinh `D_i`, `C_i`, tag; hiển thị trực tiếp"],
        ["Video từ tệp", "Video 720p/1080p", "SIGN rồi VERIFY với manifest"],
        ["Kiểm tra giả mạo", "Video đã bị chèn/xóa/sửa/đảo frame", "VERIFY: chuỗi `C_i` lệch từ frame bị sửa, báo TAMPERED"],
    ], [3.2, 5.4, 8.0], size=9)
    b.p("**Minh họa dự kiến, chưa có ứng dụng**: giao diện menu CLI (script `sha_soc.py` theo D16) có thể trông như sau.", keep=True)
    b.code('''SHA-SOC  v?.?   board 192.168.1.50:5000  [minh họa dự kiến]

 1) Chọn dữ liệu
      [1] 720p RGB565   [2] 1080p YUV420   [3] Tệp   [4] Văn bản   [5] Webcam
 2) Chọn kịch bản
      [1] Băm thuần   [2] SIGN   [3] VERIFY
> 5
> 2
Đang gửi từ webcam 1280x720@30 ...
 frame     digest(8 byte đầu)   chain(8 byte đầu)   trạng thái
 00000001  <giá trị>            <giá trị>           OK
 00000002  <giá trị>            <giá trị>           OK
 ...
 Tag cuối luồng: <giá trị>  (lưu vào manifest)''', "[Minh họa dự kiến — chưa có ứng dụng; <giá trị> là chỗ giữ]")

    # =================================================================================================================
    b.h1("Xử lý sự cố", D)
    b.p("Bảng triệu chứng, nguyên nhân khả dĩ và cách kiểm. Tất cả suy từ thiết kế và mã; chưa có sự cố nào được quan sát trên board thật.")
    b.table(["Triệu chứng", "Nguyên nhân khả dĩ", "Cách kiểm / xử lý"], [
        ["`jtagconfig` hoặc `quartus_pgm -l` không thấy USB-Blaster", "Chưa có udev rule; cáp lỏng hoặc board chưa bật; `jtagd` cũ treo",
         "`lsusb | grep 09fb`; cài udev rule (mục 2.3); rút cắm lại; `killall jtagd` rồi thử lại; thử cổng USB khác"],
        ["Nạp `.sof` báo lỗi", "Sai thiết bị (không phải EP4CE22); `.sof` chưa tạo xong; chuỗi JTAG nhiều thiết bị chọn nhầm",
         "Kiểm tên tệp và đường dẫn; `jtagconfig` thấy EP4CE22; chỉ định thiết bị trong chuỗi khi có nhiều thiết bị"],
        ["Terminal trắng", "Sai cổng `/dev/ttyUSB*`; TX/RX ngược hoặc cáp cần đảo; SoC đang reset (LED[7] tắt); cáp USB-UART lỗi",
         "Nhấn KEY[0] khi terminal đang mở và quan sát LED[7]; thử `/dev/ttyUSB1`; thử cáp hoặc bộ chuyển khác; kiểm KEY[0] không bị kẹt"],
        ["Ký tự lạ (rác) trên terminal", "Baud thực của board khác 115200 do ảnh nạp qua UART dựng cho clock khác với bitstream: **ảnh 50 MHz trên bitstream 40 MHz cho khoảng 92 kbit/s**",
         "Ảnh nạp qua UART phải là `build/fw_40000000hz/selftest.elf` (dựng `SYS_CLK_HZ=40000000`); kiểm `build/fw_40000000hz/config.stamp`. ROM nhúng trong `soc_40_*` do `run.sh` tự dựng đúng clock. Bitstream 50 MHz dùng firmware mặc định"],
        ["Chỉ thấy `C` lặp mãi, nạp không bắt đầu", "Bình thường nếu chưa chạy `boot_tool.py`; nếu đã chạy mà `C` vẫn lặp: terminal khác giữ cổng, hoặc `--baud` sai",
         "Đóng terminal; chạy `boot_tool.py` đúng `--port`; tăng `--ready-timeout`; nhấn KEY[0] trong lúc công cụ đang chờ"],
        ["`board không gửi 'C'`", "SW[0] = 0 và ROM có ứng dụng hợp lệ nên board đã chạy ứng dụng (banner có dòng `app`); chưa nhấn reset; sai dây",
         "Đặt SW[0] = 1, nhấn KEY[0]; xem banner: phải kết thúc bằng `uart`"],
        ["NAK liên tục / `CAN 8`", "Nhiễu đường truyền, baud lệch, cáp dài hoặc kém; PC dùng `--baud` khác firmware", "Dùng `-v` để thấy khối nào lỗi; đổi cáp; bảo đảm cùng baud và đúng clock như dòng \"Ký tự lạ\""],
        ["`CAN 3` (ERR_RANGE) hoặc `CAN 5` (ERR_ENTRY)", "ELF không liên kết bằng `link_sram.ld`, entry lệch", "Dựng bằng `fw/Makefile`; xem địa chỉ nạp công cụ in ra (phải `0x10000000`)"],
        ["Board không phản hồi sau khi đổi SW[0]", "Bootloader chỉ đọc SW[0] lúc reset", "Nhấn KEY[0] sau khi đặt công tắc"],
        ["Vào bộ nạp dù SW[0] = 0", "ROM là `rom_dev.hex` (không có ứng dụng, banner có `no app`), hoặc cờ STAY_LOADER", "Dùng bitstream `soc_40_demo`; nếu vẫn vậy, nhấn KEY[0] hoặc cắt nguồn (cờ chỉ dùng một lần)"],
        ["`SELFTEST FAIL` kèm `meta=`, `digest=` hoặc `dma_*`", "Lỗi thật trong khối tương ứng, hoặc khác biệt giữa board và mô phỏng (mọi mục đã PASS trên SoC mô phỏng; GPIO đầu vào và thời gian thật chưa kiểm)", "Chụp toàn bộ đầu ra; chạy lại sau reset; tra tên mục trong 7.5 và lệnh `make sim` tương ứng"],
    ], [3.9, 6.0, 6.7], size=8.5)

    # =================================================================================================================
    b.h1("Điểm cần xác nhận", R)
    b.p("Chỗ repo mâu thuẫn hoặc chưa rõ, ghi lại thay vì đoán.")
    b.table(["#", "Điểm", "Chi tiết và nguồn", "Cần làm"], [
        ["1", "Baud và clock trong mô phỏng", "Mô phỏng dựng firmware với `BAUD=1562500` (`dv/top_fpga/top_fpga_tests.yml`), clock mô phỏng 50 MHz; nội dung UART giống nhưng tốc độ khác board. Mô phỏng không bao quát lỗi baud do clock 40 MHz.",
         "Thêm test mức SoC với clock 40 MHz và baud 115 200"],
        ["2", "Nội dung UART không lưu trong `results/`", "`results/sim/top_fpga/summary.csv` chỉ ghi PASS/FAIL. Các dòng banner và đầu ra selftest trong tài liệu này lấy từ log mô phỏng đã quan sát (nhật ký phiên 08); test chỉ khẳng định vài chuỗi (`svp-boot 1`, `C`, `SELFTEST PASS`, không có `FAIL`).",
         "Lưu log UART trong kết quả bench"],
        ["3", "Mô phỏng `top_fpga` chạy ở commit `96d02b4-dirty`", "Các dòng PASS (dev 4 test, demo 2 test) và mutation ghi `96d02b4-dirty`, nghĩa là cây làm việc có thay đổi chưa commit lúc chạy. Dòng mutation cho S7–S12 có 5 bắt và 1 không (S10, mutant tương đương: DMA `arlen` = 0 chỉ chậm hơn, digest vẫn đúng ở mức SoC), ghi chú ở `dv/top_fpga/top_fpga_mutants.yml`.",
         "Chạy lại và ghi kết quả sau khi commit"],
        ["4", "`results/fw/summary.csv` chưa cập nhật", "Số liệu kích thước firmware trong mục 3.1 là bản 50 MHz trước D103; bản 40 MHz hiện có chỉ nằm ở `build/fw_40000000hz/` (không phải `results/`).", "Chạy `make fw` và ghi lại kết quả"],
        ["5", "Tên nút Programmer, module USB-UART", "Không có trong repo; theo hiểu biết chung về DE0-Nano và Quartus", "Đối chiếu DE0-Nano User Manual và giao diện Quartus 24.1 khi nạp lần đầu"],
        ["6", "Timing SoC ở 50 MHz", "`soc_50_dev` chưa tổng hợp; Fmax của SoC ở 40 MHz là 43,87 MHz, nên nhiều khả năng không đạt 50 MHz.", "Tổng hợp `soc_50_dev` nếu cần dùng 50 MHz"],
    ], [0.7, 3.5, 8.0, 4.4], size=8.5)

    # =================================================================================================================
    b.h1("Phụ lục A. Thanh ghi tóm tắt", R, numbered=False)
    b.p("Bảng sinh tự động lúc dựng tài liệu từ `rtl/<ip>/<ip>_regs.yml` (nguồn của `*_regs.h`). Offset tính từ địa chỉ cơ sở của khối; chi tiết bit và truy cập xem SPEC từng IP.")
    for ip, base, title in (("uart", "0x4000_0000", "UART0"), ("gpio", "0x4000_1000", "GPIO"), ("timer", "0x4000_2000", "TIMER"),
                            ("sysctrl", "0x4000_6000", "SYSCTRL"), ("sha256_cluster", "0x4000_7000", "Cụm SHA-256"),
                            ("intmap", "0x4000_8000", "INTMAP"), ("dma", "0x5001_0000", "DMA")):
        b.h3(f"{title} (cơ sở {base})", R)
        b.table(["Offset", "Thanh ghi", "Mô tả"], [[f"`{o}`", f"`{n}`", d] for o, n, d in regs_from_yml(ip)], [1.8, 4.4, 10.4], size=8)

    b.h1("Phụ lục B. Phạm vi kiểm chứng", V, numbered=False)
    b.p("Danh sách trung thực: cái gì đã có kết quả thật, ở đâu, bằng lệnh nào; và cái gì chưa chạy trên board.")
    b.h2("Đã kiểm chứng (mô phỏng và máy chủ)", V)
    b.table(["Việc", "Kết quả", "Lệnh", "Nơi lưu"], [
        ["Mô phỏng SoC, bench `dev`, 4 test (TS1 banner; TS2 nạp `selftest` mở rộng qua UART và `SELFTEST PASS`; TS3 khối hỏng bị NAK rồi nhận lại; TS4 header sai magic bị CAN)", "4 PASS, 0 FAIL (Verilator 5.054, `NumCores=4`, commit `96d02b4-dirty`)",
         "`make sim IP=top_fpga SIM=verilator CONFIG=n4` (suite `regress`); cần `make -C fw OUT=$PWD/build/fw_sim BAUD=1562500` trước", "`results/sim/top_fpga/summary.csv`"],
        ["Mô phỏng SoC, bench `demo`, 2 test (TS5 ứng dụng nhúng chạy `selftest` đầy đủ và `SELFTEST PASS`; TS6 SW[0] = 1 ở lại bộ nạp)", "2 PASS, 0 FAIL", "như trên", "như trên"],
        ["`selftest` mở rộng trên SoC mô phỏng: `sysctrl_id`, `sram`, `timer`, `cluster_id`, `sha256_abc`, `sha256_448bit`, `dma_abc`, `dma_301`, `dma_1001`, `dma_irq`, `irq_soft`, `irq_timer64`, `irq_intmap_timer`, `gpio`", "mọi mục `ok`, `SELFTEST PASS`", "TS2 và TS5", "log mô phỏng; nhật ký phiên 08 (`notes/sessions/2026-12-19_session08.md`)"],
        ["Mutation `top_fpga`", "11/11 mutant không tương đương bị bắt; 1 mutant tương đương (S10) gỡ ra", "`util/flow/simflow.py mutate top_fpga`", "`results/sim/top_fpga/summary.csv`; `dv/top_fpga/top_fpga_mutants.yml`"],
        ["Mô phỏng SoC, bench `dbg`", "PASS (nhiều lần, kiểm gỡ lỗi)", "`--suite dbg`", "như trên"],
        ["`pytest` boot_tool, bootloader C trên máy chủ, mô hình Python", "135 PASS, 0 FAIL", "`make fw-test`", "`results/fw/tests.csv`"],
        ["`pytest` romgen, bootprotogen", "27 PASS và 8 PASS", "`make fw-test`", "`results/fw/tests.csv`"],
        ["Mutation test bootloader", "18 trong 19 mutant bị bắt; M13 sống vì tương đương", "`make fw-mutate`", "`results/fw/mutation.csv`"],
        ["Dựng firmware, kích thước (bản 50 MHz, trước D103)", "`boot.elf` 1928 byte, trong giới hạn 4096", "`make fw`", "`results/fw/summary.csv`"],
        ["Tổng hợp IP lẻ: Ibex, `axi_mem`", "Ibex 5354 LE, Fmax 45,2 MHz; SRAM 64 M9K", "`fpga/de0-nano/synth_ip/run.sh`", "`results/syn_fpga/ip_summary.csv`"],
        ["Tổng hợp cả SoC (`soc_40_dev`, `soc_40_demo`), cấu hình cũ trước D107 (EP4CE115, `NumCores = 4`, SRAM 64 KB); chưa chạy lại trên EP4CE22", "39 670 LE, 19 339 FF, 111 M9K, 2 MULT9; Fmax 43,87 MHz ở `clk_sys` 40 MHz, slack setup +2,206 ns (Slow 85C)", "`bash fpga/de0-nano/synth_soc/run.sh soc_40_dev`", "`results/syn_fpga/soc_summary.csv`"],
    ], [5.2, 4.4, 4.0, 3.0], size=8)
    b.p("Tổng hợp đạt ràng buộc timing ở 40 MHz theo STA của Quartus (slack dương); đó là kết quả công cụ, không phải chứng minh trên board.", size=9)
    b.h2("Chưa chạy trên board và chưa có kết quả", D)
    b.bullets([
        "Mọi thao tác nạp: Programmer GUI, `quartus_pgm`, EPCS/`.pof`.",
        "Console UART thật: banner, baud, cáp USB-UART, `boot_tool.py` với cổng thật, ứng dụng nhúng chạy từ ROM trên board.",
        "LED, công tắc, nút bấm: ý nghĩa nêu theo RTL và bảng chân, chưa nhìn bằng mắt.",
        "GPIO đầu vào (SW, KEY): `selftest` không kiểm; số đo `timer` thật ở 40 MHz.",
        "Tổng hợp `soc_50_dev` (50 MHz).",
        "Mọi thứ ở giai đoạn 2.",
    ])
    b.h1("Phụ lục C. Danh sách lệnh", R, numbered=False)
    b.table(["Việc", "Lệnh"], [
        ["Nạp môi trường", "`source env.sh`"],
        ["Tổng hợp bitstream (tự dựng firmware 40 MHz)", "`bash fpga/de0-nano/synth_soc/run.sh soc_40_dev` (hoặc `soc_40_demo`)"],
        ["Dựng firmware 40 MHz riêng", "`make -C fw OUT=$PWD/build/fw_40000000hz SYS_CLK_HZ=40000000`"],
        ["Dựng firmware (50 MHz, mặc định)", "`make fw`"],
        ["Liệt kê cáp / chuỗi JTAG", "`quartus_pgm -l` ; `jtagconfig`"],
        ["Nạp `.sof`", "`quartus_pgm -c USB-Blaster -m JTAG -o \"p;<tệp>.sof\"`"],
        ["Nạp chương trình qua UART", "`python3 sw/pc_app/boot_tool.py load build/fw_40000000hz/selftest.elf --port /dev/ttyUSB0 --monitor 5`"],
        ["Xem console", "`picocom -b 115200 /dev/ttyUSB0`"],
        ["Test firmware trên máy chủ", "`make fw-test`"],
        ["Mutation bootloader", "`make fw-mutate`"],
        ["Mô phỏng SoC", "`make sim IP=top_fpga SIM=verilator CONFIG=n4 [TEST=\"<test>\"]`"],
        ["Dựng lại tài liệu này", "`python3 docs/guides/build_huong_dan.py`"],
    ], [5.2, 11.4], size=8.5)
    b.h1("Phụ lục D. Thuật ngữ", R, numbered=False)
    b.table(["Thuật ngữ", "Giải nghĩa"], [
        ["Ibex", "Lõi RISC-V RV32IMC mã nguồn mở của lowRISC (vendor trong `vendor/ibex`)"],
        ["AXI4 / APB4", "Bus nội bộ của SoC: AXI cho bộ nhớ và DMA, APB cho ngoại vi"],
        ["BootROM / bootloader", "Mã trong ROM chạy sau reset; chọn nguồn khởi động và nạp ảnh qua UART"],
        ["SW[0]", "Công tắc chọn khởi động (`boot_sel_i`)"],
        ["`SCRATCH0/1`", "Thanh ghi SYSCTRL sống qua reset, dùng làm cờ khởi động"],
        ["`.sof` / `.pof`", "Tệp cấu hình FPGA nạp vào SRAM (mất khi tắt nguồn) / vào flash EPCS (giữ lại)"],
        ["JTAG, USB-Blaster", "Giao diện và cáp lập trình FPGA tích hợp trên board"],
        ["NCO", "Bộ chia tần số tích lũy pha tạo baud của UART: nco = 2^20 · baud / f_clk"],
        ["SHA-256, HMAC", "Hàm băm FIPS 180-4; mã xác thực dùng khóa (RFC 2104)"],
        ["`tuser`", "53 bit siêu dữ liệu đi kèm message vào cụm SHA-256: `frame_id`, `stream_id`, mode, HMAC, keyslot"],
        ["Hash chain `C_i`", "Chuỗi băm nối các frame: frame sau phụ thuộc kết quả frame trước"],
        ["VERIFIED / TAMPERED / LOST", "Kết quả kiểm: khớp / bị sửa / mất gói"],
        ["DMA", "Bộ chuyển dữ liệu từ bộ nhớ sang cụm SHA-256 không qua CPU"],
        ["INTMAP", "Khối gom ngắt mức của dự án (không có PLIC/CLINT)"],
        ["Fmax / LE / M9K", "Tần số tối đa theo STA / phần tử logic / khối RAM 9 Kbit của Cyclone IV"],
    ], [4.2, 12.4], size=8.5)
    b.h1("Phụ lục E. Lịch sử phiên bản", R, numbered=False)
    b.table(["Phiên bản", "Ngày", "Người soạn", "Thay đổi"], [
        ["0.1", "2026-12-19", AUTHOR, "Bản nháp đầu: chưa nạp board; nhãn trạng thái cho từng mục; liệt kê điểm cần xác nhận"],
        ["0.2", "2026-12-19", AUTHOR, "Điền kết quả tổng hợp SoC (39 670 LE, Fmax 43,87 MHz); `run.sh` tự dựng firmware đúng clock; selftest mở rộng và 6 test SoC PASS trên mô phỏng; "
         "bỏ hai điểm cần xác nhận (clock firmware, chiều SW[0]); đường dẫn theo cây thư mục mới (D105)"],
        ["0.3", "2026-12-22", AUTHOR, "Cầu JTAG → AXI và `jtag_tool.py`; selftest chạy trên board DE0-Nano"],
    ], [2.2, 2.6, 3.6, 8.2], size=9)


# ------------------------------------------------------------------------------------------------------------------
# Dựng, chuyển PDF, tính trang mục lục
# ------------------------------------------------------------------------------------------------------------------
def build(toc_entries, pages, path: Path):
    b = Builder(toc_entries, pages)
    content(b)
    b.doc.save(path)
    return b.headings


def to_pdf(docx: Path, outdir: Path) -> Path:
    subprocess.run(["soffice", "--headless", "--convert-to", "pdf", "--outdir", str(outdir), str(docx)],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return outdir / (docx.stem + ".pdf")


def page_texts(pdf: Path) -> list:
    txt = subprocess.run(["pdftotext", "-layout", str(pdf), "-"], check=True, capture_output=True, text=True).stdout
    return txt.split("\f")


def find_pages(headings, pdf: Path) -> dict:
    pages = page_texts(pdf)
    out, cur = {}, 0
    norm = lambda s: re.sub(r"\s+", " ", s).strip()
    for lvl, num, title in headings:
        key = f"{num} {title}".strip()
        probe = norm(key)[:38]
        for i in range(max(cur, 2), len(pages)):     # bỏ qua bìa và trang đầu của mục lục
            hit = False
            for ln in pages[i].splitlines():
                n = norm(ln)
                if n.startswith(probe) and "...." not in n:
                    hit = True
                    break
            if hit:
                out[num or title] = i + 1
                cur = i
                break
    return out


def main() -> int:
    tmp = Path(tempfile.mkdtemp(prefix="huongdan_"))
    try:
        d1 = tmp / "pass1.docx"
        heads = build([], {}, d1)                       # lượt 1: thu thập tiêu đề
        d2 = tmp / "huong_dan_nap_va_su_dung_fpga.docx"
        build(heads, {}, d2)                            # lượt 2: mục lục chưa có số trang
        pdf2 = to_pdf(d2, tmp)
        pages = find_pages(heads, pdf2)
        for _ in range(3):                              # lượt 3+: điền số trang, lặp tới khi ổn định
            build(heads, pages, d2)
            pdf3 = to_pdf(d2, tmp)
            pages3 = find_pages(heads, pdf3)
            if pages3 == pages:
                break
            pages = pages3
        missing = [h for h in heads if h[0] <= 2 and (h[1] or h[2]) not in pages]
        if missing:
            print("không tìm thấy trang cho:", missing, file=sys.stderr)
        shutil.copy(d2, OUT_DOCX)
        shutil.copy(pdf3, OUT_PDF)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    n = len(page_texts(OUT_PDF)) - 1
    print(f"đã sinh {OUT_DOCX.relative_to(ROOT)} và {OUT_PDF.relative_to(ROOT)} ({n} trang)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
