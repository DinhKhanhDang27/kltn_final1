# Template tài liệu của đồ án

Mọi tài liệu mới thuộc loại có template ở đây đều phải tạo theo template tương ứng (CLAUDE.md, mục "Quy tắc tài liệu tham khảo và mã nguồn mở").

| Thư mục | Dùng cho | Đầu ra |
|---|---|---|
| `spec/` | Đặc tả mã nguồn tham khảo (`docs/references/opensource/*/SPEC.md`), mã vendor (`vendor/*/SPEC.md`), khối thiết kế của đồ án | `SPEC.md` + `SPEC.pdf` |

## spec/

| File | Vai trò |
|---|---|
| `SPEC_TEMPLATE.md` | Khung chuẩn: metadata YAML (bìa) và 12 mục bắt buộc kèm hướng dẫn. Chép thành `SPEC.md` rồi điền. |
| `SPEC_TEMPLATE.pdf` | Bản xem trước của khung. |
| `spec_style.typ` | Định dạng: bìa, lịch sử phiên bản, mục lục, header/footer, đánh số mục, bảng, hình, hộp ghi chú. |
| `pandoc_spec.typst` | Template Pandoc: chuyển metadata YAML sang tham số của `spec_style.typ`. |
| `build_pdf.sh` | `bash docs/templates/spec/build_pdf.sh <...>/SPEC.md` → sinh `SPEC.pdf` cạnh file md. |
| `diagram_placeholder.svg` | Hình giữ chỗ cho block diagram trong khung. |

**Nguyên tắc:**
- **Một nguồn duy nhất:** nội dung chỉ viết trong `SPEC.md`. `SPEC.pdf` luôn được sinh lại bằng `build_pdf.sh` sau mỗi lần sửa md. Không sửa PDF bằng tay.
- Giữ đủ các mục bắt buộc. Mục nào không áp dụng thì vẫn giữ tiêu đề và ghi "Không áp dụng: <lý do>".
- Placeholder trong metadata dùng `«...»`. Không dùng `<...>`, vì Pandoc hiểu đó là thẻ HTML và bỏ đi.
- Mỗi lần sửa nội dung: tăng `version` và thêm một dòng vào `revisions`.
- Công cụ: pandoc 3.14 + typst 0.15.1 (conda-forge, env `soc`); font Noto Serif / Noto Sans / DejaVu Sans Mono.
