# CLAUDE.md

Dự án: RISC-V SoC + bộ tăng tốc SHA-256 (FPGA + physical design đến GDSII), ứng dụng xác thực video.
Ngôn ngữ trao đổi: tiếng Việt.

## Bắt buộc mỗi phiên
1. **Đầu phiên:** đọc `notes/00_overview.md`, `notes/decisions.md`, `notes/open_questions.md` và file mới nhất trong `notes/sessions/`.
2. **Trong phiên:** khi có quyết định được chốt → ghi ngay vào `notes/decisions.md` (ngày, quyết định, lý do, phương án đã loại).
3. **Cuối phiên** (hoặc khi người dùng nói tạm dừng): tạo hoặc cập nhật `notes/sessions/YYYY-MM-DD_sessionNN.md`, cập nhật `open_questions.md` và mục "Trạng thái hiện tại" trong `00_overview.md`.

## Quyền tác giả (bắt buộc, áp dụng cho mọi sản phẩm của dự án)
- **Tác giả và người thực hiện đồ án là Phạm Chí Đạt.** Mọi tài liệu, mã nguồn, báo cáo, SPEC, slide, ghi chú đều ghi tác giả / người soạn / người sửa là **Phạm Chí Đạt**.
- **Không** ghi Claude hay bất kỳ công cụ AI nào là tác giả, người soạn, người duyệt hoặc người sửa: trong metadata (`author`, `revisions`), bìa, byline, comment đầu file, nội dung báo cáo, nhật ký phiên.
- **Git commit và pull request không có dòng `Co-Authored-By: Claude …` hay dòng ghi công AI nào** (áp dụng từ 2026-12-14; các commit cũ giữ nguyên, không viết lại lịch sử).
- Ngoại lệ duy nhất: tên file cấu hình `CLAUDE.md` (công cụ bắt buộc tên này), không phải ghi công.
- Trong `notes/`, viết theo ngôi trung tính ("đã đề xuất", "đã cài") hoặc theo người dùng, không viết "Claude đề xuất".

## Phân việc theo model (áp dụng từ 2026-12-14)
Cấu hình: `.claude/settings.local.json` (`opusplan`: plan mode dùng Opus, ngoài plan mode dùng Sonnet) và subagent Haiku trong `.claude/agents/`.
- **Mọi đề xuất, phương án, bước tiếp theo, danh sách việc đều kèm nhãn model trong ngoặc ở cuối**, để người dùng tự chỉnh:
  - **(Opus — plan mode)**: thiết kế kiến trúc, chốt quyết định và đánh đổi, phân tích số liệu, debug khó, review RTL quan trọng.
  - **(Sonnet)**: làm theo kế hoạch đã chốt: viết/sửa RTL, testbench, script, SPEC, notes.
  - **(Haiku — repo-lookup)**: tra cứu file, quyết định, spec.
  - **(Haiku — flow-runner)**: chạy `make check/lint/sim/regress/mutate/syn-fpga`, pytest, tóm tắt kết quả.
- Đề xuất nhiều bước thì gắn nhãn từng bước.
- Nhãn chỉ là khuyến nghị; người dùng tự đổi model. Không tự đổi model giữa phiên (mất prompt cache).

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
5. **Mỗi file đặc tả phải có cả `.md` và `.pdf` theo format chuẩn.** Mọi `SPEC.md` phải viết theo đúng khung: mã nguồn mở tham khảo và mã vendor theo `docs/templates/spec/SPEC_TEMPLATE.md`; **IP của đồ án** theo `docs/templates/blk/BLK_TEMPLATE.md` (đặc tả thiết kế khối, 22 mục, có yêu cầu `REQ-*` và ma trận truy vết). Phải có metadata YAML cho bìa và đủ các mục bắt buộc. Kèm theo là `SPEC.pdf` sinh từ chính file md bằng `make docs` (hoặc `bash docs/templates/spec/build_pdf.sh <...>/SPEC.md`). PDF không được viết hoặc sửa tay; sửa md xong thì sinh lại PDF, tăng `version`, thêm dòng vào `revisions`. Từ nay tài liệu mới thuộc loại có template trong `docs/templates/` đều phải tạo theo template đó (xem `docs/templates/README.md`).
6. **Không ghi "PASS" khi chưa có kết quả thật.** Mỗi khối RTL phải có testbench dùng vector chính thức. Chạy mutation test (cố ý cài lỗi) để chứng minh testbench bắt được lỗi.

