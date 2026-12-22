"""Test của boot_tool.py (BLK-BOOT-001, TEST-BOOT-004..007) chạy trên hai bên nhận cùng giao thức:
mô hình Python (boot_model.py) và bootloader C thật chạy trên máy chủ (host_board.py).
Chạy: make fw-test    hoặc    python3 -m pytest -q sw/pc_app fw/boot/test
Tác giả: Phạm Chí Đạt.
"""
from __future__ import annotations

import random
import struct

import pytest

import boot_proto as bp
from boot_tool import BootClient, BootError, build_block, build_header, crc32, split_blocks
from conftest import BOOTRAM_BASE, SRAM_BASE, WINDOW_BYTES, block_frames


def rand_image(n: int, seed: int = 1) -> bytes:
    return random.Random(seed).randbytes(n)


# ---- hàm thuần ----------------------------------------------------------------------------------------------------
def test_header_layout_and_crc():
    h = build_header(0x10000000, 0x10000080, 1000, 0xDEADBEEF)
    assert len(h) == bp.HDR_BYTES == 24
    assert h[:4] == b"SVBT"  # byte đầu 'S' trên dây
    assert struct.unpack("<5I", h[:20]) == (bp.BOOT_MAGIC, 0x10000000, 0x10000080, 1000, 0xDEADBEEF)
    assert struct.unpack("<I", h[20:])[0] == crc32(h[:20])


def test_block_layout_and_crc():
    b = build_block(300, b"xyz")  # seq modulo 256
    assert b[0] == bp.CTL_STX and b[1] == 300 % 256
    assert struct.unpack("<H", b[2:4])[0] == 3 and b[4:7] == b"xyz"
    assert struct.unpack("<I", b[7:])[0] == crc32(b[1:7])
    with pytest.raises(ValueError):
        build_block(0, b"")
    with pytest.raises(ValueError):
        build_block(0, bytes(bp.BLOCK_MAX + 1))


def test_split_blocks():
    assert [len(x) for x in split_blocks(bytes(513))] == [256, 256, 1]


def test_client_validates_arguments():
    class Dead:
        def write(self, d): ...
        def read(self, n, t): return b""

    c = BootClient(Dead(), ready_timeout=1)
    for args in [(b"", 0x10000000, 0x10000000), (b"abcd", 0x10000002, 0x10000002), (b"abcd", 0x10000000, 0x10000100)]:
        with pytest.raises(BootError):
            c.load(*args)


def test_client_reports_silent_board():
    class Dead:
        def write(self, d): ...
        def read(self, n, t): return b""

    with pytest.raises(BootError, match="'C'"):
        BootClient(Dead(), ready_timeout=2, session_retries=1).load(b"abcd", 0x10000000, 0x10000000)


# ---- nạp tốt (TEST-BOOT-004) -------------------------------------------------------------------------------------
@pytest.mark.parametrize("n", [1, 3, 4, 255, 256, 257, 512, 1000, 4097])
def test_round_trip_sizes(rig, n):
    img = rand_image(n, n)
    c = BootClient(rig.stream)
    c.load(img, SRAM_BASE, SRAM_BASE)
    assert rig.jumped_to == SRAM_BASE
    assert rig.mem(SRAM_BASE, n) == img
    assert c.stats["nak"] == 0 and c.stats["restarts"] == 0


def test_round_trip_entry_inside_and_offset_load(rig):
    img = rand_image(777, 5)
    BootClient(rig.stream).load(img, SRAM_BASE + 0x400, SRAM_BASE + 0x400 + 0x80)
    assert rig.jumped_to == SRAM_BASE + 0x480
    assert rig.mem(SRAM_BASE + 0x400, 777) == img


def test_round_trip_whole_window(rig):
    img = rand_image(WINDOW_BYTES, 9)
    BootClient(rig.stream).load(img, SRAM_BASE, SRAM_BASE + 0x80)
    assert rig.jumped_to == SRAM_BASE + 0x80
    assert rig.mem(SRAM_BASE, WINDOW_BYTES) == img


def test_bootram_untouched(rig):
    before = rig.mem(BOOTRAM_BASE, 64) if rig.kind == "c" else None
    BootClient(rig.stream).load(rand_image(WINDOW_BYTES, 2), SRAM_BASE, SRAM_BASE)
    if before is not None:
        assert rig.mem(BOOTRAM_BASE, 64) == before  # INV-003


def test_progress_callback(rig):
    seen = []
    BootClient(rig.stream, progress=lambda d, t: seen.append((d, t))).load(rand_image(600), SRAM_BASE, SRAM_BASE)
    assert seen[-1] == (600, 600) and [d for d, _ in seen] == [256, 512, 600]


