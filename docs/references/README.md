# Tài liệu tham khảo

| Thư mục | Nội dung |
|---|---|
| `standards/` | Chuẩn mật mã (NIST FIPS, RFC) |
| `datasheets/` | Datasheet linh kiện (FPGA, SDRAM, PHY Ethernet, SD...) |
| `manuals/` | User manual của board và tool (DE0-Nano, Quartus, OpenLane...) |
| `specs/` | Đặc tả kiến trúc và bus (RISC-V, AMBA, Ibex, SD...) |
| `papers/` | Bài báo khoa học dùng cho phần related work |
| `style_guides/` | Style guide viết RTL/DV (cơ sở cho `docs/guidelines/`) |

Trạng thái: ✅ đã có trong repo · ⬜ cần tải (cần đăng nhập/đăng ký, hoặc tải thủ công) · 🌐 tài liệu online, chỉ lưu link

## Standards
| | Tài liệu | File / Link |
|---|---|---|
| ✅ | FIPS 180-4 — Secure Hash Standard (SHA-1/224/256/384/512) | `standards/NIST.FIPS.180-4.pdf` |
| ✅ | FIPS 198-1 — The Keyed-Hash MAC (HMAC) | `standards/NIST.FIPS.198-1.pdf` |
| ✅ | RFC 2104 — HMAC | `standards/rfc2104.txt` |
| ✅ | RFC 6234 — US Secure Hash Algorithms (có code C tham chiếu và test vector) | `standards/rfc6234.txt` |
| ✅ | RFC 768 — User Datagram Protocol (checksum = 0 nghĩa là bên gửi không tính checksum, dùng cho D28) | `standards/rfc768.txt` |
| ✅ | RFC 4231 — test vector HMAC-SHA-224/256/384/512 | `standards/rfc4231.txt` |
| ✅ | NIST SP 800-107 Rev.1 — ứng dụng hàm băm, độ an toàn của HMAC và digest cắt ngắn | `standards/NIST.SP.800-107r1.pdf` |
| 🌐 | NIST CAVP — trang gốc của test vector | https://csrc.nist.gov/projects/cryptographic-algorithm-validation-program |
| 🌐 | C2PA Specification — chuẩn nguồn gốc nội dung (động lực ứng dụng) | https://c2pa.org/specifications/ |

## Test vectors (`test_vectors/`, tải từ NIST CSRC ngày 2026-12-11)
| | Tài liệu | File |
|---|---|---|
| ✅ | SHAVS — The Secure Hash Algorithm Validation System (quy trình kiểm định chính thức) | `test_vectors/SHAVS.pdf` |
| ✅ | CAVP SHA-256 byte-oriented: ShortMsg (65 vector), LongMsg (64 vector), Monte Carlo | `test_vectors/SHA256ShortMsg.rsp`, `SHA256LongMsg.rsp`, `SHA256Monte.rsp` |
| ✅ | CAVP HMAC (dùng các mục `[L=32]` cho HMAC-SHA-256) | `test_vectors/HMAC.rsp` |
| ✅ | NIST ví dụ có giá trị trung gian từng round: SHA-256 ("abc", 2 block) | `test_vectors/NIST_example_SHA256.pdf` |
| ✅ | NIST ví dụ HMAC-SHA-256 | `test_vectors/NIST_example_HMAC_SHA256.pdf` |

Nguồn: https://csrc.nist.gov/projects/cryptographic-algorithm-validation-program/secure-hashing và https://csrc.nist.gov/projects/cryptographic-standards-and-guidelines/example-values

## Mã nguồn mở tham khảo (`opensource/`)
Xem [`opensource/README.md`](opensource/README.md): secworks/sha256, OpenTitan HMAC. Mỗi nguồn có `SPEC.md` kèm link, commit, license và block diagram.

