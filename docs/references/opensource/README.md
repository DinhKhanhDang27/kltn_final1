# Mã nguồn mở tham khảo

Các thiết kế mã nguồn mở được kéo về để **đối chiếu, lấy số liệu so sánh và trích dẫn**. Không có file nào ở đây được đưa vào RTL của đồ án.

Quy tắc khi thêm một nguồn mới:
1. Ghi rõ link nguồn, commit, ngày clone và license.
2. Kèm `SPEC.md` viết theo template `docs/templates/spec/SPEC_TEMPLATE.md` và `SPEC.pdf` sinh bằng `make docs` (rule 5, D21). Ưu tiên block diagram của upstream; nếu không có thì vẽ lại từ mã nguồn và ghi rõ là vẽ lại.
3. Xóa thư mục `.git` lồng bên trong, vì commit đã được ghi trong `SPEC.md`.

| Thư mục | Đặc tả | Nội dung | License | Block diagram | Dùng để |
|---|---|---|---|---|---|
| `secworks_sha256/` | [SPEC.md](secworks_sha256/SPEC.md) · [SPEC.pdf](secworks_sha256/SPEC.pdf) (REF-SECWORKS-001) | Lõi SHA-256/224 của Joachim Strömbergson, Verilog. Có số liệu Cyclone IV E: 3882 LE, 74 MHz | BSD-2 | vẽ lại từ mã nguồn (SVG) | Đối chiếu trực tiếp số liệu FPGA/ASIC của lõi |
| `opentitan_hmac/` | [SPEC.md](opentitan_hmac/SPEC.md) · [SPEC.pdf](opentitan_hmac/SPEC.pdf) (REF-OTHMAC-001) | HMAC + `prim_sha2` của OpenTitan, SystemVerilog, đã tape-out (Earl Grey) | Apache-2.0 | ✅ SVG + PNG từ upstream | Hệ thống đối chứng gần nhất (Ibex + HMAC) |
