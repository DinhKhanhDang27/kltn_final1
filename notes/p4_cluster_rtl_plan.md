# Kế hoạch P4 — RTL sha256_cluster (ĐÃ DUYỆT 2026-12-14, phiên 04; quyết định D41)

Căn cứ: `docs/ip/sha256_cluster/sha256_cluster_spec.md` (BLK-SHA256CL-001), D27, D32, D34, D37, D39, D40, D41.
Mỗi module một file `.sv`, đặt tên theo guide, top và wrapper viết bằng AUTOINST (`util/vauto.sh`).
So với bản nháp phiên 03: sửa F1 (job đẩy ở đầu message, độ dài in-band) và F2 (FIFO CPU mang siêu dữ liệu từng word).

## 0. Việc đổi hạ tầng đầu P4
- Manifest: đổi `top: sha256_cluster`; khai báo lại `parameters` (NumCores 4, InFifoDepth 1024, ResFifoDepth 16,
  CpuFifoDepth 16, DoubleBuf 1); `depends: [apb_pkg, sha256, prim_fifo_sync]`; thêm các file rtl theo thứ tự.
- Xóa `lint/sha256_cluster.vlt` (waiver tạm); lint phải sạch không waiver.
- Cập nhật SPEC: mục Tham số (manifest là nguồn duy nhất), TBD-002/003, bảng "Hiện có".

## 1. Job và word FIFO vào — thêm vào `sha256_cluster_pkg`
- `job_kind_e {JobMsg, JobKeyIpad, JobKeyOpad, JobErr}`.
- `job_t` = {kind, frame_id, stream_id, mode, hmac, keyslot, chunk_idx, last_chunk, err_flags}.
  **Không có** `n_words`/`last_keep`: độ dài đi kèm dữ liệu (in-band).
- Word FIFO vào lane (36 bit) = `{last(1), bytes(3), data(32)}`. `bytes` chỉ có nghĩa khi `last = 1`:
  0..4 = số byte hợp lệ của word cuối (0 = message/đoạn rỗng), 7 = beat vi phạm tkeep.
  1024 × 36 = 4 M9K (chế độ 1K×9); kiểm lại ở P6.
- Độ dài byte của một job = 4·(số word − 1) + bytes (số word = 1 và bytes = 0 → 0 byte). Lane tự đếm.

## 2. `sha256_cluster_ingress`
- Vào: AXIS (`msg_*`), FIFO đường CPU, yêu cầu key job từ keyring, `en`, `src_sel`, `soft_rst`.
  Ra, cho từng lane i: `in_valid[i]`/`in_data[i]` (36 bit, vào FIFO vào), `job_valid[i]`/`job[i]`.
- **Đẩy job ở ĐẦU message/đoạn** (sửa F1): lane có job ngay khi word đầu tới nên FIFO vào đầy cũng không treo
  (FILE dài vài MB), và lane bắt đầu băm sớm.
- FSM (2 process): `StIdle` (chọn nguồn ở ranh giới message, chốt tuser/siêu dữ liệu CPU, kiểm hmac–slot–mode,
  chờ `key_pend` xử lý xong theo mục 4), `StData` (đẩy word vào FIFO lane `lane_q`, đếm `cnt_q`; đủ 1024 word hoặc `tlast`
  thì đóng: word cuối mang `last = 1` + `bytes`), `StNext` (VIDEO còn dữ liệu: `lane_q` ← +1, `chunk_idx` + 1, đẩy job mới;
  hết: `StIdle`), `StDrainErr` (nuốt tới `tlast`; job `JobErr` đã đẩy ở đầu), `StKey` (phát 16 word `buf ^ 0x36363636`
  hoặc `^ 0x5C5C5C5C` vào lane, job `JobKeyIpad`/`JobKeyOpad`; ipad rồi opad là hai lane liên tiếp, `last = 1`, `bytes = 4`).
- Kiểm tkeep ngay ở ingress: beat giữa `tkeep != 1111` hoặc beat cuối không dồn trái → đặt `ERR_FLAGS.proto`, gán `bytes = 7`
  cho word đó, đóng phần gửi (`last = 1`), rồi nuốt phần còn lại tới `tlast`. Lane thấy `bytes = 7` → kết quả `err = 1`.
