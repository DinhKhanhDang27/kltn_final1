"""Testbench cocotb cho uart (BLK-UART-001, D49, D60..D62) — bộ TEST-UART1…UART7.

Không có chuẩn chính thức cho khung 8N1 (ngoài tài liệu của IP), nên kiểm chứng bằng MÔ HÌNH BIT-LEVEL ĐỘC LẬP:
  - mô hình phát (`frame_levels`, `UartTb.send_byte`): sinh dạng sóng 8N1 theo thời gian thực (ns) ở baud và sai số tùy ý,
    không dùng bất kỳ tín hiệu nội bộ nào của RTL;
  - mô hình thu (`decode_trace`): giải mã dạng sóng của chân uart_tx_o từ danh sách (thời điểm, mức) bằng cách
    lấy mẫu giữa bit theo thời gian lý tưởng, kiểm start = 0, stop = 1, độ lệch của mọi sườn so với lưới bit,
    và khoảng cách start-start giữa các khung liên tiếp (160 tick x16 theo công thức NCO).
Khung 8N1: start 0, 8 bit dữ liệu LSB trước, stop 1, mức nghỉ 1; baud = f_clk * nco / 2^20 (f_clk = 50 MHz).
"""
import bisect
import os
import random

import cocotb
from apb_master import ApbMaster
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Edge, RisingEdge, Timer
from cocotb.utils import get_sim_time

F_CLK = 50e6
CLK_NS = 20

# Offset thanh ghi (rtl/uart/uart_regs.yml)
INTR_STATE, INTR_ENABLE, CTRL, STATUS, RDATA, WDATA, FIFO_CTRL, FIFO_STATUS = 0x00, 0x04, 0x08, 0x0C, 0x10, 0x14, 0x18, 0x1C
# Bit INTR_STATE / INTR_ENABLE
I_TXWM, I_RXWM, I_TXE, I_OVF, I_FE = 1, 2, 4, 8, 16
# Bit STATUS
S_TXFULL, S_TXEMPTY, S_TXIDLE, S_RXFULL, S_RXEMPTY, S_RXIDLE = 1, 2, 4, 8, 16, 32
FIFO = 16


def tm(ns):
    """Timer theo ns, làm tròn về ps (độ chính xác mô phỏng 1 ps)."""
    return Timer(round(ns * 1000), unit="ps")


def nco_for(baud):
    """Giá trị CTRL.nco cho baud mong muốn: nco = 2^20 * baud / f_clk, làm tròn."""
    return round((1 << 20) * baud / F_CLK)


def baud_actual(nco):
    return nco * F_CLK / (1 << 20)


def ctrl_word(nco, tx_en=1, rx_en=1, loop=0):
    return (nco << 16) | (loop << 2) | (rx_en << 1) | tx_en


# ----------------------------------------------------------------------------- mô hình tham chiếu (độc lập RTL)
def frame_levels(byte, stop=1):
    """Dạng sóng một khung 8N1: start, 8 bit LSB trước, stop."""
    return [0] + [(byte >> i) & 1 for i in range(8)] + [stop]


def decode_trace(trace, T):
    """Giải mã dạng sóng (danh sách (t_ns, mức), mức đầu tiên là mức nghỉ 1) thành các khung 8N1.
    Mỗi khung: dict(byte, t0, start_ok, stop_ok, dev). dev = độ lệch lớn nhất (đơn vị bit) của các sườn trong khung
    so với lưới bit lý tưởng bắt đầu ở t0."""
    times = [t for t, _ in trace]

    def level_at(t):
        return trace[bisect.bisect_right(times, t) - 1][1]

    falls = [t for (t, v), (_, vp) in zip(trace[1:], trace) if v == 0 and vp == 1]
    frames, busy_until = [], -1.0
    for t0 in falls:
        if t0 < busy_until:
            continue
        bits = [level_at(t0 + (k + 0.5) * T) for k in range(10)]
        byte = sum(bits[1 + i] << i for i in range(8))
        dev = 0.0
        for t, _ in trace:
            if t0 < t < t0 + 9.5 * T:
                x = (t - t0) / T
                dev = max(dev, abs(x - round(x)))
        frames.append(dict(byte=byte, t0=t0, start_ok=bits[0] == 0, stop_ok=bits[9] == 1, dev=dev))
        busy_until = t0 + 9.5 * T
    return frames


