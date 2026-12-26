# Tổng hợp lỗi khi chạy UVM trên Vivado 2023.2

Người thực hiện: Phạm Chí Đạt · Ngày: 2026-12-25 · Phạm vi: 17 IP trong `dv/`, mỗi IP có `verif/uvm/` và `<ip>_testplan.csv`.

## 1. Lỗi RTL

Không phát hiện lỗi RTL nào còn lại. Suite `full` ngày 2026-12-26: 570/570 lượt PASS trên 17 IP (546 lượt mô phỏng của 217 sequence, 24 cấu hình sai tham số bị từ chối đúng lúc elaborate). Kết quả theo cấu hình ở `results/sim/<ip>/summary.csv`.

## 2. Lỗi của simulator (xsim 2023.2)

Các lỗi dưới đây thuộc về công cụ, không phải thiết kế. Testbench đã né; RTL giữ nguyên.

| Mã | Hiện tượng | Ảnh hưởng | Cách né |
|---|---|---|---|
| X1 | Mất phép gán của biến 1 bit trong `always_comb` có dạng `d = q; if (a) d = 0; if (b) begin d = 1; e = ...; end`. Biến đứng ở X. | `dmi_axi.resp_valid_d`; `sha256_cluster_ingress.lane_d` khi `NumCores` là 1 hoặc 2 | Testbench `force` biến bằng đúng phương trình của RTL |
| X2 | `randomize()` không áp ràng buộc | Mọi bài ngẫu nhiên | Bộ sinh số riêng `rnd()`, lặp lại theo `+SEED` |
| X3 | Toán tử `? :` trên hàng đợi trả về hàng đợi rỗng | Khóa HMAC trong testbench `sha256` thành rỗng | Dùng `if` |
| X4 | `x inside {hàng đợi chuỗi}` hoặc đọc `virtual interface` từ hàng đợi làm sập nhân mô phỏng | Testbench `axi_xbar` và phần dùng chung APB | So bằng vòng lặp, lấy interface từ component |
| X5 | `queue.pop_front()` hoặc ép kiểu `4'(...)` đặt thẳng vào đối số rộng hơn bị mở rộng sai | So sánh dữ liệu | Gán ra biến trước |
| X6 | `export "DPI-C"` nằm trong `generate` sinh tên hàm C không hợp lệ, xelab dừng | Ibex (mã vendor) | Biên dịch `ibex_wrapper` với `SYNTHESIS`, nên assertion nội bộ của Ibex không chạy |
| X7 | Hai tiến trình dùng chung một snapshot thì chạy nhầm sequence của nhau | Chạy song song | Mỗi lần chạy có thư mục snapshot riêng; flow kiểm tên sequence trong log |
| X8 | Vòng lặp giảm dần trong `always_comb` có `v = i[3:0]` giữ giá trị gán đầu thay vì gán cuối; viết `4'(i)` thì đúng | Ưu tiên giữa hai ngắt fast của Ibex (mã vendor): ra ngắt số lớn | Không kiểm ưu tiên giữa hai ngắt fast bằng UVM |
| X9 | Hai khối `always_comb` đọc biến của nhau và gán mặc định trước khi gán lại: xsim kích qua lại mãi tại một thời điểm | `dm_mem` của `riscv_dbg` (mã vendor): treo ở lần ghi cổng slave đầu tiên | Testbench `force` `go` và `cmdbusy_o` bằng phương trình của chúng |

### Cách tái hiện X1

```systemverilog
module m2 (input logic clk, rst_n, v, r, output logic q);
  logic d, rdy, hs;
  logic [31:0] e, eq;
  assign rdy = !q;
  assign hs  = v && rdy;
  always_comb begin
    d = q;
    e = eq;
    if (q && r) d = 1'b0;
    if (hs) begin d = 1'b1; e = 32'd5; end
  end
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin q <= 0; eq <= 0; end
    else begin q <= d; eq <= e; end
endmodule
```

Sau reset `q = 0`. Icarus 13.0 cho `d = 0`, và `d = 1` khi `v = 1`. xsim giữ `d = x` mãi. Bỏ lệnh gán `e` trong nhánh `if (hs)` thì xsim chạy đúng.

### Cách tái hiện X8

```systemverilog
always_comb begin
  a = 0;
  for (int i = 14; i >= 0; i--) if (irq[i]) a = i[3:0];
end
```

Với `irq = 15'h28`: Icarus cho `a = 3`, xsim cho `a = 5`. RTL của đồ án không có vòng lặp dạng này.

## 3. Phần kiểm chứng còn thiếu do lỗi simulator

- **X1:** giá trị của `resp_valid_d` và `lane_d` (khi `NumCores` là 1 hoặc 2) do testbench cấp, nên UVM không phát hiện được lỗi nằm đúng ở hai phương trình này. Hai phương trình đó đã được kiểm bằng Icarus và Verilator ở các phiên trước (`results/sim/dmi_axi`, `results/sim/sha256_cluster`). Muốn UVM kiểm được trên xsim thì viết lại hai phép gán này trong RTL thành một biểu thức, chức năng không đổi; việc này chưa làm vì phải chạy lại regression và tổng hợp.
- **X8:** ưu tiên giữa hai ngắt fast của Ibex chưa được kiểm ở mức IP. Mã vendor viết đúng (`ibex_controller.sv`, `gen_mfip_id`: số nhỏ hơn được ưu tiên).
- **X9:** hai tín hiệu `go` và `cmdbusy_o` của `dm_mem` do testbench cấp; phần còn lại của Debug Module chạy bằng mã thật.
- **X6:** assertion nội bộ của Ibex không chạy trong `ibex_wrapper`.

## 4. Phần kiểm chứng chưa chạy

- **Mutation:** đã chạy 51 mutant (3 mỗi IP) và 19 mutant đối chứng. Lần đầu có 3 mutant lọt (`uart` M29, `dmi_axi` A20, `obi_axi_bridge` O1); đã bổ sung kiểm tra và cả ba đều bị bắt. Các mutant còn lại chưa chạy với UVM, nên có thể còn lỗ hổng tương tự.
- **Monte Carlo SHA-256:** UVM kiểm 3 mốc đầu của NIST; bench cocotb trước đây kiểm 100 mốc.
