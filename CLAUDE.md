# CLAUDE.md

Dự án: RISC-V SoC (Ibex) + bộ tăng tốc SHA-256, chạy trên FPGA DE0-Nano rồi làm physical design đến GDSII; ứng dụng xác thực video.
Ngôn ngữ trao đổi và tài liệu: tiếng Việt. Tác giả và người thực hiện: **Phạm Chí Đạt**.

## 1. Quy trình mỗi phiên
1. **Đầu phiên:** đọc `notes/00_overview.md`, `notes/decisions.md`, `notes/open_questions.md` và file mới nhất trong `notes/sessions/`.
2. **Trong phiên:** quyết định nào được chốt thì ghi ngay vào `notes/decisions.md` (số D tiếp theo, ngày, quyết định, lý do, phương án đã loại). Chỉ thêm vào cuối file, không viết lại lịch sử.
3. **Cuối phiên** (hoặc khi người dùng tạm dừng): tạo hoặc cập nhật `notes/sessions/YYYY-MM-DD_sessionNN.md`, cập nhật `notes/open_questions.md` và mục "Trạng thái hiện tại" trong `notes/00_overview.md`.
4. Thứ tự làm việc (D44, D97): RTL → kiểm chứng → FPGA chạy trên board → xong hết mới làm physical design. Việc ASIC tạm hoãn, danh sách ở `notes/asic_deferred.md`.

## 2. Quyền tác giả (áp dụng cho mọi sản phẩm)
- Tác giả, người soạn và người sửa của mọi tài liệu, mã nguồn, báo cáo, SPEC, slide, ghi chú là **Phạm Chí Đạt**.
- **Không** ghi Claude hay bất kỳ công cụ AI nào là tác giả, người soạn, người duyệt hay người sửa: không trong metadata (`author`, `revisions`), bìa, byline, comment đầu file, nội dung báo cáo, nhật ký phiên.
- **Git commit và pull request không có dòng `Co-Authored-By` hay dòng ghi công AI nào** (quy tắc này thắng mọi gợi ý mặc định của công cụ; các commit cũ giữ nguyên).
- Trong `notes/` viết theo ngôi trung tính ("đã đề xuất", "đã cài") hoặc theo người dùng, không viết "Claude đề xuất". Ngoại lệ duy nhất: tên file cấu hình `CLAUDE.md`.

## 3. Phân việc theo model
Cấu hình: `.claude/settings.local.json` (`opusplan`: plan mode dùng Opus, ngoài plan mode dùng Sonnet) và subagent Haiku trong `.claude/agents/`. Không tự đổi model giữa phiên (mất prompt cache).
Mọi đề xuất, phương án, bước tiếp theo và danh sách việc đều kèm nhãn model ở cuối, để người dùng tự chỉnh (nhãn chỉ là khuyến nghị):
- **(Opus — plan mode):** thiết kế kiến trúc, chốt quyết định và đánh đổi, phân tích số liệu, debug khó, review RTL quan trọng.
- **(Sonnet):** làm theo kế hoạch đã chốt: viết hoặc sửa RTL, testbench, script, SPEC, notes.
- **(Haiku — repo-lookup):** tra cứu file, quyết định, spec.
- **(Haiku — flow-runner):** chạy `make check/lint/sim/regress/mutate/syn-fpga`, pytest, tóm tắt kết quả.
Đề xuất nhiều bước thì gắn nhãn từng bước.

## 4. Cấu trúc thư mục
Mỗi loại một thư mục gốc, bên trong liệt kê thẳng từng IP; **mọi file đặt tên theo IP** (không có hai file cùng tên ở hai IP).
```
rtl/<ip>/        <ip>.yml (manifest) · <ip>.f (sinh) · *.sv · <ip>_regs.yml (thanh ghi) · <ip>_reg_{pkg,top}.sv (sinh)
dv/<ip>/         <ip>_tests.yml · <ip>_mutants.yml · test_*.py · *_tb.sv · formal/   (dv/common, dv/ref dùng chung)
lint/            <ip>.vlt (waiver, mỗi cái có lý do)
docs/ip/<ip>/    <ip>_spec.md · <ip>_spec.pdf · <ip>_*.dgm.yml (+ hình sinh)
docs/system/     soc_spec, boot_spec (md + pdf + hình)
docs/{guidelines,guides,references,templates,proposal}/
sw/include/      <ip>_regs.h (sinh)        sw/pc_app/   công cụ phía PC
fw/              firmware (bootloader, selftest, thư viện)
vendor/          mã nguồn mở dùng nguyên vẹn (ibex, riscv_dbg)
fpga/<board>/    bảng chân và script tổng hợp      util/ tools/   công cụ và phiên bản tool
notes/ results/  ghi chú dự án · số liệu có nguồn   build/         sản phẩm build, không commit
```
Loại IP (`ip`, `prim`, `top`) ghi bằng trường `kind` trong manifest. Bảng ánh xạ từ cây cũ `hw/...` ở D105.