def spacing_ns(nco):
    """Khoảng cách start-start của hai khung liên tiếp không có khe: 160 tick x16, tick trung bình 65536/nco clock."""
    return 160 * 65536 / nco * CLK_NS


# ----------------------------------------------------------------------------- testbench
class UartTb:
    def __init__(self, dut):
        self.dut = dut
        self.apb = ApbMaster(dut)
        self.trace = []
        self.mon = None
        cocotb.start_soon(Clock(dut.clk_i, CLK_NS, unit="ns").start())

    async def reset(self):
        d = self.dut
        d.uart_rx_i.value = 1
        self.apb.idle()
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 3)
        d.rst_ni.value = 1
        await ClockCycles(d.clk_i, 2)
        self.trace = [(get_sim_time("ns"), int(d.uart_tx_o.value))]
        if self.mon is not None:
            self.mon.cancel()
        self.mon = cocotb.start_soon(self._monitor())

    async def _monitor(self):
        while True:
            await Edge(self.dut.uart_tx_o)
            self.trace.append((get_sim_time("ns"), int(self.dut.uart_tx_o.value)))

    # ---- APB
    async def wr(self, addr, data):
        await self.apb.write(addr, data)

    async def rd(self, addr):
        return await self.apb.read(addr)

    async def setup(self, baud=115200, tx_en=1, rx_en=1, loop=0):
        await self.wr(CTRL, ctrl_word(nco_for(baud), tx_en, rx_en, loop))

    async def status(self):
        return await self.rd(STATUS)

    async def rxlvl(self):
        return ((await self.rd(FIFO_STATUS)) >> 16) & 0x1F

    async def txlvl(self):
        return (await self.rd(FIFO_STATUS)) & 0x1F

    async def drain_rx(self):
        out = []
        for _ in range(await self.rxlvl()):
            out.append(await self.rd(RDATA))
        return out

    async def send_tx(self, data):
        for b in data:
            await self.wr(WDATA, b)

    async def wait_tx_idle(self, limit_ns=5e7):
        t_end = get_sim_time("ns") + limit_ns
        while not (await self.status()) & S_TXIDLE:
            assert get_sim_time("ns") < t_end, "bộ phát không về rảnh"
        await ClockCycles(self.dut.clk_i, 4)

    async def irq(self):
        await ClockCycles(self.dut.clk_i, 2)
        await tm(1)
        return int(self.dut.irq_o.value)

    # ---- mô hình phát: lái chân uart_rx_i theo thời gian thực
    async def send_levels(self, levels, T):
        for lv in levels:
            self.dut.uart_rx_i.value = lv
            await tm(T)

    async def send_byte(self, byte, T, stop=1):
        await self.send_levels(frame_levels(byte, stop), T)
        self.dut.uart_rx_i.value = 1

    async def send_bytes(self, data, T, gap_bits=0):
        for b in data:
            await self.send_byte(b, T)
            if gap_bits:
                await tm(gap_bits * T)

    # ---- kiểm tra khung phát ra
    def check_tx(self, expect, baud, check_spacing=True, nco=None):
        T = 1e9 / baud
        frames = decode_trace(self.trace, T)
        got = [f["byte"] for f in frames]
        assert got == list(expect), f"TX: nhận {[hex(x) for x in got]}, mong đợi {[hex(x) for x in expect]}"
        for f in frames:
            assert f["start_ok"] and f["stop_ok"], f"TX: khung {f['byte']:#x} sai start/stop"
            assert f["dev"] < 0.1, f"TX: sườn lệch lưới bit {f['dev']:.3f} bit"
        if check_spacing and nco is not None:
            for a, b in zip(frames, frames[1:]):
                d = b["t0"] - a["t0"]
                assert abs(d - spacing_ns(nco)) <= 2 * CLK_NS, \
                    f"TX: khoảng start-start {d:.0f} ns, mong đợi {spacing_ns(nco):.0f} ns"
        return frames


def rand_bytes(rng, n):
    return [rng.randrange(256) for _ in range(n)]


EDGE_BYTES = [0x00, 0xFF, 0x55, 0xAA, 0x01, 0x80, 0xA5, 0x5A]


