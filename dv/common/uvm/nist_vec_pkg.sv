// File: nist_vec_pkg.sv
// Tác giả: Phạm Chí Đạt
// Đọc vector chính thức NIST CAVP (.rsp) trong docs/references/test_vectors: SHA-256 Short/Long, Monte Carlo và HMAC [L=32].
package nist_vec_pkg;
  typedef byte unsigned bytes_t[$];
  // đường dẫn tính từ thư mục chạy build/uvm/<ip>/<cfg>/runs/<seq>
  localparam string VecDir = "../../../../../../docs/references/test_vectors/";

  class nist_vec;
    bytes_t key;
    bytes_t msg;
    bytes_t md;  // digest hoặc MAC (MAC có thể bị cắt còn Tlen byte)
    int     nbyte;  // độ dài message ghi trong file, -1 nếu không ghi
  endclass

  function automatic byte unsigned hexv(byte unsigned c);
    if (c >= "0" && c <= "9") return c - "0";
    if (c >= "a" && c <= "f") return c - "a" + 10;
    return c - "A" + 10;
  endfunction

  function automatic bit is_hex(byte unsigned c);
    return (c >= "0" && c <= "9") || (c >= "a" && c <= "f") || (c >= "A" && c <= "F");
  endfunction

  function automatic bytes_t hex_bytes(string s, int from);
    for (int i = from; i + 1 < s.len() && is_hex(s[i]) && is_hex(s[i+1]); i += 2)
    hex_bytes.push_back(8'(hexv(s[i]) * 16 + hexv(s[i+1])));
  endfunction

  function automatic bit starts(string s, string p);
    return s.len() >= p.len() && s.substr(0, p.len() - 1) == p;
  endfunction

  // section khác rỗng: chỉ lấy vector sau dòng bắt đầu bằng section (HMAC.rsp có nhiều mục [L=..])
  function automatic void load_rsp(string file, string section, int max_n, ref nist_vec v[$]);
    int fd = $fopen({VecDir, file}, "r");
    string s;
    nist_vec cur = new();
    bit on = (section == "");
    int n;
    if (fd == 0) return;
    cur.nbyte = -1;
    while (v.size() < max_n && $fgets(
        s, fd
    ) > 0) begin
      if (s.len() > 1 && s[0] == "[" && section != "") on = starts(s, section);
      if (!on) continue;
      if (starts(s, "Len = ")) begin
        void'($sscanf(s, "Len = %d", n));
        cur.nbyte = n / 8;
      end
      if (starts(s, "Key = ")) cur.key = hex_bytes(s, 6);
      if (starts(s, "Msg = ")) cur.msg = hex_bytes(s, 6);
      if (starts(s, "Seed = ")) cur.msg = hex_bytes(s, 7);
      if (starts(s, "MD = ") || starts(s, "Mac = ")) begin
        cur.md = hex_bytes(s, starts(s, "MD = ") ? 5 : 6);
        if (cur.nbyte == 0) cur.msg.delete();
        v.push_back(cur);
        cur = new();
        cur.nbyte = -1;
      end
    end
    $fclose(fd);
  endfunction
endpackage