## Số liệu hiệu năng phần mềm (dùng cho chương Đánh giá)
| | Nguồn | Số liệu |
|---|---|---|
| 🌐 | Oryx Embedded — Crypto benchmark STM32F4 (Cortex-M4 @180 MHz) | SHA-256 phần mềm 2,36 MB/s; bộ tăng tốc phần cứng có sẵn 75,8 MB/s — https://www.oryx-embedded.com/benchmark/st/crypto-stm32f4.html |
| ✅ | Đo trên PC phát triển (i5-6300HQ, không có SHA-NI), `openssl speed -evp sha256`, 1 luồng, block 16 KB | ~340 MB/s (2026-12-11) |

## Bài báo liên quan đến ứng dụng (cần đọc kỹ trước khi trích dẫn)
| | Bài | Link |
|---|---|---|
| 🌐 | Signing Right Away (ký video tại camera; kết luận soft-core trên FPGA không đủ cho real-time) | https://arxiv.org/abs/2510.09656 |
| 🌐 | ProvCam (nguồn gốc frame camera bằng phần cứng, ZCU106) | https://par.nsf.gov/servlets/purl/10529016 |
| 🌐 | TUM — xác thực luồng GigE bằng FPGA ở tốc độ đường truyền | https://mediatum.ub.tum.de/doc/1471857/document.pdf |
| 🌐 | MPSoC secure video pipeline cho IoT | https://arxiv.org/abs/2301.06180 |

## Datasheets
| | Tài liệu | Ghi chú |
|---|---|---|
| ⬜ | Cyclone IV Device Handbook | intel.com / altera.com |
| ⬜ | SDRAM IS42S16160B (32 MB trên DE0-Nano) | ISSI |
| ⬜ | LAN8720A (Ethernet RMII PHY) | Microchip, nếu chọn Q7a |
| ⬜ | W5500 | WIZnet, nếu chọn Q7b |
| ⬜ | SD Physical Layer Simplified Specification | sdcard.org (cần đồng ý license) |

## Manuals
| | Tài liệu | Ghi chú |
|---|---|---|
| ✅ | **DE2-115 User Manual v2.3** (Terasic, 14/08/2017, bản mới nhất; có pin assignment, chương 4) | `manuals/DE2-115_User_Manual_v2.3.pdf` |
| ✅ | DE0-Nano User Manual v1.9 (board cũ, giữ để tham khảo) (có bảng pin assignment, mục 3.x) | `manuals/DE0-Nano_User_Manual_v1.9.pdf` |
| ✅ | **Intel Quartus Prime Standard Edition User Guide: Design Recommendations (UG-20175, 2018.09.24, Quartus 18.1)** — §2.4.1 suy ra RAM từ HDL (đọc đồng bộ, read-during-write, `ramstyle`). Nguồn: bản sao trên máy chủ Đại học Hamburg (`tams-www.informatik.uni-hamburg.de/lehre/2019ws/projekt/mikrorechner/doc/ug-qps-03-design-recommendations.pdf`), tải 2026-12-14, SHA-256 `8587be3f485e14cc48b270db4c630ad4e1e4c2b52e7be94b9d542501c8c4d43e`; **chưa lấy được PDF gốc từ intel.com** và bản này là 18.1, trong khi tool của đồ án là Quartus 24.1 → số liệu M9K phải kiểm lại bằng tổng hợp thật (`results/syn_fpga/prim_summary.csv`) | `manuals/intel_quartus_design_recommendations/ug-qps-03-design-recommendations.pdf` |
| 🌐 | Ibex Documentation | https://ibex-core.readthedocs.io |
| 🌐 | OpenLane2 Documentation | https://openlane2.readthedocs.io |
| 🌐 | OpenROAD Documentation | https://openroad.readthedocs.io |
| 🌐 | SkyWater SKY130 PDK | https://skywater-pdk.readthedocs.io |
| 🌐 | cocotb Documentation | https://docs.cocotb.org |

