# Secure Video Provenance SoC — RISC-V + bộ tăng tốc SHA-256

Đồ án tốt nghiệp: SoC RISC-V (Ibex) với cụm tăng tốc SHA-256/HMAC, chạy trên FPGA DE0-Nano và làm physical design tới GDSII (SKY130). Ứng dụng: xác thực, chống giả mạo luồng video theo thời gian thực.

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
| `rtl/<ip>/` | RTL của một IP (mọi loại: ip, prim, top; trường `kind` trong manifest): `<ip>.yml` (manifest, **nguồn duy nhất**), `<ip>.f` (sinh tự động), các `*.sv` phẳng, `<ip>_regs.yml` (nguồn thanh ghi) và `<ip>_reg_{pkg,top}.sv` (sinh) |
| `dv/<ip>/` | Kiểm chứng của IP: `<ip>_tests.yml`, `<ip>_mutants.yml`, `test_*.py`, testbench, dữ liệu test |
| `dv/common/`, `dv/ref/` | Thành phần kiểm chứng dùng chung (mô hình SHA-256, đọc vector NIST) và bộ đo cho mã tham khảo |
| `lint/` | Waiver lint, mỗi file tên theo IP (`<ip>.vlt`, `<ip>.vbw`) |
| `docs/ip/<ip>/` | Đặc tả khối `<ip>_spec.md` + `.pdf` và các sơ đồ `<ip>_*.dgm.yml` (kèm `.svg`, `.drawio`, `.png` sinh ra) |
| `docs/system/` | Đặc tả mức SoC và boot: `soc_spec.md/.pdf`, `boot_spec.md/.pdf`, sơ đồ `soc_*`, `boot_*` |
| `vendor/` | Mã của bên thứ ba, giữ nguyên upstream (Ibex), mỗi thư mục có `SPEC.md` |
| `sw/` | Phần mềm: `include/<ip>_regs.h` (sinh bởi reggen), ứng dụng PC, baseline SHA-256 trên Ibex |
| `fpga/de0-nano/` | Bảng chân DE0-Nano, flow Quartus, so sánh tổng hợp cùng điều kiện |
| `results/` | Kết quả đo (mô phỏng, tổng hợp) kèm commit, phiên bản tool, lệnh |
| `util/` | `ipgen/` (manifest → `.f`, `.dir-locals.el`), `flow/` (sim, lint, mutation), `vauto.sh` (Emacs AUTO), hook |
| `tools/versions.yml` | Phiên bản tool được cố định |
| `docs/` | Đặc tả (`ip/`, `system/`), guideline, template, tài liệu tham khảo, đề xuất |
| `notes/` | Nhật ký dự án: tổng quan, quyết định (D1…), câu hỏi mở, biên bản từng phiên |

## Quy tắc

Xem `CLAUDE.md`, `docs/guidelines/naming_and_coding.md` (dựa trên lowRISC style guide) và `notes/decisions.md`.