# ---- header sai (TEST-BOOT-005, 006) -----------------------------------------------------------------------------
def hdr_raw(load, entry, length, img_crc=0, magic=bp.BOOT_MAGIC, bad_crc=False):
    body = struct.pack("<5I", magic, load, entry, length, img_crc)
    c = crc32(body) ^ (1 if bad_crc else 0)
    return body + struct.pack("<I", c)


CASES = [
    ("magic", hdr_raw(SRAM_BASE, SRAM_BASE, 16, magic=0x12345678), bp.ERR_MAGIC),
    ("hdr_crc", hdr_raw(SRAM_BASE, SRAM_BASE, 16, bad_crc=True), bp.ERR_HDR_CRC),
    ("length0", hdr_raw(SRAM_BASE, SRAM_BASE, 0), bp.ERR_LENGTH),
    ("length_gt_window", hdr_raw(SRAM_BASE, SRAM_BASE, WINDOW_BYTES + 4), bp.ERR_LENGTH),
    ("length_huge", hdr_raw(SRAM_BASE, SRAM_BASE, 0xFFFFFFFF), bp.ERR_LENGTH),
    ("load_below_sram", hdr_raw(SRAM_BASE - 4, SRAM_BASE - 4, 16), bp.ERR_RANGE),
    ("load_in_rom", hdr_raw(0x100, 0x100, 16), bp.ERR_RANGE),
    ("load_overlaps_bootram", hdr_raw(BOOTRAM_BASE - 8, BOOTRAM_BASE - 8, 16), bp.ERR_RANGE),
    ("load_in_bootram", hdr_raw(BOOTRAM_BASE, BOOTRAM_BASE, 16), bp.ERR_RANGE),
    ("load_unaligned", hdr_raw(SRAM_BASE + 2, SRAM_BASE + 4, 16), bp.ERR_RANGE),
    ("load_wraps", hdr_raw(0xFFFFFFF0, 0xFFFFFFF0, 0x40), bp.ERR_RANGE),
    ("entry_before", hdr_raw(SRAM_BASE + 16, SRAM_BASE, 16), bp.ERR_ENTRY),
    ("entry_at_end", hdr_raw(SRAM_BASE, SRAM_BASE + 16, 16), bp.ERR_ENTRY),
    ("entry_unaligned", hdr_raw(SRAM_BASE, SRAM_BASE + 2, 16), bp.ERR_ENTRY),
]


@pytest.mark.parametrize("name,hdr,err", CASES, ids=[c[0] for c in CASES])
def test_bad_header_rejected(rig, name, hdr, err):
    rig.wait_c()
    rig.stream.write(hdr)
    assert rig.reply(2) == bytes([bp.CTL_CAN, err])
    assert rig.jumped_to is None
    rig.wait_c()  # quay lại chờ header
    assert rig.jumped_to is None


def test_header_exact_window_end_is_accepted(rig):
    img = rand_image(8)
    BootClient(rig.stream).load(img, BOOTRAM_BASE - 8, BOOTRAM_BASE - 8)  # sát biên, không chồng
    assert rig.jumped_to == BOOTRAM_BASE - 8


def test_bad_image_crc(rig):
    img = rand_image(300, 3)
    rig.wait_c()
    rig.stream.write(hdr_raw(SRAM_BASE, SRAM_BASE, 300, img_crc=crc32(img) ^ 0x100))
    assert rig.reply(1) == bytes([bp.CTL_ACK])
    for f in block_frames(img):
        rig.stream.write(f)
        assert rig.reply(2)[0] == bp.CTL_ACK
    rig.stream.write(bytes([bp.CTL_END]))
    assert rig.reply(2) == bytes([bp.CTL_CAN, bp.ERR_IMG_CRC])
    assert rig.jumped_to is None  # INV-001


def test_one_bit_error_in_image_data_is_caught_by_block_crc(rig):
    img = rand_image(300, 4)
    rig.send_ok_header(img)
    f0, f1 = block_frames(img)
    bad = bytearray(f0)
    bad[10] ^= 0x01
    rig.stream.write(bytes(bad))
    assert rig.reply(2) == bytes([bp.CTL_NAK, 0])
    rig.stream.write(f0)
    assert rig.reply(2) == bytes([bp.CTL_ACK, 0])
    rig.stream.write(f1)
    assert rig.reply(2) == bytes([bp.CTL_ACK, 1])
    rig.stream.write(bytes([bp.CTL_END]))
    assert rig.reply(3) == bytes([bp.CTL_ACK]) + b"GO"
    assert rig.mem(SRAM_BASE, 300) == img