## Specs
| | Tài liệu | Ghi chú |
|---|---|---|
| ⬜ | RISC-V Unprivileged ISA + Privileged Architecture | https://github.com/riscv/riscv-isa-manual/releases |
| ✅ | AMBA AXI and ACE Protocol Spec IHI0022 **Issue H.c** (01/2021, ID012621) — **chuẩn chính cho AXI4 và AXI4-Lite** (bản cuối còn mô tả hai lớp này; AXI4-Lite ở §B1). Tải 2026-12-14 từ documentation-service.arm.com/static/602a9df190ee6824a1e02b98 (D31) | `specs/IHI0022Hc_amba_axi_ace_protocol_spec.pdf` |
| ✅ | AMBA AXI Protocol Spec IHI0022 Issue L (08/2025) — chỉ còn AXI5/AXI5-Lite; tham khảo khi cần tính năng AXI5 | `specs/IHI0022L_amba_axi_protocol_spec.pdf` |
| ✅ | AMBA AXI Protocol Spec IHI0022 Issue J (03/2023) — đã bỏ AXI3/AXI4/AXI4-Lite | `specs/IHI0022J_amba_axi_protocol_spec.pdf` |
| ✅ | AMBA AXI-Stream Protocol Spec IHI0051 **Issue B** (04/2021, ID040921) — **chuẩn chính cho AXIS** (D31). Tải 2026-12-14 từ documentation-service.arm.com/static/64819f1516f0f201aa6b963c | `specs/IHI0051B_amba_axi_stream_protocol_spec.pdf` |
| ✅ | AMBA 4 AXI4-Stream Protocol Spec v1.0, IHI0051A (03/2010) — bản gốc, nhiều tài liệu Intel/AMD trích dẫn. Tải 2026-12-14 từ documentation-service.arm.com/static/60d5e2510320e92fa40b4788 | `specs/IHI0051A_amba4_axi4_stream_protocol_spec.pdf` |
| ✅ | AMBA APB Protocol Spec IHI0024 **Issue E** (2023, gồm APB4/APB5) | `specs/IHI0024E_amba_apb_architecture_spec.pdf` |
| 🌐 | OBI (Open Bus Interface) | https://github.com/openhwgroup/obi |
| 🌐 | OpenTitan HMAC IP (SHA-256/HMAC chạy cùng Ibex) — tham khảo thiết kế | https://opentitan.org/book/hw/ip/hmac/ |

## Papers (cho phần related work) — cần tải qua IEEE Xplore / Springer bằng tài khoản thư viện trường
| | Tài liệu |
|---|---|
| ⬜ | R. Chaves, G. Kuzmanov, L. Sousa, S. Vassiliadis, "Improving SHA-2 Hardware Implementations," CHES 2006 |
| ⬜ | R. P. McEvoy, F. M. Crowe, C. C. Murphy, W. P. Marnane, "Optimisation of the SHA-2 Family of Hash Functions on FPGAs," IEEE ISVLSI 2006 |
| ⬜ | R. C. Merkle, "A Digital Signature Based on a Conventional Encryption Function," CRYPTO 1987 (cây Merkle) |
| 🌐 | secworks/sha256 — lõi SHA-256 mã nguồn mở, dùng làm baseline so sánh | https://github.com/secworks/sha256 |

> Lưu ý: danh sách bài báo trên mới là điểm khởi đầu. Thông tin trích dẫn phải kiểm tra lại trên IEEE Xplore/Springer trước khi đưa vào báo cáo. Có thể chạy một đợt nghiên cứu tài liệu (literature review) riêng để bổ sung các bài mới 2020–2026.

## Style guides (`style_guides/`)
| | Tài liệu | File / Nguồn |
|---|---|---|
| ✅ | lowRISC Verilog Coding Style Guide + DV Coding Style Guide (dùng cho Ibex/OpenTitan). Commit `854db0b` (2026-12-02), tải ngày 2026-12-14, license CC BY 4.0. Là cơ sở của `docs/guidelines/naming_and_coding.md` | `style_guides/lowrisc/VerilogCodingStyle.md`, `DVCodingStyle.md` · https://github.com/lowRISC/style-guides |
