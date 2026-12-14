// spec_style.typ — Định dạng chuẩn cho tài liệu đặc tả (SPEC) của đồ án
// Dùng qua build_pdf.sh (Pandoc → Typst); không gọi trực tiếp.
//
// Bố cục:
//   Trang 1  : bìa (dự án, tiêu đề, bảng thông tin tài liệu và nguồn gốc)
//   Trang 2  : lịch sử phiên bản + mục lục
//   Từ trang 3: nội dung, mục đánh số 1 / 1.1 / 1.1.1, header = mã tài liệu + tiêu đề,
//              footer = phiên bản · ngày + "Trang x / y"
//   Bảng: dòng tiêu đề tô nền, viền mảnh, chú thích "Bảng n" ở trên.
//   Hình: chú thích "Hình n" ở dưới. Blockquote (> ...) hiển thị thành hộp "Ghi chú".

#let c-accent = rgb("#1f4e79")
#let c-rule   = rgb("#9aa9b8")
#let c-head   = rgb("#dfe7ef")
#let c-code   = rgb("#f4f6f8")
#let c-note   = rgb("#eef4fa")

#let font-body = ("Noto Serif", "Liberation Serif", "DejaVu Serif")
#let font-head = ("Noto Sans", "Liberation Sans", "DejaVu Sans")
#let font-mono = ("DejaVu Sans Mono", "Noto Sans Mono", "Liberation Mono")

// Ô thông tin trên bìa: bỏ qua dòng không có giá trị
#let info-table(rows) = {
  let rows = rows.filter(r => r.at(1) != none)
  table(
    columns: (32%, 68%),
    stroke: 0.5pt + c-rule,
    inset: (x: 8pt, y: 6pt),
    fill: (x, _) => if x == 0 { c-head } else { none },
    ..rows.map(r => (text(font: font-head, weight: "bold", size: 9.5pt, r.at(0)), r.at(1))).flatten()
  )
}

