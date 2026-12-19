"""Phần dùng chung của các bench axi_mem: Tb (AxiMaster cocotbext-axi), mô hình tham chiếu, bộ giám sát giao thức AXI.

Bộ giám sát (Monitor) lấy mẫu ở sườn xuống mỗi cycle và kiểm độc lập với master:
  - R: rid khớp AR đang xử lý (theo thứ tự), rlast đúng ở beat cuối len + 1, không có R khi chưa có AR;
  - B: bid khớp AW theo thứ tự, không có B khi chưa nhận đủ len + 1 beat W (wready không bị hạ giữa chừng thì không kiểm);
  - ổn định: valid đã lên mà chưa ready thì valid không hạ và payload không đổi (B và R);
  - ghi nhận thời điểm AR/R để tính độ trễ và kiểm thông lượng 1 beat/cycle.
"""
import itertools
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge
from cocotbext.axi import AxiBus, AxiMaster
from cocotbext.axi.constants import AxiBurstType, AxiResp

DEPTH = int(os.environ.get("PARAM_DepthWords", "1024"))
IW = int(os.environ.get("PARAM_IdWidth", "4"))
OKAY, SLVERR, DECERR = AxiResp.OKAY, AxiResp.SLVERR, AxiResp.DECERR
INCR, FIXED, WRAP = AxiBurstType.INCR, AxiBurstType.FIXED, AxiBurstType.WRAP
MEM_BYTES = DEPTH * 4


def diff(got, exp):
    """Chuỗi mô tả byte lệch đầu tiên (rỗng nếu khớp)."""
    got, exp = bytes(got), bytes(exp)
    if got == exp:
        return ""
    i = next((k for k in range(min(len(got), len(exp))) if got[k] != exp[k]), min(len(got), len(exp)))
    return f"lệch ở byte {i} (len {len(got)}/{len(exp)}): got {got[i:i + 8].hex()} exp {exp[i:i + 8].hex()}"


def init_word(i: int) -> int:
    """Nội dung word i của dv/init.hex (gen_init_hex.py sinh file từ công thức này)."""
    return ((i * 0x9E3779B1) ^ (0xA5A50000 + i)) & 0xFFFFFFFF


def init_bytes(words: int) -> bytearray:
    return bytearray(b"".join(init_word(i).to_bytes(4, "little") for i in range(words)))


_ALL = ["awid", "awaddr", "awlen", "awsize", "awburst", "awlock", "awcache", "awprot", "awvalid", "awready",
        "wdata", "wstrb", "wlast", "wvalid", "wready", "bid", "bresp", "bvalid", "bready",
        "arid", "araddr", "arlen", "arsize", "arburst", "arlock", "arcache", "arprot", "arvalid", "arready",
        "rid", "rdata", "rresp", "rlast", "rvalid", "rready"]
_OUT = {"awready", "wready", "arready", "bvalid", "bid", "bresp", "rvalid", "rid", "rdata", "rresp", "rlast"}


class Dut:
    """Ánh xạ tên s_axi_<tín hiệu> (cocotbext-axi) sang cổng s_<tín hiệu>_i/_o của axi_mem: kiểm thẳng trên top của IP,
    không cần wrapper (Icarus 13 không chuyển được tham số string xuống module con)."""

    def __init__(self, dut):
        self._d = dut
        self.clk_i, self.rst_ni = dut.clk_i, dut.rst_ni

    def __dir__(self):                     # cocotb_bus tìm tín hiệu tùy chọn (wstrb, awlock...) qua dir()
        return ["clk_i", "rst_ni"] + [f"s_axi_{s}" for s in _ALL]

    def __getattr__(self, name):
        if name.startswith("_") or not name.startswith("s_axi_"):
            return getattr(self._d, name)
        sig = name[len("s_axi_"):]
        try:
            return getattr(self._d, f"s_{sig}{'_o' if sig in _OUT else '_i'}")
        except AttributeError:
            raise AttributeError(name) from None


