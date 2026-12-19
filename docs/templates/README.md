# Template tài liệu của đồ án

Mọi tài liệu mới thuộc loại có template ở đây đều phải tạo theo template tương ứng (CLAUDE.md, mục "Quy tắc tài liệu tham khảo và mã nguồn mở").

| Thư mục | Dùng cho | Đầu ra |
|---|---|---|
| `spec/` | Đặc tả **mã nguồn tham khảo** (`docs/references/opensource/*/SPEC.md`, mã `REF-*`) và **mã vendor** (`vendor/*/SPEC.md`, mã `VND-*`): tóm tắt, nguồn gốc, đo lại, so sánh | `SPEC.md` + `SPEC.pdf` (khổ dọc) |
| `blk/` | **Đặc tả thiết kế khối** cho IP của đồ án (`docs/ip/<ip>/<ip>_spec.md`, mã `BLK-*`): hợp đồng thiết kế 22 mục, yêu cầu PHẢI/NÊN/CÓ THỂ có mã `REQ-*`, truy vết yêu cầu → test | `SPEC.md` + `SPEC.pdf` (khổ ngang) |
| `diagram/` | **Sơ đồ và mọi hình** của đồ án (D82): sơ đồ khối, FSM, luồng. Nguồn YAML `<tên>.dgm.yml`, công cụ `util/diagram` tự bố trí, định tuyến, đo chữ, kiểm ràng buộc rồi sinh `.svg`, `.drawio`, `.png` | `<tên>.svg` (nhúng PDF), `.drawio`, `.png` |

## spec/

| File | Vai trò |
|---|---|
| `SPEC_TEMPLATE.md` | Khung chuẩn: metadata YAML (bìa) và 12 mục bắt buộc kèm hướng dẫn. Chép thành `<tên>_spec.md` (hoặc `SPEC.md` cho mã tham khảo/vendor) rồi điền. |
| `SPEC_TEMPLATE.pdf` | Bản xem trước của khung. |
| `spec_style.typ` | Định dạng: bìa, lịch sử phiên bản, mục lục, header/footer, đánh số mục, bảng, hình, hộp ghi chú. |
| `pandoc_spec.typst` | Template Pandoc: chuyển metadata YAML sang tham số của `spec_style.typ`. |
| `build_pdf.sh` | `bash docs/templates/spec/build_pdf.sh <...>/<tên>_spec.md` → sinh `<tên>_spec.pdf` cạnh file md. |
| `diagram_placeholder.svg` | Hình giữ chỗ cho block diagram trong khung. |

**Nguyên tắc:**
- **Một nguồn duy nhất:** nội dung chỉ viết trong `<tên>_spec.md`. File `.pdf` cùng tên luôn được sinh lại bằng `build_pdf.sh` sau mỗi lần sửa md. Không sửa PDF bằng tay.
- Giữ đủ các mục bắt buộc. Mục nào không áp dụng thì vẫn giữ tiêu đề và ghi "Không áp dụng: <lý do>".
- Placeholder trong metadata dùng `«...»`. Không dùng `<...>`, vì Pandoc hiểu đó là thẻ HTML và bỏ đi.
- Mỗi lần sửa nội dung: tăng `version` và thêm một dòng vào `revisions`.
- Công cụ: pandoc 3.14 + typst 0.15.1 (conda-forge, env `soc`); font Noto Serif / Noto Sans / DejaVu Sans Mono.

## blk/

| File | Vai trò |
|---|---|
| `BLK_TEMPLATE.md` | Khung 22 mục cho IP của đồ án: phạm vi, yêu cầu, kiến trúc, cổng, clock/reset, tham số, hành vi theo cycle, thanh ghi, lỗi, PPA, RTL, kiểm chứng, DFT, timing, bảo mật, ma trận truy vết, giả định/quyết định |
| `BLK_TEMPLATE.pdf` | Bản xem trước |

Dùng chung `spec/build_pdf.sh` và `spec/spec_style.typ` (thêm `landscape: true` trong metadata để in khổ ngang).

**Quy tắc riêng của BLK:**
- Mỗi yêu cầu bắt buộc có mã `REQ-<NHÓM>-NNN` cố định và phương pháp kiểm chứng; ma trận ở §19 phải phủ mọi `REQ`.
- Bảng cổng, tham số, clock, reset phải khớp manifest `<ip>.yml` (D24); thanh ghi chỉ khai báo trong `rtl/<ip>/<ip>_regs.yml` (D25).
- Quyết định dùng mã `Dxx` của `notes/decisions.md`, không lập hệ mã quyết định riêng.
- Kết quả (§13, §15.5, §19) chỉ lấy từ `results/`, kèm commit.

## diagram/

| File | Vai trò |
|---|---|
| `diagram_template.dgm.yml` | Khung sơ đồ khối có chú thích từng khóa. Chép thành `<tên>.dgm.yml` cạnh tài liệu dùng nó |
| `STYLE.md` | Chuẩn hình ảnh: quy trình, ràng buộc `DGM-*` kèm cách sửa, lớp nút và loại cạnh, cách nhúng, giới hạn đã biết |
| `diagram_template.{svg,drawio,png}` | Bản sinh của khung (kiểm bằng `make check`) |

**Quy tắc:** mọi hình phải sinh từ `.dgm.yml` bằng `make diagrams`; không vẽ tay (CLAUDE.md quy tắc 13). Cài một lần: `source env.sh && bash util/diagram/setup.sh`.