# ============================================================================= TEST-UART1: thanh ghi
@cocotb.test()
async def test_reset_values(dut):
    tb = UartTb(dut)
    await tb.reset()
    await ClockCycles(dut.clk_i, 4)
    # Sự kiện mức tx_watermark (mức 0 < txilvl 1) và tx_empty đã đặt bit từ sau reset (D61)
    assert await tb.rd(INTR_STATE) == I_TXWM | I_TXE
    assert await tb.rd(INTR_ENABLE) == 0
    assert await tb.rd(CTRL) == (nco_for(115200) << 16) == (2416 << 16)
    assert await tb.rd(STATUS) == S_TXEMPTY | S_TXIDLE | S_RXEMPTY | S_RXIDLE
    assert await tb.rd(RDATA) == 0
    assert await tb.rd(WDATA) == 0
    assert await tb.rd(FIFO_CTRL) == (1 << 2) | (1 << 7)
    assert await tb.rd(FIFO_STATUS) == 0
    assert int(dut.irq_o.value) == 0
    assert int(dut.uart_tx_o.value) == 1


@cocotb.test()
async def test_reg_access(dut):
    tb = UartTb(dut)
    await tb.reset()
    # rw: chỉ các bit khai báo giữ giá trị
    await tb.wr(INTR_ENABLE, 0xFFFFFFFF)
    assert await tb.rd(INTR_ENABLE) == 0x1F
    await tb.wr(INTR_ENABLE, 0)
    await tb.wr(CTRL, 0xFFFFFFFF)
    assert await tb.rd(CTRL) == 0xFFFF0007
    await tb.wr(CTRL, 0x12340000 | 0b101)
    assert await tb.rd(CTRL) == 0x12340005
    await tb.wr(CTRL, 0)                         # tắt hết để không có hoạt động nền
    await tb.wr(FIFO_CTRL, 0xFFFFFFFF)           # w1p đọc ra 0; rxilvl = txilvl = 31
    assert await tb.rd(FIFO_CTRL) == (31 << 2) | (31 << 7)
    await tb.wr(FIFO_CTRL, (3 << 2) | (5 << 7))
    assert await tb.rd(FIFO_CTRL) == (3 << 2) | (5 << 7)
    # ro: ghi bị bỏ qua, không lỗi
    st = await tb.rd(STATUS)
    await tb.wr(STATUS, 0xFFFFFFFF)
    await tb.wr(RDATA, 0xFFFFFFFF)
    await tb.wr(FIFO_STATUS, 0xFFFFFFFF)
    assert await tb.rd(STATUS) == st
    assert await tb.rd(FIFO_STATUS) == 0
    # wo: đọc ra 0
    await tb.wr(CTRL, 0)
    await tb.wr(WDATA, 0xA5)
    assert await tb.rd(WDATA) == 0
    assert await tb.txlvl() == 1
    # w1c: ghi 0 không đổi; ghi 1 vào bit điều kiện còn đúng thì bit vẫn đặt (set thắng)
    await tb.wr(FIFO_CTRL, 1 << 7 | 1 << 2)
    s0 = await tb.rd(INTR_STATE)
    await tb.wr(INTR_STATE, 0)
    assert await tb.rd(INTR_STATE) == s0
    # cả 8 word của cửa sổ 32 byte đều có thanh ghi (bit địa chỉ cao do crossbar giải mã), nên lỗi chỉ gồm:
    # địa chỉ không căn word và PSTRB không đầy đủ: PSLVERR
    await tb.apb.read(0x02, expect_err=True)
    await tb.apb.write(CTRL, 0xFF, strb=0x3, expect_err=True)
    assert await tb.rd(CTRL) == 0                # ghi lỗi không đổi gì


# ============================================================================= TEST-UART2: bộ phát
@cocotb.test()
async def test_tx_frames_115200(dut):
    tb = UartTb(dut)
    await tb.reset()
    rng = random.Random(11)
    data = EDGE_BYTES + rand_bytes(rng, 7)
    await tb.setup(115200, rx_en=0)
    await tb.send_tx(data)
    await tb.wait_tx_idle()
    tb.check_tx(data, 115200, nco=nco_for(115200))
    assert nco_for(115200) == 2416
    assert (await tb.status()) & S_TXIDLE


@cocotb.test()
async def test_tx_bauds(dut):
    tb = UartTb(dut)
    for baud, n in ((57600, 5), (921600, 12), (9600, 3), (230400, 6)):
        await tb.reset()
        rng = random.Random(baud)
        data = [0x00, 0xFF, 0xA5, 0x5A, 0x81][:n] + rand_bytes(rng, max(0, n - 5))
        await tb.setup(baud, rx_en=0)
        await tb.send_tx(data)
        await tb.wait_tx_idle(2e8)
        tb.check_tx(data, baud, nco=nco_for(baud))