class Monitor:
    def __init__(self, dut):
        self.d = dut
        self.cycle = 0
        self.viol = []
        self.ar_q = []        # [(id, len, cycle_ar)]
        self.aw_q = []        # [(id, len)]
        self.r_beat = 0
        self.w_beats = 0      # số beat W đã nhận (chưa gán vào B)
        self.rlog = []        # mỗi burst đọc xong: dict(id, len, t_ar, t_r=[cycle từng beat], resp=[rresp từng beat])
        self.cur = None
        self.prev_b = None
        self.prev_r = None
        self.proc = cocotb.start_soon(self._run())

    def v(self, msg):
        self.viol.append(f"cycle {self.cycle}: {msg}")

    async def _run(self):
        d = self.d
        while True:
            await FallingEdge(d.clk_i)
            self.cycle += 1
            if not int(d.rst_ni.value):
                self.ar_q.clear(); self.aw_q.clear(); self.r_beat = 0; self.w_beats = 0
                self.prev_b = self.prev_r = None; self.cur = None
                continue
            def g(s):                      # X/Z (ví dụ rdata khi chưa đọc) → -1; chỉ payload lúc valid mới được so
                v = getattr(d, s).value
                return int(v) if v.is_resolvable else -1
            # --- kênh yêu cầu
            if g("s_axi_arvalid") and g("s_axi_arready"):
                self.ar_q.append((g("s_axi_arid"), g("s_axi_arlen"), self.cycle))
            if g("s_axi_awvalid") and g("s_axi_awready"):
                self.aw_q.append((g("s_axi_awid"), g("s_axi_awlen")))
            if g("s_axi_wvalid") and g("s_axi_wready"):
                self.w_beats += 1
            # --- R
            rv, rr = g("s_axi_rvalid"), g("s_axi_rready")
            r = (g("s_axi_rid"), g("s_axi_rdata"), g("s_axi_rresp"), g("s_axi_rlast"))
            if self.prev_r is not None and rv != 1:
                self.v("rvalid hạ khi chưa có rready")
            if self.prev_r is not None and rv and r != self.prev_r:
                self.v(f"R đổi khi chờ rready: {self.prev_r} → {r}")
            self.prev_r = r if (rv and not rr) else None
            if rv and rr:
                if not self.ar_q:
                    self.v("R khi chưa có AR")
                else:
                    rid, ln, t_ar = self.ar_q[0]
                    if self.cur is None:
                        self.cur = {"id": rid, "len": ln, "t_ar": t_ar, "t_r": [], "resp": []}
                    self.cur["t_r"].append(self.cycle)
                    self.cur["resp"].append(r[2])
                    if r[0] != rid:
                        self.v(f"rid {r[0]} != arid {rid}")
                    last = len(self.cur["t_r"]) == ln + 1
                    if bool(r[3]) != last:
                        self.v(f"rlast = {r[3]} ở beat {len(self.cur['t_r'])}/{ln + 1}")
                    if last:
                        self.rlog.append(self.cur)
                        self.ar_q.pop(0)
                        self.cur = None
            # --- B
            bv, br = g("s_axi_bvalid"), g("s_axi_bready")
            b = (g("s_axi_bid"), g("s_axi_bresp"))
            if self.prev_b is not None and bv != 1:
                self.v("bvalid hạ khi chưa có bready")
            if self.prev_b is not None and bv and b != self.prev_b:
                self.v(f"B đổi khi chờ bready: {self.prev_b} → {b}")
            self.prev_b = b if (bv and not br) else None
            if bv and br:
                if not self.aw_q:
                    self.v("B khi chưa có AW")
                else:
                    bid, ln = self.aw_q.pop(0)
                    if b[0] != bid:
                        self.v(f"bid {b[0]} != awid {bid}")
                    if self.w_beats < ln + 1:
                        self.v(f"B trước khi đủ W ({self.w_beats} < {ln + 1})")
                    self.w_beats -= ln + 1


