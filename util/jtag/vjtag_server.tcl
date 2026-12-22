# vjtag_server.tcl — máy chủ quét JTAG ảo chạy trong quartus_stp, phục vụ sw/pc_app/jtag_tool.py (D108, D109)
#
# Chạy (jtag_tool.py tự mở):  quartus_stp -t util/jtag/vjtag_server.tcl [chỉ_số_cáp] [chỉ_số_thiết_bị]
# Mở cáp USB-Blaster và chip FPGA, khóa thiết bị, rồi đọc lệnh từ stdin, mỗi dòng một lệnh:
#   ir <giá_trị>                   quét Virtual IR của instance 0 (sld_virtual_jtag) → in "ok"
#   dr <độ_dài> <hex> [<hex> ...]  quét Virtual DR lần lượt từng giá trị (hex, LSB dịch ra trước, đúng độ_dài bit),
#                                  sau mỗi lần quét chạy <idle> nhịp TCK ở Run-Test/Idle
#                                  → in các giá trị đã dịch ra (hex, cách nhau bởi dấu cách)
#   idle <n>                       đặt số nhịp Run-Test/Idle sau mỗi lần quét DR (mặc định 4) → in "ok".
#                                  USB-Blaster chỉ chạy TCK khi quét: bộ đồng bộ phía TCK của sysdbg_dtm cần các nhịp
#                                  này để phản hồi DMI kịp về trước Capture-DR kế tiếp (dtmcs.idle; đo trên board
#                                  2026-12-22: 0 nhịp → DMI bận, 2 nhịp → đúng)
#   quit                           mở khóa, đóng thiết bị, thoát
# Lỗi in "err <thông báo>". Dòng đầu in "ready <tên cáp> | <tên thiết bị>" khi đã sẵn sàng.
# Tham chiếu lệnh: Quartus Prime Pro/Standard Scripting Reference, gói ::quartus::jtag
# (get_hardware_names, get_device_names, open_device, device_lock, device_virtual_ir_shift,
#  device_virtual_dr_shift, device_run_test_idle).

package require ::quartus::jtag

fconfigure stdout -buffering line

proc reply {msg} {
  puts stdout $msg
  flush stdout
}

set hw_index 0
set idle_clocks 4
set dev_index -1
if {[llength $quartus(args)] >= 1} { set hw_index [lindex $quartus(args) 0] }
if {[llength $quartus(args)] >= 2} { set dev_index [lindex $quartus(args) 1] }

if {[catch {get_hardware_names} hws] || [llength $hws] == 0} {
  reply "err không thấy cáp JTAG (kiểm tra USB-Blaster, udev rule, jtagconfig)"
  exit 1
}
if {$hw_index >= [llength $hws]} {
  reply "err chỉ số cáp $hw_index vượt số cáp ([llength $hws]): $hws"
  exit 1
}
set hw [lindex $hws $hw_index]

if {[catch {get_device_names -hardware_name $hw} devs] || [llength $devs] == 0} {
  reply "err không thấy thiết bị trên chuỗi JTAG của $hw"
  exit 1
}
# Mặc định chọn thiết bị Cyclone IV E đầu tiên (EP4CE22 của DE0-Nano), không có thì lấy thiết bị đầu tiên
if {$dev_index < 0} {
  set dev_index 0
  for {set i 0} {$i < [llength $devs]} {incr i} {
    if {[string match "*EP4CE*" [lindex $devs $i]]} { set dev_index $i; break }
  }
}
set dev [lindex $devs $dev_index]

if {[catch {open_device -hardware_name $hw -device_name $dev} msg]} {
  reply "err open_device: $msg"
  exit 1
}
if {[catch {device_lock -timeout 10000} msg]} {
  reply "err device_lock: $msg"
  close_device
  exit 1
}

reply "ready $hw | $dev"

while {[gets stdin line] >= 0} {
  set words [split [string trim $line]]
  set cmd [lindex $words 0]
  if {$cmd eq ""} { continue }
  if {$cmd eq "quit"} { break }
  if {$cmd eq "ir"} {
    if {[catch {device_virtual_ir_shift -instance_index 0 -ir_value [lindex $words 1] -no_captured_ir_value} msg]} {
      reply "err ir: $msg"
    } else {
      reply "ok"
    }
    continue
  }
  if {$cmd eq "idle"} {
    set n [lindex $words 1]
    if {![string is integer -strict $n] || $n < 0} {
      reply "err idle: cần số nguyên ≥ 0"
    } else {
      set idle_clocks $n
      reply "ok"
    }
    continue
  }
  if {$cmd eq "dr"} {
    set len [lindex $words 1]
    set out {}
    set failed 0
    foreach v [lrange $words 2 end] {
      if {[catch {device_virtual_dr_shift -instance_index 0 -length $len -dr_value $v -value_in_hex} r]} {
        reply "err dr: $r"
        set failed 1
        break
      }
      if {$idle_clocks > 0} { device_run_test_idle -num_clocks $idle_clocks }
      lappend out $r
    }
    if {!$failed} { reply [join $out " "] }
    continue
  }
  reply "err lệnh lạ: $cmd"
}

catch {device_unlock}
catch {close_device}