# ---- lỗi khối, NAK, seq, mất gói (TEST-BOOT-007) ------------------------------------------------------------------
class Corrupt:
    """Bọc stream: làm hỏng khung theo hàm `fn(n_write, data) -> data`."""

    def __init__(self, inner, fn):
        self.inner, self.fn, self.n = inner, fn, 0

    def write(self, d):
        self.n += 1
        self.inner.write(self.fn(self.n, d))

    def read(self, size, timeout):
        return self.inner.read(size, timeout)


def flip(d, pos=5):
    b = bytearray(d)
    b[pos] ^= 0xFF
    return bytes(b)


def test_client_recovers_from_corrupted_blocks(rig):
    img = rand_image(1100, 6)
    # write 1 = header; các khối là write 2..: hỏng khối thứ 2 hai lần liên tiếp rồi để qua
    seen = {}

    def fn(n, d):
        if d[:1] == bytes([bp.CTL_STX]) and d[1] == 1:
            seen[1] = seen.get(1, 0) + 1
            return flip(d) if seen[1] <= 2 else d
        return d

    c = BootClient(Corrupt(rig.stream, fn))
    c.load(img, SRAM_BASE, SRAM_BASE)
    assert c.stats["nak"] == 2 and c.stats["restarts"] == 0
    assert rig.mem(SRAM_BASE, len(img)) == img


def test_seven_bad_attempts_still_ok_eight_cancels(rig):
    img = rand_image(600, 7)
    count = {"n": 0}

    def fn(n, d):
        if d[:1] == bytes([bp.CTL_STX]) and d[1] == 0:
            count["n"] += 1
            return flip(d) if count["n"] <= bp.RETRY_MAX - 1 else d
        return d

    BootClient(Corrupt(rig.stream, fn), block_retries=100).load(img, SRAM_BASE, SRAM_BASE)  # 7 NAK rồi qua
    assert rig.mem(SRAM_BASE, 600) == img


def test_eight_consecutive_bad_blocks_cancel_session_with_err_seq(rig):
    img = rand_image(600, 8)
    rig.send_ok_header(img)
    f0 = block_frames(img)[0]
    for i in range(bp.RETRY_MAX - 1):
        rig.stream.write(flip(f0))
        assert rig.reply(2) == bytes([bp.CTL_NAK, 0]), i
    rig.stream.write(flip(f0))
    assert rig.reply(2) == bytes([bp.CTL_CAN, bp.ERR_SEQ])
    assert rig.jumped_to is None
    rig.wait_c()


def test_client_gives_up_after_session_retries(rig):
    img = rand_image(600, 9)

    def fn(n, d):
        return flip(d) if d[:1] == bytes([bp.CTL_STX]) and d[1] == 1 else d

    c = BootClient(Corrupt(rig.stream, fn), session_retries=2)
    with pytest.raises(BootError, match="2 phiên"):
        c.load(img, SRAM_BASE, SRAM_BASE)
    assert c.stats["restarts"] == 2 and rig.jumped_to is None


def test_wrong_seq_is_nak_and_good_block_then_accepted(rig):
    img = rand_image(300, 10)
    rig.send_ok_header(img)
    f0, f1 = block_frames(img)
    rig.stream.write(f1)  # seq 1 trước seq 0
    assert rig.reply(2) == bytes([bp.CTL_NAK, 1])
    rig.stream.write(f0)
    assert rig.reply(2) == bytes([bp.CTL_ACK, 0])
    rig.stream.write(f1)
    assert rig.reply(2) == bytes([bp.CTL_ACK, 1])


def test_duplicate_block_is_acked_not_rewritten(rig):
    img = rand_image(600, 11)
    rig.send_ok_header(img)
    f0, f1, f2 = block_frames(img)
    for f, seq in [(f0, 0), (f0, 0), (f1, 1), (f1, 1), (f2, 2)]:  # PC mất ACK nên gửi lại
        rig.stream.write(f)
        assert rig.reply(2) == bytes([bp.CTL_ACK, seq])
    rig.stream.write(bytes([bp.CTL_END]))
    assert rig.reply(3) == bytes([bp.CTL_ACK]) + b"GO"
    assert rig.mem(SRAM_BASE, 600) == img


def test_seq_wraps_modulo_256(rig):
    img = rand_image(12000, 12)               # vừa cửa sổ nạp của SRAM 16 KB (D107)
    assert len(split_blocks(img, 32)) > 256  # khối nhỏ để seq quay vòng quá 255
    BootClient(rig.stream, block_size=32).load(img, SRAM_BASE, SRAM_BASE)
    assert rig.mem(SRAM_BASE, len(img)) == img


