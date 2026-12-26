// File: uart_serial_agent.sv
// Tác giả: Phạm Chí Đạt
// Agent đường nối tiếp: gửi khung 8N1 vào chân thu ở thời gian bit tùy ý, giải mã chân phát (kiểm sườn theo lưới bit).
class uart_frame extends uvm_object;
  `uvm_object_utils(uart_frame)
  bit      [7:0] data;
  bit            stop_ok;
  real           dev;  // độ lệch sườn lớn nhất, đơn vị bit
  realtime       t0;
  function new(string name = "uart_frame");
    super.new(name);
  endfunction
endclass

class uart_serial_agent extends uvm_agent;
  `uvm_component_utils(uart_serial_agent)
  virtual uart_ctrl_if vif;
  uvm_analysis_port #(uart_frame) ap;
  realtime bit_t = 32 * 20ns;
  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  task send(bit [7:0] d, bit stop = 1, realtime t = 0);
    if (t == 0) t = bit_t;
    vif.rx = 0;
    #(t);
    for (int i = 0; i < 8; i++) begin
      vif.rx = d[i];
      #(t);
    end
    vif.rx = stop;
    #(t);
    vif.rx = 1;
  endtask

  // Ghi lệch lớn nhất của mọi sườn trong 9,5 bit kể từ start
  task watch_edges(uart_frame f);
    real x;
    forever begin
      @(vif.tx);
      x = ($realtime - f.t0) / bit_t;
      x = x - $floor(x + 0.5);
      if (x < 0) x = -x;
      if (x > f.dev) f.dev = x;
    end
  endtask

  task run_phase(uvm_phase phase);
    uart_frame f;
    forever begin
      @(negedge vif.tx);
      if (vif.rst_n !== 1) continue;
      f = uart_frame::type_id::create("f");
      f.t0 = $realtime;
      fork
        watch_edges(f);
        begin
          #(1.5 * bit_t);
          for (int i = 0; i < 8; i++) begin
            f.data[i] = vif.tx;
            #(bit_t);
          end
          f.stop_ok = vif.tx;
        end
        @(negedge vif.rst_n);
      join_any
      // watch_edges không tự kết thúc: khung xong hoặc bị reset
      disable fork;
      if (vif.rst_n === 1) ap.write(f);
    end
  endtask
endclass
