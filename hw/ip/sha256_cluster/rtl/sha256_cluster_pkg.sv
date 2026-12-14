// =============================================================================
// sha256_cluster_pkg.sv — Kiểu dữ liệu và hằng số dùng chung của sha256_cluster
//
// Tham chiếu: D27 (đoạn 4 KB), D32 (header leaf/node), D39 (hợp đồng cluster),
//             doc/SPEC.md (BLK-SHA256CL-001) §Biểu diễn dữ liệu.
// Quy ước tên theo docs/guidelines/naming_and_coding.md (D22).
// =============================================================================
package sha256_cluster_pkg;

  // Số lane tối đa (STATUS.busy rộng 8 bit)
  localparam int unsigned MaxCores = 8;

  // Số keyslot HMAC
  localparam int unsigned NumKeySlots = 4;

  // Chế độ VIDEO chia frame thành đoạn 4 KB = 1024 word dữ liệu (D27)
  localparam int unsigned ChunkWords = 1024;

  // Header của leaf (đoạn) và node (gốc) theo D32: "SVPL" và "SVPN" (ASCII, big-endian)
  localparam logic [31:0] LeafMagic = 32'h5356_504C;
  localparam logic [31:0] NodeMagic = 32'h5356_504E;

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

  localparam int unsigned MsgUserWidth = $bits(msg_user_t);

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

endpackage