@cocotb.test()
async def test_tx_status_flags(dut):
    """STATUS.txidle chỉ lên khi khung cuối đã gửi xong, dù FIFO TX đã rỗng từ lúc bắt đầu khung."""
    tb = UartTb(dut)
    await tb.reset()
    await tb.setup(115200, tx_en=0, rx_en=0)
    T = 1e9 / 115200
    await tb.wr(WDATA, 0x3C)
    await tb.wr(INTR_STATE, I_TXE | I_TXWM)       # FIFO TX không rỗng nên xóa được
    assert (await tb.rd(INTR_STATE)) & I_TXE == 0
    await tb.setup(115200, tx_en=1, rx_en=0)
    seen_empty_busy = False
    while True:
        st = await tb.status()
        now = get_sim_time("ns")
        if st & S_TXIDLE:
            t0 = tb.trace[1][0]
            assert now >= t0 + 9.9 * T, "txidle lên trước khi khung phát xong"
            break
        if st & S_TXEMPTY:
            seen_empty_busy = True
            # tx_empty theo FIFO (D62), không chờ bộ dịch gửi xong
            assert (await tb.rd(INTR_STATE)) & I_TXE, "tx_empty chưa đặt dù FIFO TX đã rỗng"
    assert seen_empty_busy, "không thấy trạng thái FIFO rỗng nhưng bộ phát còn bận"
    tb.check_tx([0x3C], 115200)