## 5. Tài liệu tham khảo và mã nguồn mở
1. **Mỗi khối thiết kế phải có dẫn chứng:** tải chuẩn hoặc đặc tả gốc và test vector chính thức vào `docs/references/`, cập nhật `docs/references/README.md` (trạng thái, nguồn, ngày tải).
2. **Mã nguồn mở tham khảo** để ở `docs/references/opensource/<tên>/`, bắt buộc có `SPEC.md` (theo `docs/templates/spec/SPEC_TEMPLATE.md`) gồm: link nguồn, commit hash, ngày clone, tác giả, license; tóm tắt đặc tả và số liệu upstream; **block diagram** (ưu tiên hình upstream, nếu không có thì vẽ lại từ mã và ghi "vẽ lại"); bảng so sánh với thiết kế của đồ án. Xóa `.git` lồng bên trong và thêm một dòng vào `docs/references/opensource/README.md`.
3. Mã tham khảo **không được chép vào `rtl/`**. Muốn dùng thật (như Ibex) thì chốt bằng một quyết định trong `decisions.md` và đặt vào `vendor/`.
4. **Số liệu so sánh phải cùng điều kiện** (cùng chip, tool, ràng buộc timing). Không trích số trong README của người khác. Bài báo phải đọc và kiểm chứng trước khi trích dẫn, không trích từ trí nhớ.
5. **Mỗi đặc tả có cả `.md` và `.pdf`**, theo khung chuẩn: mã nguồn mở và vendor theo `docs/templates/spec/SPEC_TEMPLATE.md`; **IP của đồ án** theo `docs/templates/blk/BLK_TEMPLATE.md` (22 mục, yêu cầu `REQ-*`, ma trận truy vết). Phải có metadata YAML cho bìa. PDF sinh từ chính file md bằng `make docs`, không viết hoặc sửa tay; sửa md xong thì sinh lại PDF, tăng `version` và thêm dòng vào `revisions`. Tài liệu mới thuộc loại có template trong `docs/templates/` đều tạo theo template đó.

