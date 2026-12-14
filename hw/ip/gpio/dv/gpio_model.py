"""Mô hình tham chiếu theo cycle của gpio (BLK-GPIO-001, D50, D63) — viết độc lập với RTL.

Không có chuẩn chính thức cho GPIO (OpenTitan gpio chỉ là tham khảo ý tưởng, docs/references/opensource/
opentitan_gpio/SPEC.md). Mô hình này viết từ mục "Hành vi chức năng chi tiết" của SPEC; mọi quy ước (độ trễ
đồng bộ, quy tắc chấp nhận của bộ lọc, thứ tự set/clear của w1c) có kiểm trực tiếp bằng giá trị cụ thể trong
test_gpio.py (không chỉ so với mô hình này).

Một lần gọi `step()` = một cạnh lên clk_i. Trạng thái luôn là trạng thái SAU cạnh trước; đầu vào của cạnh
(chân vào, giao dịch APB ở pha ACCESS) được lấy mẫu ngay trước cạnh.
"""

MASK32 = 0xFFFFFFFF

OFFS = {
    "DATA_OUT": 0x00, "OUT_SET": 0x04, "OUT_CLR": 0x08, "OUT_TGL": 0x0C, "DATA_OUT_RB": 0x10,
    "DATA_IN": 0x14, "INTR_RISE_EN": 0x18, "INTR_FALL_EN": 0x1C, "INTR_STATUS": 0x20, "INTR_EN": 0x24,
    "FILTER_EN": 0x28, "FILTER_CYCLES": 0x2C, "CFG": 0x30,
}
WINDOW = 0x40          # cửa sổ giải mã 6 bit (addr_width = 6)
CYCLES_MASK = 0xFFFFF  # FILTER_CYCLES rộng 20 bit


class GpioModel:
    def __init__(self, num_out=32, num_in=32):
        self.num_out, self.num_in = num_out, num_in
        self.omask = (1 << num_out) - 1
        self.imask = (1 << num_in) - 1
        self.reset()

    def reset(self):
        self.s1 = self.s2 = 0          # hai flop đồng bộ
        self.acc = 0                   # giá trị đã được bộ lọc chấp nhận
        self.run = [0] * self.num_in   # số cycle liên tiếp sync2 khác acc
        self.val_prev = 0              # val của cycle trước (phát hiện sườn)
        self.out = 0
        self.pending = None            # lệnh ghi đầu ra có hiệu lực ở cạnh kế tiếp (độ trễ xung qe của reggen)
        self.rise_en = self.fall_en = self.intr_en = self.filter_en = 0
        self.cycles = 0
        self.status = 0

    # ------------------------------------------------------------------ quan sát (tổ hợp từ trạng thái)
    def val(self):
        """Giá trị chân sau đồng bộ và (nếu bật theo chân) sau lọc."""
        return ((self.acc & self.filter_en) | (self.s2 & ~self.filter_en)) & self.imask

    def irq(self):
        return int((self.status & self.intr_en & self.imask) != 0)

    def gpio_out(self):
        return self.out

    def peek(self, access):
        """(rdata, pslverr) mà giao dịch ACCESS `access` nhận được nếu xảy ra ở cạnh tới."""
        kind, addr = access[0], access[1]
        a = addr & (WINDOW - 1)
        name = next((n for n, o in OFFS.items() if o == a and addr & 3 == 0), None)
        if name is None:
            return 0, 1
        if kind == "w":
            strb = access[3]
            return 0, int(strb != 0xF)
        rd = {
            "DATA_OUT": 0, "OUT_SET": 0, "OUT_CLR": 0, "OUT_TGL": 0,
            "DATA_OUT_RB": self.out, "DATA_IN": self.val(),
            "INTR_RISE_EN": self.rise_en, "INTR_FALL_EN": self.fall_en, "INTR_STATUS": self.status,
            "INTR_EN": self.intr_en, "FILTER_EN": self.filter_en, "FILTER_CYCLES": self.cycles,
            "CFG": self.num_out | (self.num_in << 8),
        }[name]
        return rd, 0

    # ------------------------------------------------------------------ một cạnh clock
    def step(self, pin, access=None):
        """pin: giá trị gpio_in_i ngay trước cạnh; access: None | ('r', addr) | ('w', addr, data, strb)."""
        pin &= self.imask
        fen, fcyc = self.filter_en, self.cycles    # bộ lọc dùng giá trị thanh ghi TRƯỚC cạnh này
        # 1. giá trị thấy được trong cycle này và sự kiện sườn
        v = self.val()
        rise = v & ~self.val_prev
        fall = ~v & self.val_prev
        ev = ((rise & self.rise_en) | (fall & self.fall_en)) & self.imask

        # 2. đầu ra: áp dụng lệnh ghi đã nhận ở cạnh trước (ưu tiên DATA_OUT > SET > CLR > TGL, xem SPEC)
        out = self.out
        if self.pending is not None:
            op, m = self.pending
            m &= self.omask
            out = {"DATA_OUT": m, "OUT_SET": out | m, "OUT_CLR": out & ~m, "OUT_TGL": out ^ m}[op]
        self.pending = None

        # 3. giao dịch APB ghi ở cạnh này
        clear = 0
        if access is not None and access[0] == "w":
            _, addr, data, strb = access
            _, err = self.peek(access)
            if not err:
                name = next(n for n, o in OFFS.items() if o == addr & (WINDOW - 1))
                data &= MASK32
                if name in ("DATA_OUT", "OUT_SET", "OUT_CLR", "OUT_TGL"):
                    self.pending = (name, data)
                elif name == "INTR_STATUS":
                    clear = data
                elif name == "INTR_RISE_EN":
                    self.rise_en = data
                elif name == "INTR_FALL_EN":
                    self.fall_en = data
                elif name == "INTR_EN":
                    self.intr_en = data
                elif name == "FILTER_EN":
                    self.filter_en = data
                elif name == "FILTER_CYCLES":
                    self.cycles = data & CYCLES_MASK
                # DATA_OUT_RB, DATA_IN, CFG là ro: ghi bị bỏ qua, không lỗi

        # 4. w1c: sự kiện thắng lệnh xóa cùng cycle
        self.status = ((self.status & ~clear) | ev) & MASK32

        # 5. bộ lọc (dùng sync2, acc, filter_en, cycles của cycle này)
        need = max(fcyc, 1)
        for i in range(self.num_in):
            s2b, accb = (self.s2 >> i) & 1, (self.acc >> i) & 1
            if not (fen >> i) & 1:
                self.acc = (self.acc & ~(1 << i)) | (s2b << i)
                self.run[i] = 0
            elif s2b != accb:
                self.run[i] += 1
                if self.run[i] >= need:
                    self.acc = (self.acc & ~(1 << i)) | (s2b << i)
                    self.run[i] = 0
            else:
                self.run[i] = 0

        # 6. đồng bộ và các thanh ghi trễ
        self.out = out
        self.val_prev = v
        self.s2 = self.s1
        self.s1 = pin
