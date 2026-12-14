# Secure Video Provenance SoC — RISC-V + bộ tăng tốc SHA-256

Đồ án tốt nghiệp: SoC RISC-V (Ibex) với cụm tăng tốc SHA-256/HMAC, chạy trên FPGA DE2-115 và làm physical design tới GDSII (SKY130). Ứng dụng: xác thực, chống giả mạo luồng video theo thời gian thực.

## Bắt đầu nhanh

```bash
source env.sh          # nạp môi trường tool (phiên bản cố định trong tools/versions.yml)
make help              # danh sách lệnh
make check             # manifest + file sinh ra + phiên bản tool + test của util
make lint              # Verilator -Wall + Verible (luật lowRISC) + định dạng
make regress           # mô phỏng mọi IP (suite regress)
make sim IP=sha256_engine SUITE=full
make mutate IP=sha256_engine
make hooks             # cài pre-commit hook
```

## Cấu trúc

| Thư mục | Nội dung |
|---|---|
| `hw/ip/<ip>/` | Một IP là một thư mục: `<ip>.yml` (manifest, **nguồn duy nhất**), `<ip>.f` (sinh tự động), `rtl/`, `dv/` (test, `tests.yml`, `mutants.yml`), `lint/`, `syn/`, `doc/`, `data/` |
| `hw/dv/` | Thành phần kiểm chứng dùng chung (`common/`: mô hình SHA-256, đọc vector NIST) và bộ đo cho mã tham khảo (`ref/`) |
| `hw/vendor/` | Mã của bên thứ ba, giữ nguyên upstream (Ibex), mỗi thư mục có `SPEC.md` |
| `sw/` | Phần mềm bare-metal (baseline SHA-256 trên Ibex) |
| `fpga/de2-115/` | Bảng chân DE2-115, flow Quartus, so sánh tổng hợp cùng điều kiện |
| `results/` | Kết quả đo (mô phỏng, tổng hợp) kèm commit, phiên bản tool, lệnh |
| `util/` | `ipgen/` (manifest → `.f`, `.dir-locals.el`), `flow/` (sim, lint, mutation), `vauto.sh` (Emacs AUTO), hook |
| `tools/versions.yml` | Phiên bản tool được cố định |
| `docs/` | Spec SoC, guideline, template, tài liệu tham khảo, đề xuất |
| `notes/` | Nhật ký dự án: tổng quan, quyết định (D1…), câu hỏi mở, biên bản từng phiên |

## Quy tắc

Xem `CLAUDE.md`, `docs/guidelines/naming_and_coding.md` (dựa trên lowRISC style guide) và `notes/decisions.md`.