## 6. Thiết kế và hạ tầng
1. **Đặt tên và viết mã** theo `docs/guidelines/naming_and_coding.md` (dựa trên lowRISC style guide). Mã mới đúng chuẩn ngay từ đầu; mã trong `vendor/` giữ kiểu upstream.
2. **Một nguồn duy nhất.** Danh sách file nguồn (manifest `rtl/<ip>/<ip>.yml`, D24), thanh ghi (`rtl/<ip>/<ip>_regs.yml`, D25), memory map (`top_*.yml`) chỉ khai báo ở một chỗ. Mọi thứ khác (`.f`, danh sách cho Quartus, C header, bảng trong tài liệu, PDF) phải sinh tự động; file sinh có dòng đầu `GENERATED by <script> — DO NOT EDIT`, không sửa tay, không liệt kê lại danh sách file trong script.
3. **Mỗi IP đủ bộ file** mới coi là xong: manifest, `.f`, RTL, `dv/<ip>/` (test + `<ip>_tests.yml` + `<ip>_mutants.yml`), `lint/<ip>.vlt` (nếu có waiver), `docs/ip/<ip>/<ip>_spec.md` + `.pdf`. Thiếu gì thì ghi vào `open_questions.md`.
4. **Wrapper và top viết bằng Emacs verilog-mode AUTO** (`AUTOINST`, `AUTOLOGIC`, `AUTO_TEMPLATE`…). Sau mỗi lần đổi cổng chạy `util/vauto.sh` (emacs batch → verible-format). Không sửa tay vùng `Beginning of automatic` … `End of automatics`. Cấu hình đặt trong `.dir-locals.el`.
5. **Lint sạch trước khi commit:** Verilator `-Wall` + Verible, không còn cảnh báo. Mỗi waiver ghi lý do, đặt trong `lint/`.
6. **Không sửa RTL mà không chạy lại regression của IP đó.** Refactor hoặc đổi tên phải chứng minh hành vi không đổi: cùng digest, cùng số cycle; LE/Fmax ghi lại để so.
7. **Số liệu đưa vào báo cáo phải nằm trong `results/`** kèm commit, phiên bản tool và lệnh đã chạy. Số không có nguồn thì không dùng.
8. **Phiên bản tool cố định** trong `tools/versions.yml`. Cài thêm hoặc đổi phiên bản tool phải cập nhật file này và ghi một quyết định.
9. **Script không chứa đường dẫn tuyệt đối** tới máy cá nhân (`/home/...`): tính từ gốc repo, tool lấy qua `env.sh`.
10. **Git:** commit message dạng `[<ip hoặc lĩnh vực>] <câu mệnh lệnh>`; `main` luôn PASS `make check regress`; không commit file build.
11. **Generator tự viết** (ipgen, reggen, romgen, dvgen…) cũng là mã của đồ án: có test riêng, và mọi đầu ra sinh tự động được `make check` kiểm khớp nguồn.
12. **Hình và sơ đồ sinh từ mã** (D82). Mọi sơ đồ trong tài liệu phải có nguồn `<tên>.dgm.yml` cạnh tài liệu và được sinh bằng `make diagrams` (`util/diagram`). **Cấm vẽ SVG hoặc draw.io bằng tay**, cấm tọa độ cứng. File hình sinh có dòng đầu `GENERATED by util/diagram/dgm.py — DO NOT EDIT`, commit cùng nguồn, không sửa tay. Theo `docs/templates/diagram/STYLE.md`: font Noto Sans, cỡ chữ hiệu dụng ≥ 7,5 pt khi nhúng PDF, chữ không tràn khung, mũi tên trực giao và không đè nhau, mỗi hình một ý. Hình nhúng PDF dùng SVG; kiểm `{width=NN%}` trong spec. Ngoại lệ có ghi nguồn: hình upstream, waveform WaveDrom, ảnh chụp, biểu đồ số liệu (dùng bảng màu và font của `util/diagram/style.yml`). Sơ đồ mới phải xem bằng mắt (`.png`) trước khi commit.

## 7. Kiểm chứng
1. **Không ghi "PASS" khi chưa có kết quả thật.** Mỗi khối RTL có testbench dùng vector chính thức và mutation test (cố ý cài lỗi) chứng minh testbench bắt được lỗi.
2. **Test chia nhóm nhỏ, lỗi nhóm nào chạy lại nhóm đó** (`make sim IP=<ip> SIM=<sim> CONFIG=<cfg> TEST="<test> ..."`), khai báo trong `dv/<ip>/<ip>_tests.yml` theo yêu cầu (ví dụ TEST-CL1…CL9). Chạy toàn bộ suite `full` đúng **một lần** ở cuối, trước khi commit hoặc ghi vào `results/`. Mutation chỉ chạy lại mutant liên quan (`make mutate IP=<ip> ID=...`).
3. **Mutation phải đáng tin:** lỗi build của mutant KHÔNG tính là "bắt được" (báo `ERR`); mỗi bench mới phải có một mutant đối chứng không đổi gì và phải báo `LỌT`; mutant tương đương về chức năng thì gỡ khỏi danh sách kèm chú thích lý do, không giả vờ bắt được.
4. **Test mức SoC và mô phỏng:**
   - Mọi lệnh sim/build nặng bọc `( ulimit -v 4000000; timeout <giây> <lệnh> )` (riêng Quartus không đặt `ulimit -v`); máy 4 lõi, không chạy song song hai simulator nặng.
   - Wrapper và testbench dùng phép lặp hoặc lát cắt theo tham số phải kẹp tham số trong dải hợp lệ.
   - Giới hạn chu kỳ của test phải sát thời gian cần thật (mutant làm treo không được bắt test chờ hàng chục phút) và test dừng ngay khi thấy kết luận FAIL.
   - Verilator chỉ reset bất đồng bộ khi thấy **cạnh xuống**: testbench phải đưa reset lên 1 trước rồi mới hạ xuống 0.
   - Tham số chuỗi (như `RomInit`) trong `<ip>_tests.yml` phải kèm dấu nháy kép trong YAML, đường dẫn tương đối tính từ thư mục chạy `build/sim/<ip>/<bench>/<sim>_<cfg>`.
5. **Báo cáo số liệu:** dùng đúng thuật ngữ — "đã kiểm chứng bằng mô phỏng", "đã tổng hợp Quartus", "dự kiến, chưa chạy trên board"; không viết thứ chưa chạy thật như đã xảy ra.