class Tb:
    def __init__(self, raw_dut, ref_init=None):
        dut = Dut(raw_dut)
        self.dut = dut
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())
        self.axi = AxiMaster(AxiBus.from_prefix(dut, "s_axi", case_insensitive=False), dut.clk_i, dut.rst_ni, reset_active_level=False)
        self.ref = ref_init if ref_init is not None else bytearray(MEM_BYTES)   # mô hình nội dung bộ nhớ
        self.mon = Monitor(dut)

    async def reset(self, cycles=4):
        self.dut.rst_ni.value = 0
        await ClockCycles(self.dut.clk_i, cycles)
        self.dut.rst_ni.value = 1
        await ClockCycles(self.dut.clk_i, 2)

    def rid(self):
        return random.randrange(1 << IW)

    async def wr(self, a, data, **kw):
        kw.setdefault("awid", self.rid())
        return await self.axi.write(a, bytes(data), **kw)

    async def rd(self, a, n, **kw):
        kw.setdefault("arid", self.rid())
        return await self.axi.read(a, n, **kw)

    def model_write(self, a, data):
        self.ref[a:a + len(data)] = data

    async def check_all(self, chunk=1024):
        """Đọc lại toàn bộ bộ nhớ so với mô hình."""
        for a in range(0, MEM_BYTES, chunk):
            n = min(chunk, MEM_BYTES - a)
            r = await self.rd(a, n)
            assert r.resp == OKAY, (hex(a), r.resp)
            assert bytes(r.data) == bytes(self.ref[a:a + n]), f"đọc từ {a:#x}: " + diff(r.data, self.ref[a:a + n])

    def pause_all(self, p=0.4, n=64):
        for ch in (self.axi.write_if.aw_channel, self.axi.write_if.w_channel, self.axi.write_if.b_channel,
                   self.axi.read_if.ar_channel, self.axi.read_if.r_channel):
            ch.set_pause_generator(itertools.cycle([random.random() < p for _ in range(n)]))

    @staticmethod
    def unpause(ch):
        """Bỏ generator và hạ pause (cocotbext giữ nguyên giá trị pause cuối cùng nếu chỉ đặt generator = None)."""
        ch.set_pause_generator(None)
        ch.pause = False

    def unpause_all(self):
        for ch in (self.axi.write_if.aw_channel, self.axi.write_if.w_channel, self.axi.write_if.b_channel,
                   self.axi.read_if.ar_channel, self.axi.read_if.r_channel):
            self.unpause(ch)


async def setup(dut, init=None, wipe=False):
    """init: nội dung mô hình ban đầu (None = toàn 0). wipe: ghi lại toàn bộ bộ nhớ bằng init/0 để xóa dấu vết của test
    trước (mảng nhớ giữ nội dung qua reset và qua test trong cùng một mô phỏng)."""
    random.seed(int(os.environ.get("SEED", "13")))
    tb = Tb(dut, init)
    await tb.reset()
    if wipe:
        for a in range(0, MEM_BYTES, 1024):
            await tb.wr(a, tb.ref[a:a + min(1024, MEM_BYTES - a)])
    return tb


def rand_bytes(n):
    return bytes(random.getrandbits(8) for _ in range(n))


def rand_span(nbeats, lo=0, hi=None):
    """Địa chỉ đầu căn word sao cho burst nbeats beat nằm trong bộ nhớ và không vượt biên 4 KB."""
    hi = MEM_BYTES if hi is None else hi
    for _ in range(1000):
        a = 4 * random.randrange(lo // 4, (hi - 4 * nbeats) // 4 + 1)
        if a // 4096 == (a + 4 * nbeats - 1) // 4096:
            return a
    raise RuntimeError("không tìm được vùng cho burst")