- Lỗi biết từ đầu (hmac với slot chưa LOAD, hmac với VIDEO): đẩy job `JobErr` + cờ lỗi, nuốt dữ liệu, không vào FIFO lane.
- VIDEO rỗng: một job, một word `last = 1`, `bytes = 0`, `last_chunk = 1`. Chia hết 4096: đóng đoạn khi `tlast` trùng đủ
  1024 word → không mở đoạn mới rỗng (cần biết `tlast` cùng beat với word thứ 1024; word thứ 1024 mang `last = 1` khi `tlast`).
- `msg_tready_o = en && !src_sel && (FSM nhận) && (FIFO vào lane_q còn chỗ) && (hàng đợi job lane còn chỗ khi mở job)`.
- Đường CPU (sửa F2): FIFO CPU (`prim_fifo_sync`, Depth CpuFifoDepth) chứa mỗi phần tử
  `{word, sof, last, last_keep, mode, hmac, keyslot, stream_id, frame_id}` — chụp lúc ghi `CPU_DATA` (`word_qe`).
  Không có thanh ghi siêu dữ liệu dùng chung nên firmware đổi `CPU_MSG_CTRL` cho message sau mà không hỏng message trong FIFO.
  `sof = 1` ở phần tử đầu; `last_keep > 4` → `proto`. Message rỗng: `sof = 1, last = 1, last_keep = 0` + một lần ghi
  `CPU_DATA` bất kỳ (word bị bỏ) — chốt TBD-004. `CPU_FIFO_LVL.free` = chỗ trống; ghi khi đầy → `cpu_full`, bỏ word.

## 3. `sha256_cluster_lane` (× NumCores)
- Gồm: `prim_fifo_sync` vào (Depth = InFifoDepth, Width 36), hàng đợi job (`prim_fifo_sync`, Depth 4, Width `$bits(job_t)`),
  `sha256_engine`, FSM, bộ đệm kết quả một phần tử, bộ đếm byte và block của job hiện tại.
- FSM: `StIdle` (lấy job) → `StHeader` (VIDEO: 2 word `LeafMagic`, `chunk_idx`) → `StBody` (đọc FIFO vào tới word `last`;
  chuyển `bytes` thành `tkeep` cho beat cuối; `bytes = 0` → beat `tlast` với `tkeep = 0000`; VIDEO rỗng: word header cuối
  mang `tlast`, keep 1111; `bytes = 7` → ghi nhận lỗi, vẫn kết thúc message) → `StWaitInner` → (HMAC: `StOuter` 8 word digest,
  `InitLoad` + trạng thái opad + `len_off = 64`, `tlast`) → `StWaitOuter` → `StResult`.
  Job khóa: 16 word với `msg_nopad = 1`, `InitIv` rồi `StResult`. Job lỗi: sang `StResult` ngay (digest 0).
  HMAC bước trong: `InitLoad` + ipad + `len_off = 64`. Lane không nhận job khác khi đang HMAC.
- `len_bytes` = số byte dữ liệu (không tính header SVPL). `blocks` của job: ⌊(L + 8)/64⌋ + 1 với L = số byte đưa vào engine
  (VIDEO: len + 8 byte header); RAW = 1; bước ngoài HMAC = +1; job lỗi = 0. Cộng vào kết quả (`res_blocks`) để top cộng vào `PERF_BLOCKS`.
- Đầu ra: `res_valid/res_entry (res_entry_t)/res_kind/res_slot/res_blocks`, `res_ready` từ collect.

## 4. `sha256_cluster_keyring`
- Bộ đệm 16 word (`KEY_DATA` `_qe` ghi tuần tự, con trỏ quay vòng), `key_len`, `key_sel`.
- `load` (xung): nếu `len > 64` → cờ `keyslot`, bỏ; nếu `busy` → bỏ; ngược lại ghi nhận `key_pend = load`, `busy = 1`.
  `clear` (xung): nếu `busy` → bỏ; ngược lại `key_pend = clear`, `busy = 1`.
