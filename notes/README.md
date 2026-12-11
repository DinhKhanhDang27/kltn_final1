# Nhật ký trao đổi dự án SHA-256 SoC

Thư mục này lưu toàn bộ quá trình trao đổi, để mỗi lần mở phiên mới đều nắm lại được bối cảnh.

| File | Nội dung |
|---|---|
| `00_overview.md` | Mô tả dự án, trạng thái hiện tại (luôn cập nhật mới nhất) |
| `decisions.md` | Nhật ký các quyết định đã CHỐT (có ngày, lý do) |
| `open_questions.md` | Câu hỏi chưa chốt / việc đang chờ |
| `sessions/YYYY-MM-DD_sessionNN.md` | Tóm tắt từng buổi trao đổi |

## Quy trình
- **Đầu phiên:** Claude đọc `00_overview.md`, `decisions.md`, `open_questions.md` và session gần nhất.
- **Cuối phiên (hoặc khi có quyết định quan trọng):** cập nhật session log, chuyển câu hỏi đã chốt từ `open_questions.md` sang `decisions.md`, cập nhật trạng thái trong `00_overview.md`.