## Quy tắc thiết kế và hạ tầng (từ 2026-12-14)
Kế hoạch chi tiết: `notes/infra_plan.md`. Guide: `docs/guidelines/naming_and_coding.md`.
1. **Đặt tên và viết mã theo `docs/guidelines/naming_and_coding.md`** (dựa trên lowRISC style guide). Mã mới phải đúng chuẩn ngay từ đầu. Mã trong `vendor/` giữ nguyên kiểu của upstream.
2. **Một nguồn duy nhất.** Danh sách file nguồn (manifest `hw/ip/<ip>/<ip>.yml`, D24), thanh ghi (`data/<ip>_regs.yml`, D25), memory map (`top_*.yml`) chỉ được khai báo ở một chỗ. Mọi thứ khác (`.f`, danh sách nguồn cho Quartus/OpenLane, C header, bảng trong tài liệu, PDF) phải sinh tự động. File sinh ra có dòng đầu `GENERATED by <script> — DO NOT EDIT` và không được sửa tay. Không liệt kê lại danh sách file trong script.
3. **Mỗi IP phải đủ bộ file** mới được coi là xong: `<ip>.yml`, `<ip>.f`, `rtl/`, `dv/` (test + `tests.yml` + `mutants.yml`), `lint/`, `doc/SPEC.md` + `SPEC.pdf`. Thiếu file nào thì ghi rõ trong `open_questions.md`.
4. **Wrapper và top viết bằng Emacs verilog-mode AUTO** (`AUTOINST`, `AUTOLOGIC`, `AUTO_TEMPLATE`...). Sau mỗi lần đổi cổng phải chạy `util/vauto.sh` (emacs batch → verible-format). Không sửa tay vùng `Beginning of automatic` … `End of automatics`. Cấu hình verilog-mode đặt trong `.dir-locals.el`, không đặt trong "Local Variables" của từng file.
5. **Lint sạch trước khi commit:** Verilator `-Wall` + Verible, không còn cảnh báo. Mỗi waiver phải ghi lý do, đặt trong `lint/` của IP.
6. **Không sửa RTL mà không chạy lại regression của IP đó.** Refactor hoặc đổi tên phải chứng minh hành vi không đổi: cùng digest, cùng số cycle; LE/Fmax ghi lại để so.
7. **Số liệu đưa vào báo cáo phải nằm trong `results/`** kèm commit, phiên bản tool và lệnh đã chạy. Số không có nguồn thì không được dùng.
8. **Phiên bản tool được cố định** trong `tools/versions.yml`. Cài thêm hoặc đổi phiên bản tool phải cập nhật file này và ghi một quyết định.
9. **Script không chứa đường dẫn tuyệt đối tới máy cá nhân** (`/home/...`): tính đường dẫn từ gốc repo, còn tool lấy qua `env.sh`.
10. **Git:** commit message dạng `[<ip hoặc lĩnh vực>] <câu mệnh lệnh>`; `main` phải luôn PASS `make check regress`; không commit file build.
11. **Generator tự viết (ipgen, reg generator) cũng là mã của đồ án:** phải có test riêng, và mọi đầu ra sinh tự động phải được kiểm khớp nguồn bằng `make check`.
12. **Test chia nhóm nhỏ, lỗi nhóm nào chạy lại nhóm đó** (từ 2026-12-14). Mỗi bench chia test thành các nhóm nhỏ theo yêu cầu (ví dụ TEST-CL1…CL9 của cluster), khai báo trong `dv/tests.yml`; chia càng nhỏ càng dễ khoanh vùng lỗi. Khi có test FAIL, chỉ chạy lại test/nhóm đó (`make sim IP=<ip> SIM=<sim> CONFIG=<cfg> TEST="<test> ..."`) cho tới khi sửa xong, và chỉ chạy lại các cấu hình bị lỗi. Chạy toàn bộ suite `full` đúng **một lần** ở cuối, trước khi commit hoặc ghi kết quả vào `results/`. Không chạy lại cả suite chỉ để kiểm một test vừa sửa. Mutation test cũng chỉ chạy lại mutant liên quan (`make mutate IP=<ip>` với `--id`) khi sửa test hoặc RTL cục bộ.
13. **Hình ảnh và sơ đồ sinh từ mã** (từ 2026-12-15, D82). Mọi sơ đồ trong tài liệu (spec PDF, báo cáo, slide) **phải có nguồn `<tên>.dgm.yml`** cạnh tài liệu và được sinh bằng `make diagrams` (`util/diagram`: bố trí và định tuyến bằng ELK, đo chữ bằng font thật, kiểm ràng buộc). **Cấm vẽ SVG hoặc draw.io bằng tay**, cấm đặt tọa độ cứng. File hình sinh ra (`.svg`, `.drawio`, `.png`) có dòng đầu `GENERATED by util/diagram/dgm.py — DO NOT EDIT`, được commit cùng nguồn và không sửa tay; `make check` báo lệch nguồn, lỗi ràng buộc, và kiểm `{width=NN%}` trong `SPEC.md`. Theo `docs/templates/diagram/STYLE.md`: font Noto Sans, **cỡ chữ hiệu dụng ≥ 7,5 pt** khi nhúng PDF, chữ không tràn khung, mũi tên trực giao đúng chiều và không đè nhau, bảng màu và loại đường cố định; mỗi hình truyền đạt một ý (không vừa khổ trang thì tách hình). Hình nhúng PDF dùng SVG. Ngoại lệ có ghi nguồn: hình của upstream (`docs/references/opensource/*`, vendor), waveform WaveDrom, ảnh chụp màn hình hoặc ảnh thật; biểu đồ số liệu dùng cùng bảng màu và font của `util/diagram/style.yml`. Sơ đồ mới phải xem bằng mắt (`.png`) trước khi commit.