#let conf(
  title: none,
  subtitle: none,
  doc-id: none,
  version: none,
  date: none,
  status: none,
  authors: (),
  project: none,
  doc-type: none,
  ip-name: none,
  source-url: none,
  commit: none,
  clone-date: none,
  upstream-author: none,
  license: none,
  diagram-origin: none,
  revisions: (),
  ip-version: none,
  ip-status: none,
  manifest: none,
  landscape: false,
  lang: "vi",
  doc,
) = {
  set document(title: title)
  set text(font: font-body, size: 10.5pt, lang: lang)
  set par(justify: true, leading: 0.68em, spacing: 0.95em)

  // ---------------------------------------------------------------- bìa
  page(paper: "a4", flipped: landscape, margin: (x: 2.3cm, top: 2.2cm, bottom: 2cm))[
    #set par(justify: false)
    #text(font: font-head, size: 10pt, fill: c-accent, weight: "bold", upper(project))
    #v(-4pt)
    #line(length: 100%, stroke: 1.2pt + c-accent)
    #v(if landscape { 1.2cm } else { 3.2cm })
    #if doc-type != none [#text(font: font-head, size: 12pt, fill: luma(90), doc-type) \ ]
    #v(4pt)
    #text(font: font-head, size: 24pt, weight: "bold", fill: c-accent, title)
    #if subtitle != none [ \ #v(2pt) #text(font: font-head, size: 13pt, fill: luma(60), subtitle)]
    #v(if landscape { 0.8cm } else { 1.6cm })
    #info-table((
      ([Mã tài liệu], doc-id),
      ([Phiên bản], version),
      ([Ngày], date),
      ([Trạng thái], status),
      ([Người soạn], if authors.len() > 0 { authors.join(", ") } else { none }),
      ([IP được đặc tả], ip-name),
      ([Phiên bản IP], ip-version),
      ([Trạng thái IP], ip-status),
      ([Manifest], manifest),
      ([Nguồn], source-url),
      ([Commit], commit),
      ([Ngày lấy về], clone-date),
      ([Tác giả upstream], upstream-author),
      ([Giấy phép], license),
      ([Block diagram], diagram-origin),
    ))
    #v(1fr)
    #line(length: 100%, stroke: 0.5pt + c-rule)
    #text(size: 8.5pt, fill: luma(90))[
      Tài liệu được sinh tự động từ file Markdown nguồn bằng `docs/templates/spec/build_pdf.sh`.
      Mọi số liệu trong tài liệu phải có nguồn hoặc kết quả đo thật kèm điều kiện đo.
    ]
  ]

  // ---------------------------------------------------------------- trang nội dung
  set page(
    paper: "a4",
    flipped: landscape,
    margin: (x: 2.3cm, top: 2.4cm, bottom: 2.2cm),
    header: context {
      set text(font: font-head, size: 8.5pt, fill: luma(80))
      grid(columns: (1fr, auto), [#doc-id], [#title])
      v(-6pt)
      line(length: 100%, stroke: 0.4pt + c-rule)
    },
    footer: context {
      set text(font: font-head, size: 8.5pt, fill: luma(80))
      line(length: 100%, stroke: 0.4pt + c-rule)
      v(-6pt)
      grid(columns: (1fr, auto),
        [Phiên bản #version · #date],
        [Trang #counter(page).display() / #counter(page).final().first()])
    },
  )

  // Tiêu đề mục
  set heading(numbering: "1.1.1")
  show heading: set text(font: font-head, fill: c-accent)
  show heading.where(level: 1): it => {
    v(1.1em)
    block(below: 0.8em, {
      set text(size: 15pt, weight: "bold")
      it
      v(-8pt)
      line(length: 100%, stroke: 0.6pt + c-accent)
    })
  }
  show heading.where(level: 2): set text(size: 12pt, weight: "bold")
  show heading.where(level: 3): set text(size: 10.5pt, weight: "bold")
  show heading: set block(above: 1.2em, below: 0.7em)

  // Bảng
  set table(
    stroke: 0.5pt + c-rule,
    inset: (x: 6pt, y: 5pt),
    fill: (_, y) => if y == 0 { c-head } else { none },
  )
  show table.cell.where(y: 0): set text(font: font-head, weight: "bold", size: 9.5pt)
  show table: set text(size: 9.5pt)
  show table: set par(justify: false)

  // Hình / bảng
  show figure.where(kind: table): set figure(supplement: [Bảng])
  show figure.where(kind: image): set figure(supplement: [Hình])
  show figure.where(kind: table): set figure.caption(position: top)
  show figure.where(kind: table): set align(left)   // chữ trong ô căn trái (figure mặc định căn giữa)
  show figure.caption: set text(font: font-head, size: 9pt)
  show figure: set block(breakable: true)

  // Mã nguồn
  show raw: set text(font: font-mono, size: 9pt)
  show raw.where(block: true): it => block(
    width: 100%, fill: c-code, inset: 8pt, radius: 2pt, stroke: 0.4pt + c-rule, it)

  // Liên kết
  show link: set text(fill: c-accent)

  // Blockquote → hộp ghi chú
  show quote.where(block: true): it => block(
    width: 100%, fill: c-note, inset: (x: 10pt, y: 8pt), radius: 2pt,
    stroke: (left: 2.5pt + c-accent),
    [#text(font: font-head, weight: "bold", size: 9pt, fill: c-accent)[Ghi chú] \ #it.body])

  // ---------------------------------------------------------------- lịch sử phiên bản + mục lục
  {
    set heading(numbering: none, outlined: false)
    heading(level: 1)[Lịch sử phiên bản]
    if revisions.len() > 0 {
      table(
        columns: (14%, 18%, 20%, 48%),
        [Phiên bản], [Ngày], [Người sửa], [Nội dung thay đổi],
        ..revisions.flatten()
      )
    } else [_(chưa có)_]
    v(1.2em)
    heading(level: 1)[Mục lục]
    outline(title: none, depth: 2, indent: auto)
  }
  pagebreak()

  doc
}
