# Câu hỏi đang mở

_Q1–Q6 → D1–D6; Q12 → D7 (DE2-115); Q7, Q8 → D8, D9 (Ethernet và SD có sẵn trên board). Xem `decisions.md`._

9. **Định dạng video:** đề xuất raw **720p30 RGB565** (~55 MB/s) hoặc **1080p30 YUV420** (~93 MB/s) qua Gigabit Ethernet, băm từng frame và hiển thị lại qua VGA. Đồng ý không?
10. **Hạn nộp và định dạng báo cáo:** khi nào bảo vệ? Trường có template báo cáo không?
11. **Phần mềm phía PC:** viết bằng Python (OpenCV + socket UDP) có ổn không?
13. **Bus chính:** AXI4 (đã có spec trong `docs/references/specs`, phổ biến trong công nghiệp) hay TL-UL (gốc của hệ sinh thái Ibex/OpenTitan)? *(Claude khuyên: AXI4 + APB)*
14. **PDK cho ASIC:** SKY130 (tài liệu nhiều, có SRAM OpenRAM) hay IHP SG13G2 (130 nm, có chương trình tape-out miễn phí cho trường đại học)? *(Claude khuyên: SKY130 làm chính)*
15. **Manual DE2-115:** bạn tải giúp DE2-115 User Manual từ Terasic, để mình đối chiếu các thông số đã ghi trong D7 và lấy bảng pin assignment.