@cocotb.test()
async def test_tx_en_gating(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 115200
    await tb.setup(115200, tx_en=0, rx_en=0)
    await tb.send_tx([0x11, 0x22, 0x33])
    await tm(12 * T)
    assert len(tb.trace) == 1, "tx_en = 0 nhưng chân phát đã đổi mức"
    assert await tb.txlvl() == 3
    # bật: gửi 3 byte; tắt giữa khung đầu: khung đầu gửi xong, hai byte còn lại nằm lại
    await tb.setup(115200, tx_en=1, rx_en=0)
    await tm(3 * T)
    await tb.setup(115200, tx_en=0, rx_en=0)
    await tm(25 * T)
    frames = tb.check_tx([0x11], 115200)
    assert len(frames) == 1
    assert await tb.txlvl() == 2
    assert not (await tb.status()) & S_TXIDLE
    await tb.setup(115200, tx_en=1, rx_en=0)
    await tb.wait_tx_idle()
    tb.check_tx([0x11, 0x22, 0x33], 115200)


@cocotb.test()
async def test_tx_fifo_full_and_reset(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 115200
    await tb.setup(115200, tx_en=0, rx_en=0)
    data = list(range(0x30, 0x30 + 17))
    await tb.send_tx(data)                       # byte thứ 17 phải bị bỏ
    assert await tb.txlvl() == FIFO
    st = await tb.status()
    assert st & S_TXFULL and not st & S_TXEMPTY
    await tb.setup(115200, tx_en=1, rx_en=0)
    await tb.wait_tx_idle()
    tb.check_tx(data[:16], 115200, nco=nco_for(115200))
    # txrst: xóa FIFO, không gửi gì; byte đang gửi dở thì vẫn gửi xong
    await tb.reset()
    await tb.setup(115200, tx_en=0, rx_en=0)
    await tb.send_tx([1, 2, 3, 4, 5])
    await tb.wr(FIFO_CTRL, (1 << 1) | (1 << 2) | (1 << 7))
    assert await tb.txlvl() == 0
    assert (await tb.status()) & S_TXEMPTY
    await tb.setup(115200, tx_en=1, rx_en=0)
    await tm(15 * T)
    assert len(tb.trace) == 1
    await tb.send_tx([0x77, 0x88])
    await tm(2 * T)                # 0x77 đang gửi
    await tb.wr(FIFO_CTRL, (1 << 1) | (1 << 2) | (1 << 7))   # xóa 0x88 còn trong FIFO
    await tb.wait_tx_idle()
    tb.check_tx([0x77], 115200)


# ============================================================================= TEST-UART3: bộ thu
@cocotb.test()
async def test_rx_basic(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 115200
    rng = random.Random(23)
    data = EDGE_BYTES + rand_bytes(rng, 24)
    await tb.setup(115200, tx_en=0)
    got = []
    for i in range(0, len(data), 8):             # nhóm 8 byte, khung liên tiếp không khe
        await tb.send_bytes(data[i:i + 8], T)
        await ClockCycles(dut.clk_i, 8)
        assert not (await tb.status()) & S_RXEMPTY
        got += await tb.drain_rx()
    assert got == data
    assert (await tb.rd(INTR_STATE)) & (I_OVF | I_FE) == 0
    assert (await tb.status()) & (S_RXEMPTY | S_RXIDLE) == S_RXEMPTY | S_RXIDLE


@cocotb.test()
async def test_rx_bauds(dut):
    tb = UartTb(dut)
    for baud in (57600, 921600, 9600, 230400):
        await tb.reset()
        T = 1e9 / baud
        rng = random.Random(baud + 1)
        data = [0x00, 0xFF, 0x55, 0x81] + rand_bytes(rng, 4)
        await tb.setup(baud, tx_en=0)
        await tb.send_bytes(data, T, gap_bits=1)
        await ClockCycles(dut.clk_i, 8)
        assert await tb.drain_rx() == data, f"RX sai ở {baud} baud"
        assert (await tb.rd(INTR_STATE)) & (I_OVF | I_FE) == 0


@cocotb.test()
async def test_rx_baud_tolerance(dut):
    """Bộ phát ngoài lệch baud: ±2% (yêu cầu) và ±4% (còn dư so với giới hạn lý thuyết ~±5%)."""
    tb = UartTb(dut)
    rng = random.Random(31)
    for err in (-0.04, -0.02, 0.0, 0.02, 0.04):
        await tb.reset()
        T = 1e9 / 115200 * (1 + err)
        data = [0x00, 0xFF, 0x80, 0x01] + rand_bytes(rng, 4)
        await tb.setup(115200, tx_en=0)
        await tb.send_bytes(data, T)
        await ClockCycles(dut.clk_i, 8)
        assert await tb.drain_rx() == data, f"RX sai khi lệch baud {err:+.0%}"
        assert (await tb.rd(INTR_STATE)) & (I_OVF | I_FE) == 0, f"cờ lỗi khi lệch baud {err:+.0%}"


@cocotb.test()
async def test_rx_glitch(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 115200
    await tb.setup(115200, tx_en=0)
    for frac in (0.1, 0.25, 0.4):                # xung thấp hẹp hơn nửa bit: bị lọc, không phải start bit
        dut.uart_rx_i.value = 0
        await tm(frac * T)
        dut.uart_rx_i.value = 1
        await tm(3 * T)
        assert await tb.rxlvl() == 0
        assert (await tb.status()) & S_RXIDLE
        assert (await tb.rd(INTR_STATE)) & (I_FE | I_OVF) == 0
    await tb.send_byte(0x6B, T)
    await ClockCycles(dut.clk_i, 8)
    assert await tb.drain_rx() == [0x6B]


@cocotb.test()
async def test_rx_frame_err(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 115200
    await tb.setup(115200, tx_en=0)
    # stop = 0: báo lỗi, byte bị bỏ
    await tb.send_levels(frame_levels(0x5A, stop=0), T)
    dut.uart_rx_i.value = 1
    await tm(2 * T)
    assert (await tb.rd(INTR_STATE)) & I_FE
    assert await tb.rxlvl() == 0
    await tb.send_byte(0xC3, T)                  # khung đúng sau đó vẫn thu được
    await ClockCycles(dut.clk_i, 8)
    assert await tb.drain_rx() == [0xC3]
    assert (await tb.rd(INTR_STATE)) & I_FE      # cờ dính tới khi xóa
    await tb.wr(INTR_STATE, I_FE)
    assert (await tb.rd(INTR_STATE)) & I_FE == 0
    # break: đường giữ thấp nhiều bit rồi lên: đúng một lỗi, không sinh byte rác
    dut.uart_rx_i.value = 0
    await tm(25 * T)
    dut.uart_rx_i.value = 1
    await tm(2 * T)
    assert (await tb.rd(INTR_STATE)) & I_FE
    assert await tb.rxlvl() == 0, "break sinh byte rác"
    await tb.wr(INTR_STATE, I_FE)
    await tb.send_byte(0x3E, T)
    await ClockCycles(dut.clk_i, 8)
    assert await tb.drain_rx() == [0x3E]
    assert (await tb.rd(INTR_STATE)) & I_FE == 0


@cocotb.test()
async def test_rx_overflow(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 115200
    await tb.setup(115200, tx_en=0)
    data = list(range(0xE0, 0xE0 + 17))
    await tb.send_bytes(data, T)
    await ClockCycles(dut.clk_i, 8)
    assert await tb.rxlvl() == FIFO
    assert (await tb.status()) & S_RXFULL
    assert (await tb.rd(INTR_STATE)) & I_OVF
    assert await tb.drain_rx() == data[:16]      # byte thứ 17 bị bỏ, 16 byte đầu nguyên vẹn đúng thứ tự
    await tb.send_bytes([0x12, 0x34], T)
    await ClockCycles(dut.clk_i, 8)
    assert await tb.drain_rx() == [0x12, 0x34]
    assert (await tb.rd(INTR_STATE)) & I_OVF     # dính tới khi xóa
    await tb.wr(INTR_STATE, I_OVF)
    assert (await tb.rd(INTR_STATE)) & I_OVF == 0
    assert (await tb.status()) & S_RXFULL == 0


@cocotb.test()
async def test_rx_en_gating(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 115200
    await tb.setup(115200, tx_en=0, rx_en=0)
    await tb.send_bytes([0x99, 0x66], T)         # rx_en = 0: bỏ qua hoàn toàn
    assert await tb.rxlvl() == 0
    assert (await tb.rd(INTR_STATE)) & (I_FE | I_OVF) == 0
    await tb.setup(115200, tx_en=0, rx_en=1)
    # tắt rx_en giữa khung: bỏ khung đang thu
    task = cocotb.start_soon(tb.send_byte(0x2D, T))
    await tm(4.5 * T)
    await tb.setup(115200, tx_en=0, rx_en=0)
    await task
    await tm(T)
    await tb.setup(115200, tx_en=0, rx_en=1)
    await tm(3 * T)
    assert await tb.rxlvl() == 0
    assert (await tb.status()) & S_RXIDLE
    await tb.send_byte(0xD2, T)
    await ClockCycles(dut.clk_i, 8)
    assert await tb.drain_rx() == [0xD2]


# ============================================================================= TEST-UART4: FIFO và watermark
@cocotb.test()
async def test_watermarks(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 921600
    await tb.setup(921600, tx_en=0)
    # ---- RX: rx_watermark = (mức >= rxilvl), quét ngưỡng 0..17 và 31 tại các mức 0, 1, 5, 16
    fed = 0
    for level in (0, 1, 5, 16):
        await tb.send_bytes(list(range(fed, level)), T)
        await ClockCycles(dut.clk_i, 8)
        fed = level
        assert await tb.rxlvl() == level
        for thr in list(range(0, 18)) + [31]:
            await tb.wr(FIFO_CTRL, (thr << 2) | (1 << 7))
            await tb.wr(INTR_STATE, I_RXWM)
            got = bool((await tb.rd(INTR_STATE)) & I_RXWM)
            assert got == (level >= thr), f"rx_watermark: mức {level}, ngưỡng {thr}: {got}"
    # sự kiện mức: dính tới khi điều kiện hết rồi mới xóa được
    await tb.wr(FIFO_CTRL, (4 << 2) | (1 << 7))
    await tb.wr(INTR_STATE, I_RXWM)
    assert (await tb.rd(INTR_STATE)) & I_RXWM
    for _ in range(13):
        await tb.rd(RDATA)                        # còn 3 < 4
    assert (await tb.rd(INTR_STATE)) & I_RXWM    # bit vẫn dính
    await tb.wr(INTR_STATE, I_RXWM)
    assert (await tb.rd(INTR_STATE)) & I_RXWM == 0
    # ---- TX: tx_watermark = (mức < txilvl), tx_empty = (mức == 0)
    await tb.setup(921600, tx_en=0, rx_en=0)
    await tb.wr(FIFO_CTRL, (1 << 1) | (1 << 0) | (1 << 2) | (1 << 7))
    fed = 0
    for level in (0, 1, 7, 16):
        await tb.send_tx([0x40 + i for i in range(fed, level)])
        fed = level
        assert await tb.txlvl() == level
        for thr in list(range(0, 18)) + [31]:
            await tb.wr(FIFO_CTRL, (1 << 2) | (thr << 7))
            await tb.wr(INTR_STATE, I_TXWM | I_TXE)
            st = await tb.rd(INTR_STATE)
            assert bool(st & I_TXWM) == (level < thr), f"tx_watermark: mức {level}, ngưỡng {thr}"
            assert bool(st & I_TXE) == (level == 0), f"tx_empty ở mức {level}"


@cocotb.test()
async def test_fifo_reset_and_empty_read(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 921600
    await tb.setup(921600, tx_en=0)
    # đọc RDATA khi rỗng: 0, không có tác dụng phụ
    for _ in range(3):
        assert await tb.rd(RDATA) == 0
    assert await tb.rxlvl() == 0
    await tb.send_bytes([0xAB, 0xCD, 0xEF], T)
    await ClockCycles(dut.clk_i, 8)
    await tb.send_tx([1, 2, 3, 4])
    assert (await tb.rxlvl(), await tb.txlvl()) == (3, 4)
    # rxrst chỉ xóa FIFO RX
    await tb.wr(FIFO_CTRL, (1 << 0) | (1 << 2) | (1 << 7))
    assert (await tb.rxlvl(), await tb.txlvl()) == (0, 4)
    assert await tb.rd(RDATA) == 0
    st = await tb.status()
    assert st & S_RXEMPTY and not st & S_TXEMPTY
    await tb.send_bytes([0x5E], T)
    await ClockCycles(dut.clk_i, 8)
    assert await tb.drain_rx() == [0x5E]
    # txrst chỉ xóa FIFO TX
    await tb.send_bytes([0x11, 0x22], T)
    await ClockCycles(dut.clk_i, 8)
    await tb.wr(FIFO_CTRL, (1 << 1) | (1 << 2) | (1 << 7))
    assert (await tb.rxlvl(), await tb.txlvl()) == (2, 0)
    assert await tb.drain_rx() == [0x11, 0x22]
    # sau khi đọc hết: đọc thêm vẫn 0 và nhận byte kế tiếp đúng
    assert await tb.rd(RDATA) == 0
    await tb.send_bytes([0x44], T)
    await ClockCycles(dut.clk_i, 8)
    assert await tb.rd(RDATA) == 0x44
    assert await tb.rd(RDATA) == 0


# ============================================================================= TEST-UART5: loopback
@cocotb.test()
async def test_loopback(dut):
    tb = UartTb(dut)
    await tb.reset()
    rng = random.Random(51)

    async def noise():                           # chân uart_rx_i dao động: phải bị bỏ qua khi loopback
        r = random.Random(3)
        while True:
            dut.uart_rx_i.value = r.randrange(2)
            await tm(r.randrange(500, 5000))

    for baud in (115200, 921600):
        await tb.reset()
        data = EDGE_BYTES[:4] + rand_bytes(rng, 8)
        n = cocotb.start_soon(noise())
        await tb.setup(baud, loop=1)
        await tb.send_tx(data)
        await tb.wait_tx_idle()
        await ClockCycles(dut.clk_i, 8)
        n.cancel()
        dut.uart_rx_i.value = 1
        assert await tb.drain_rx() == data, f"loopback sai ở {baud}"
        tb.check_tx(data, baud, nco=nco_for(baud))   # chân uart_tx_o vẫn phát (D61)
        assert (await tb.rd(INTR_STATE)) & (I_OVF | I_FE) == 0
    # loopback tắt: bộ thu không nghe bộ phát
    await tb.reset()
    await tb.setup(921600, loop=0)
    await tb.send_tx([0x10, 0x20])
    await tb.wait_tx_idle()
    assert await tb.rxlvl() == 0


# ============================================================================= TEST-UART6: ngắt
@cocotb.test()
async def test_irq_sources(dut):
    tb = UartTb(dut)
    await tb.reset()
    T = 1e9 / 921600
    await tb.setup(921600, tx_en=0)
    await ClockCycles(dut.clk_i, 4)
    # 1) sau reset tx_watermark và tx_empty đang đúng; irq theo mặt nạ
    assert await tb.irq() == 0
    for en, exp in ((I_TXWM, 1), (I_TXE, 1), (I_RXWM, 0), (I_OVF | I_FE, 0), (0, 0)):
        await tb.wr(INTR_ENABLE, en)
        assert await tb.irq() == exp, f"irq sau reset với enable {en:#x}"
    # 2) rx_watermark: mức, chỉ xóa được khi hết điều kiện
    await tb.wr(INTR_STATE, I_TXWM | I_TXE)
    await tb.wr(INTR_ENABLE, I_RXWM)
    assert await tb.irq() == 0
    await tb.send_bytes([0x21], T)
    assert await tb.irq() == 1
    await tb.wr(INTR_STATE, I_RXWM)
    assert await tb.irq() == 1, "xóa được sự kiện mức khi điều kiện còn đúng"
    assert await tb.rd(RDATA) == 0x21
    await tb.wr(INTR_STATE, I_RXWM)
    assert await tb.irq() == 0
    # 3) rx_frame_err: xung dính; mặt nạ
    await tb.wr(INTR_ENABLE, 0)
    await tb.send_levels(frame_levels(0x00, stop=0), T)
    dut.uart_rx_i.value = 1
    await tm(2 * T)
    assert (await tb.rd(INTR_STATE)) & I_FE
    assert await tb.irq() == 0, "irq lên dù frame_err chưa được cho phép"
    await tb.wr(INTR_ENABLE, I_FE)
    assert await tb.irq() == 1
    await tb.wr(INTR_STATE, I_FE)
    assert await tb.irq() == 0
    # 4) rx_overflow: xóa được dù FIFO RX còn đầy
    await tb.wr(INTR_ENABLE, 0)
    await tb.send_bytes(list(range(17)), T)
    await ClockCycles(dut.clk_i, 8)
    assert (await tb.rd(INTR_STATE)) & I_OVF
    assert await tb.irq() == 0, "irq lên dù rx_overflow chưa được cho phép"
    await tb.wr(INTR_ENABLE, I_OVF)
    assert await tb.irq() == 1
    await tb.wr(INTR_STATE, I_OVF)
    assert await tb.irq() == 0
    assert (await tb.status()) & S_RXFULL
    # 5) tx_empty / tx_watermark theo FIFO TX
    await tb.wr(INTR_ENABLE, I_TXE | I_TXWM)
    await tb.wr(FIFO_CTRL, (1 << 0) | (1 << 2) | (1 << 7))
    await tb.wr(INTR_STATE, I_RXWM)
    await tb.wr(WDATA, 0x7E)                      # tx_en = 0: byte nằm lại, FIFO TX không rỗng
    await tb.wr(INTR_STATE, I_TXE | I_TXWM)
    assert await tb.irq() == 0
    await tb.setup(921600, tx_en=1, rx_en=1)      # gửi đi: FIFO rỗng → tx_empty
    await tb.wait_tx_idle()
    assert await tb.irq() == 1
    await tb.wr(INTR_ENABLE, 0)
    await tb.wr(INTR_STATE, I_TXE | I_TXWM)
    assert await tb.irq() == 0


# ============================================================================= TEST-UART7: ngẫu nhiên song công
@cocotb.test()
async def test_random_duplex(dut):
    tb = UartTb(dut)
    for seed in (1, 2, 3):
        await tb.reset()
        rng = random.Random(seed)
        baud = rng.choice((115200, 230400, 460800, 921600))
        err = rng.choice((-0.02, -0.01, 0.0, 0.01, 0.02))
        T_rx = 1e9 / baud * (1 + err)
        tx_data = rand_bytes(rng, 24)
        rx_data = rand_bytes(rng, 24)
        await tb.setup(baud)
        got_rx = []
        done = {"tx": False, "rx": False}

        async def feeder():
            for b in tx_data:
                while (await tb.status()) & S_TXFULL:
                    pass
                await tb.wr(WDATA, b)
                await ClockCycles(dut.clk_i, rng.randrange(0, 400))
            done["tx"] = True

        async def driver():
            for b in rx_data:
                await tb.send_byte(b, T_rx)
                gap = rng.choice((0, 0, 1, 2, 5))
                if gap:
                    await tm(gap * T_rx)
            done["rx"] = True

        async def collector():
            while not (done["rx"] and len(got_rx) == len(rx_data)):
                if not (await tb.status()) & S_RXEMPTY:
                    got_rx.append(await tb.rd(RDATA))
                await ClockCycles(dut.clk_i, rng.randrange(1, 300))

        tasks = [cocotb.start_soon(c()) for c in (feeder, driver, collector)]
        for t in tasks:
            await t
        await tb.wait_tx_idle()
        assert got_rx == rx_data, f"seed {seed}: RX sai ở {baud} baud, lệch {err:+.0%}"
        tb.check_tx(tx_data, baud, check_spacing=False)
        assert (await tb.rd(INTR_STATE)) & (I_OVF | I_FE) == 0
