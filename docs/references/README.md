# Tài liệu tham khảo

| Thư mục | Nội dung |
|---|---|
| `standards/` | Chuẩn mật mã (NIST FIPS, RFC) |
| `datasheets/` | Datasheet linh kiện (FPGA, SDRAM, PHY Ethernet, SD...) |
| `manuals/` | User manual của board và tool (DE0-Nano, Quartus, OpenLane...) |
| `specs/` | Đặc tả kiến trúc và bus (RISC-V, AMBA, Ibex, SD...) |
| `papers/` | Bài báo khoa học dùng cho phần related work |

Trạng thái: ✅ đã có trong repo · ⬜ cần tải (cần đăng nhập/đăng ký, hoặc tải thủ công) · 🌐 tài liệu online, chỉ lưu link

## Standards
| | Tài liệu | File / Link |
|---|---|---|
| ✅ | FIPS 180-4 — Secure Hash Standard (SHA-1/224/256/384/512) | `standards/NIST.FIPS.180-4.pdf` |
| ✅ | FIPS 198-1 — The Keyed-Hash MAC (HMAC) | `standards/NIST.FIPS.198-1.pdf` |
| ✅ | RFC 2104 — HMAC | `standards/rfc2104.txt` |
| ✅ | RFC 6234 — US Secure Hash Algorithms (có code C tham chiếu và test vector) | `standards/rfc6234.txt` |
| 🌐 | NIST CAVP — test vector SHA và HMAC | https://csrc.nist.gov/projects/cryptographic-algorithm-validation-program |
| 🌐 | C2PA Specification — chuẩn nguồn gốc nội dung (động lực ứng dụng) | https://c2pa.org/specifications/ |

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
| 🌐 | Ibex Documentation | https://ibex-core.readthedocs.io |
| 🌐 | OpenLane2 Documentation | https://openlane2.readthedocs.io |
| 🌐 | OpenROAD Documentation | https://openroad.readthedocs.io |
| 🌐 | SkyWater SKY130 PDK | https://skywater-pdk.readthedocs.io |
| 🌐 | cocotb Documentation | https://docs.cocotb.org |

## Specs
| | Tài liệu | Ghi chú |
|---|---|---|
| ⬜ | RISC-V Unprivileged ISA + Privileged Architecture | https://github.com/riscv/riscv-isa-manual/releases |
| ✅ | AMBA AXI Protocol Spec IHI0022 **Issue L** (08/2025, bản mới nhất — dùng làm chuẩn chính) | `specs/IHI0022L_amba_axi_protocol_spec.pdf` |
| ✅ | AMBA AXI Protocol Spec IHI0022 Issue J (03/2023) | `specs/IHI0022J_amba_axi_protocol_spec.pdf` |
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
