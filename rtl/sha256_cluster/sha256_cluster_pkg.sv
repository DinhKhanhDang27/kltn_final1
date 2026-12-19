// =============================================================================
// sha256_cluster_pkg.sv — Kiểu dữ liệu và hằng số dùng chung của sha256_cluster
//
// Tham chiếu: D27 (đoạn 4 KB), D32 (header leaf/node), D39 (hợp đồng cluster),
//             docs/ip/sha256_cluster/sha256_cluster_spec.md (BLK-SHA256CL-001) §Biểu diễn dữ liệu.
// Quy ước tên theo docs/guidelines/naming_and_coding.md (D22).
// =============================================================================
package sha256_cluster_pkg;

  // Số lane tối đa (STATUS.busy rộng 8 bit)
  localparam int unsigned MaxCores = 8;

  // Số keyslot HMAC
  localparam int unsigned NumKeySlots = 4;

  // Chế độ VIDEO chia frame thành đoạn 4 KB = 1024 word dữ liệu (D27)
  localparam int unsigned ChunkWords = 1024;

  // Header của leaf (đoạn) theo D32: "SVPL" (ASCII, big-endian). Header node "SVPN" do firmware
  // ghép qua đường CPU (tầng 2 Merkle), phần cứng không dùng nên không khai báo ở đây.
  localparam logic [31:0] LeafMagic = 32'h5356_504C;

  // Chế độ của message (spec §3.4); 2'd3 dự trữ
  typedef enum logic [1:0] {
    ModeFile      = 2'd0,  // một message, SHA-256 chuẩn của cả message
    ModeVideo720  = 2'd1,  // chia đoạn 4 KB, mỗi đoạn một leaf SVPL
    ModeVideo1080 = 2'd2   // như ModeVideo720 (khác nhau ở phía ứng dụng)
  } msg_mode_e;

  // msg_tuser_i, lấy mẫu ở beat đầu của message (D28 mục 1, D39)
  typedef struct packed {
    logic [31:0] frame_id;
    logic [15:0] stream_id;
    msg_mode_e   mode;
    logic        hmac;       // message dùng HMAC (chỉ với ModeFile)
    logic [1:0]  keyslot;
  } msg_user_t;

  // Chỉ số bit của ERR_FLAGS (khớp data/sha256_cluster_regs.yml)
  localparam int unsigned ErrProto = 0;
  localparam int unsigned ErrKeySlot = 1;
  localparam int unsigned ErrCpuFull = 2;
  localparam int unsigned ErrMode = 3;
  localparam int unsigned NumErrFlags = 4;

  // Một phần tử của FIFO kết quả (một leaf, một digest/HMAC của message, hoặc message lỗi)
  typedef struct packed {
    logic [31:0]  frame_id;
    logic [15:0]  stream_id;
    msg_mode_e    mode;
    logic         hmac;
    logic         err;         // message lỗi: digest = 0
    logic [15:0]  chunk_idx;   // 0 với ModeFile
    logic         last_chunk;  // 1 với ModeFile
    logic [31:0]  len_bytes;   // số byte dữ liệu, không tính header SVPL
    logic [255:0] digest;      // H0 ở [255:224]
  } res_entry_t;

  localparam int unsigned ResEntryWidth = $bits(res_entry_t);

  // ---------------------------------------------------------------------------
  // Kiểu nội bộ của cluster (D41)
  // ---------------------------------------------------------------------------

  // Một word trong FIFO vào của lane: độ dài đi cùng dữ liệu (in-band).
  //   last = 1: word cuối của đoạn/message; info cho biết cách kết thúc:
  //     0..4 : word cuối của MESSAGE, có chừng đó byte hợp lệ (0 = rỗng, tkeep dồn trái)
  //     InfoChunkEnd: word cuối của một ĐOẠN (đủ 4 byte), còn đoạn tiếp theo (chỉ VIDEO)
  //     InfoKeepErr : beat vi phạm quy ước tkeep, message coi như lỗi
  //   last = 0: info không có nghĩa (ghi 0).
  localparam logic [2:0] InfoChunkEnd = 3'd5;
  localparam logic [2:0] InfoKeepErr = 3'd7;

  typedef struct packed {
    logic        last;
    logic [2:0]  info;
    logic [31:0] data;
  } in_word_t;

  // Loại job của một lane. Mỗi job tạo đúng một kết quả (D39).
  typedef enum logic [1:0] {
    JobMsg = 2'd0,  // message FILE hoặc một đoạn VIDEO (có thể HMAC)
    JobKeyIpad = 2'd1,  // keyring: nén K xor ipad (RAW), kết quả là trạng thái chuỗi
    JobKeyOpad = 2'd2,  // keyring: nén K xor opad (RAW)
    JobErr     = 2'd3   // message lỗi biết từ beat đầu: kết quả err = 1, không có dữ liệu
  } job_kind_e;

  // Job: ingress đẩy vào hàng đợi job của lane ở ĐẦU message/đoạn
  typedef struct packed {
    job_kind_e   kind;
    msg_user_t   user;       // với job khóa chỉ keyslot có nghĩa
    logic [15:0] chunk_idx;  // 0 với ModeFile
  } job_t;

  // Một beat của đường CPU (D41): word và siêu dữ liệu chụp lúc ghi CPU_DATA
  typedef struct packed {
    msg_user_t   user;
    logic        sof;
    logic        last;
    logic [2:0]  keep_cnt;  // số byte hợp lệ của word cuối (0..4)
    logic        keep_bad;  // last_keep > 4
    logic [31:0] data;
  } cpu_beat_t;

  // Kết quả một lane trả cho collect
  typedef struct packed {
    job_kind_e   kind;
    logic [1:0]  slot;    // keyslot của job khóa
    logic [31:0] blocks;  // số block đã nén của job (PERF_BLOCKS)
    res_entry_t  entry;
  } lane_res_t;

endpackage
