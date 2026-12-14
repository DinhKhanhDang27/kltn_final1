// =============================================================================
// apb_pkg.sv — Kiểu dữ liệu APB4 dùng chung cho mọi ngoại vi của đồ án
//
// Tham chiếu: AMBA APB Protocol Specification, ARM IHI 0024 Issue E (APB4 trong
//             docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf)
// Quy ước tên cổng (guide §3.1): <vai trò>_apb_req_i / <vai trò>_apb_rsp_o.
// Một Requester cấp apb_req_t, Completer trả apb_rsp_t.
// =============================================================================
package apb_pkg;

  localparam int unsigned AddrWidth = 32;
  localparam int unsigned DataWidth = 32;

  typedef struct packed {
    logic                   psel;
    logic                   penable;
    logic                   pwrite;
    logic [AddrWidth-1:0]   paddr;
    logic [DataWidth-1:0]   pwdata;
    logic [DataWidth/8-1:0] pstrb;
    logic [2:0]             pprot;
  } apb_req_t;

  typedef struct packed {
    logic                 pready;
    logic [DataWidth-1:0] prdata;
    logic                 pslverr;
  } apb_rsp_t;

endpackage