- **Hoãn lệnh key (D41, rủi ro 3):** `hmac_inflight` (+1 khi ingress nhận message HMAC, −1 khi collect lấy kết quả của nó).
  Ở `StIdle` của ingress, nếu `key_pend` thì không nhận message mới, chờ `hmac_inflight == 0`, rồi:
  load → ingress phát 2 job khóa (masking byte ≥ len thành 0 trước khi XOR pad); clear → xóa bộ đệm + `valid[KEY_SEL] = 0`.
  Ngữ nghĩa: message nhận trước lệnh dùng key cũ, nhận sau dùng key mới.
- Kết quả ipad/opad từ collect ghi vào slot; khi đủ cả hai: `valid[slot] = 1`, `busy = 0`, xóa bộ đệm.
  `KEY_STATUS.busy` = `key_pend` hoặc đang tính.
- Cổng đọc cho lane: `ipad_state[slot]`, `opad_state[slot]` (nối thẳng vào `msg_state_i` của engine). Không có đường tới reg.

## 5. `sha256_cluster_collect`
- Con trỏ vòng tròn `rr_q` đồng bộ với `lane_q` của ingress (cùng reset/`soft_rst` về 0). Đợi `lane[rr_q].res_valid`; job khóa →
  keyring; còn lại → FIFO kết quả (`prim_fifo_sync`, Depth ResFifoDepth, Width `ResEntryWidth`; đầy thì chờ); `rr_q` ← +1.
- Cộng `res_blocks` vào `PERF_BLOCKS`; −1 `hmac_inflight` khi kết quả của message HMAC được lấy.
- Snapshot: `res_meta_re` (xung từ reg_top) → nếu FIFO không rỗng thì pop và chốt `RES_*`.

## 6. `sha256_cluster` (top)
- Nối reg_top, ingress, lane (generate `g_lane`), keyring, collect; `irq_o`; `PERF_CYCLES` (có lane bận) và `PERF_BLOCKS`
  (cộng `res_blocks`, **không sửa IP `sha256`**); `soft_rst` kéo mọi module về trạng thái rỗng (không reset keyring).
- Kiểm tra tham số lúc elaborate (`NumCores` 1..8; Depth là lũy thừa của 2).

## 7. Rủi ro đã chốt (D41)
1. PERF_BLOCKS: lane tự tính theo độ dài (mục 3); không sửa engine.
2. Job khóa dùng hai lane liên tiếp, mọi job chiếm một lượt và đúng một kết quả; collect đi cùng vòng tròn nên không lệch.
3. Đổi key khi HMAC đang chạy: hoãn lệnh key tới khi `hmac_inflight = 0` (mục 4).
4. Deadlock: job đẩy ở đầu message nên lane luôn có job khi FIFO vào có dữ liệu; chuỗi chờ duy nhất là FIFO kết quả đầy ← firmware
   chưa đọc (backpressure thật, REQ-PERF-002). Hàng đợi job lane Depth 4. Kiểm bằng TEST-CL5.
5. Thông lượng: đoạn 4096 + 8 byte = 65 block × 65 cycle = 4225 cycle; 4 lane cần ≈ 0,97 word/cycle, vừa với nguồn 1 word/cycle
   → dự kiến ≈ 3,9×. Nếu < 3,5×: kiểm thời gian chuyển lane (mục tiêu 0 cycle chết giữa hai đoạn) và độ sâu hàng đợi job.
- TBD-008 (xóa bí mật trong lane): để sau P5, ghi trong SPEC. TBD-002 (FSM): điền ở P4 khi có RTL.

## 8. Thứ tự làm (nhãn model)
1. ~~Duyệt kế hoạch và chốt mục 7~~ (xong, Opus — plan mode).
2. Pkg: `job_t`, word FIFO vào; ingress + lane + test đơn vị bằng bench nhỏ (Sonnet).
3. keyring + collect + top + nối reg_top (Sonnet).
4. P5 kiểm chứng: mô hình Python D32/HMAC, 9 TEST-CL, mutants ≥ 10 (Sonnet; Haiku — flow-runner chạy).
5. P6: synth_prim/synth_compare thêm cluster (NumCores 1/2/4), SPEC điền kết quả, spec SoC v0.3 (Sonnet).

> **Cập nhật 2026-12-14 (D46):** mục "Hoãn lệnh key" (D41) đã bỏ: lệnh key thực hiện ngay, thứ tự do collect bảo đảm. Các mục trên giữ nguyên làm lịch sử.