@pytest.mark.parametrize("blen", [0, bp.BLOCK_MAX + 1, 0xFFFF])
def test_invalid_block_length_nak_and_resync(rig, blen):
    img = rand_image(100, 13)
    rig.send_ok_header(img)
    meta = struct.pack("<BH", 0, blen)
    junk = bytes(min(blen, 300))
    rig.stream.write(bytes([bp.CTL_STX]) + meta + junk)
    assert rig.reply(2) == bytes([bp.CTL_NAK, 0])
    rig.stream.write(block_frames(img)[0])
    assert rig.reply(2) == bytes([bp.CTL_ACK, 0])


def test_block_overshooting_length_is_nak(rig):
    img = rand_image(100, 14)
    rig.send_ok_header(img)
    extra = block_frames(rand_image(200, 15))[0]  # 200 byte > length 100
    rig.stream.write(extra)
    assert rig.reply(2) == bytes([bp.CTL_NAK, 0])


def test_early_end_is_error_length(rig):
    img = rand_image(600, 16)
    rig.send_ok_header(img)
    rig.stream.write(block_frames(img)[0])
    assert rig.reply(2) == bytes([bp.CTL_ACK, 0])
    rig.stream.write(bytes([bp.CTL_END]))
    assert rig.reply(2) == bytes([bp.CTL_CAN, bp.ERR_LENGTH])
    assert rig.jumped_to is None


def test_noise_between_blocks_is_ignored(rig):
    img = rand_image(300, 17)
    rig.send_ok_header(img)
    f0, f1 = block_frames(img)
    rig.stream.write(b"\x00\xff" + f0)
    assert rig.reply(2) == bytes([bp.CTL_ACK, 0])
    rig.stream.write(f1)
    assert rig.reply(2) == bytes([bp.CTL_ACK, 1])


def test_truncated_block_times_out_after_2s_then_restarts(rig):
    img = rand_image(600, 18)
    rig.send_ok_header(img)
    f0 = block_frames(img)[0]
    rig.stream.write(f0[: len(f0) // 2])  # mất nửa khối
    assert rig.reply(2, timeout=1.5) == b""  # chưa tới 2 giây
    assert rig.reply(2, timeout=1.0) == bytes([bp.CTL_CAN, bp.ERR_TIMEOUT])
    rig.wait_c()
    BootClient(rig.stream).load(img, SRAM_BASE, SRAM_BASE)  # phiên mới vẫn nạp được
    assert rig.mem(SRAM_BASE, 600) == img


def test_silence_mid_session_times_out(rig):
    img = rand_image(600, 19)
    rig.send_ok_header(img)
    assert rig.reply(2, timeout=3.0) == bytes([bp.CTL_CAN, bp.ERR_TIMEOUT])


def test_partial_header_times_out(rig):
    rig.wait_c()
    rig.stream.write(build_header(SRAM_BASE, SRAM_BASE, 16, 0)[:10])
    assert rig.reply(2, timeout=3.0) == bytes([bp.CTL_CAN, bp.ERR_TIMEOUT])
    rig.wait_c()


def test_client_survives_lost_block_by_restarting(rig):
    img = rand_image(600, 20)
    state = {"dropped": False}

    class Drop(Corrupt):
        def write(self, d):
            if d[:1] == bytes([bp.CTL_STX]) and d[1] == 1 and not state["dropped"]:
                state["dropped"] = True
                self.inner.write(d[: len(d) // 2])  # gửi dở rồi im
                return
            self.inner.write(d)

    c = BootClient(Drop(rig.stream, None))
    c.load(img, SRAM_BASE, SRAM_BASE)
    assert c.stats["restarts"] == 1
    assert rig.mem(SRAM_BASE, 600) == img


def test_ready_char_period_and_no_autoexit(rig):
    first = rig.stream.read(1, 0.5)
    assert first == b"C" or rig.wait_c() is not None
    n = 0
    waited = 0.0
    while waited < 60.0:  # 60 giây ảo, không gửi gì
        d = rig.stream.read(64, 1.0)
        waited += 1.0
        n += d.count(bytes([bp.CTL_READY]))
        assert bp.CTL_CAN not in d
    # 4 'C' mỗi giây; harness C có sai số lượng tử hóa của thời gian ảo (mỗi lần chờ mất thêm một bước 50 ms)
    lo = 4 * 60 - 8 if rig.kind == "model" else 3 * 60
    assert lo <= n <= 4 * 60 + 8
    assert rig.jumped_to is None  # REQ-BOOT-006: boot_sel = 1 không tự thoát


