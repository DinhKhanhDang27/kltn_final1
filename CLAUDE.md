# CLAUDE.md

Dự án: RISC-V SoC + bộ tăng tốc SHA-256 (FPGA + physical design đến GDSII), ứng dụng xác thực video.
Ngôn ngữ trao đổi: tiếng Việt.

## Bắt buộc mỗi phiên
1. **Đầu phiên:** đọc `notes/00_overview.md`, `notes/decisions.md`, `notes/open_questions.md` và file mới nhất trong `notes/sessions/`.
2. **Trong phiên:** khi có quyết định được chốt → ghi ngay vào `notes/decisions.md` (ngày, quyết định, lý do, phương án đã loại).
3. **Cuối phiên** (hoặc khi người dùng nói tạm dừng): tạo hoặc cập nhật `notes/sessions/YYYY-MM-DD_sessionNN.md`, cập nhật `open_questions.md` và mục "Trạng thái hiện tại" trong `00_overview.md`.

## Quy tắc tài liệu tham khảo và mã nguồn mở
1. **Mỗi khối thiết kế đều phải có dẫn chứng.** Khi viết một khối (SHA, HMAC, AXI, MAC, SD...), tải chuẩn hoặc đặc tả gốc và test vector chính thức của khối đó vào `docs/references/`. Cập nhật `docs/references/README.md` (trạng thái, nguồn, ngày tải).
2. **Mã nguồn mở được kéo về để tham khảo** vào `docs/references/opensource/<tên>/`. Mỗi nguồn bắt buộc có `SPEC.md` gồm:
   - link nguồn, commit hash, ngày clone, tác giả, license;
   - tóm tắt đặc tả (giao tiếp, tính năng, số liệu upstream công bố);
   - **block diagram**: ưu tiên hình của upstream (SVG/PNG); nếu không có thì vẽ lại từ mã nguồn và ghi rõ là "vẽ lại";
   - bảng so sánh với thiết kế của đồ án.
   Sau đó xóa thư mục `.git` lồng bên trong, và thêm một dòng vào `docs/references/opensource/README.md`.
3. Mã tham khảo **không được chép vào `rtl/`**. Nếu muốn dùng (ví dụ Ibex) thì phải chốt bằng một quyết định trong `decisions.md` và đặt vào thư mục vendor riêng.
4. **Số liệu so sánh phải cùng điều kiện:** cùng chip, cùng tool, cùng ràng buộc timing. Không trích số trong README của người khác làm so sánh trực tiếp. Bài báo phải đọc và kiểm chứng trước khi trích dẫn, không trích từ trí nhớ.
5. **Không ghi "PASS" khi chưa có kết quả thật.** Mỗi khối RTL phải có testbench dùng vector chính thức. Chạy mutation test (cố ý cài lỗi) để chứng minh testbench bắt được lỗi.
