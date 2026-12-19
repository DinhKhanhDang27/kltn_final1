"""Mô hình tham chiếu SHA-256 bằng Python thuần (golden model).

Viết trực tiếp theo NIST FIPS 180-4 để so từng block với RTL (kể cả trạng thái
trung gian, thứ hashlib không cho xem). Bản thân mô hình được tự kiểm với hashlib
trong self_test().
"""
import hashlib
import struct

MASK = 0xFFFFFFFF

# FIPS 180-4 §5.3.3
IV = (0x6A09E667, 0xBB67AE85, 0x3C6EF372, 0xA54FF53A,
      0x510E527F, 0x9B05688C, 0x1F83D9AB, 0x5BE0CD19)

# FIPS 180-4 §4.2.2
K = (
    0x428A2F98, 0x71374491, 0xB5C0FBCF, 0xE9B5DBA5, 0x3956C25B, 0x59F111F1, 0x923F82A4, 0xAB1C5ED5,
    0xD807AA98, 0x12835B01, 0x243185BE, 0x550C7DC3, 0x72BE5D74, 0x80DEB1FE, 0x9BDC06A7, 0xC19BF174,
    0xE49B69C1, 0xEFBE4786, 0x0FC19DC6, 0x240CA1CC, 0x2DE92C6F, 0x4A7484AA, 0x5CB0A9DC, 0x76F988DA,
    0x983E5152, 0xA831C66D, 0xB00327C8, 0xBF597FC7, 0xC6E00BF3, 0xD5A79147, 0x06CA6351, 0x14292967,
    0x27B70A85, 0x2E1B2138, 0x4D2C6DFC, 0x53380D13, 0x650A7354, 0x766A0ABB, 0x81C2C92E, 0x92722C85,
    0xA2BFE8A1, 0xA81A664B, 0xC24B8B70, 0xC76C51A3, 0xD192E819, 0xD6990624, 0xF40E3585, 0x106AA070,
    0x19A4C116, 0x1E376C08, 0x2748774C, 0x34B0BCB5, 0x391C0CB3, 0x4ED8AA4A, 0x5B9CCA4F, 0x682E6FF3,
    0x748F82EE, 0x78A5636F, 0x84C87814, 0x8CC70208, 0x90BEFFFA, 0xA4506CEB, 0xBEF9A3F7, 0xC67178F2,
)


def _rotr(x, n):
    return ((x >> n) | (x << (32 - n))) & MASK


def compress(state, block):
    """Hàm nén §6.2.2. state: tuple 8 word, block: 64 byte. Trả về state mới."""
    assert len(block) == 64
    w = list(struct.unpack(">16I", block))
    for t in range(16, 64):
        s0 = _rotr(w[t - 15], 7) ^ _rotr(w[t - 15], 18) ^ (w[t - 15] >> 3)
        s1 = _rotr(w[t - 2], 17) ^ _rotr(w[t - 2], 19) ^ (w[t - 2] >> 10)
        w.append((w[t - 16] + s0 + w[t - 7] + s1) & MASK)
    a, b, c, d, e, f, g, h = state
    for t in range(64):
        S1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25)
        ch = (e & f) ^ (~e & g)
        t1 = (h + S1 + ch + K[t] + w[t]) & MASK
        S0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22)
        maj = (a & b) ^ (a & c) ^ (b & c)
        t2 = (S0 + maj) & MASK
        h, g, f, e, d, c, b, a = g, f, e, (d + t1) & MASK, c, b, a, (t1 + t2) & MASK
    return tuple((x + y) & MASK for x, y in zip(state, (a, b, c, d, e, f, g, h)))


def pad(msg: bytes) -> bytes:
    """Padding §5.1.1: thêm bit '1', các bit '0', và độ dài 64 bit (big-endian)."""
    ml = len(msg) * 8
    p = msg + b"\x80"
    p += b"\x00" * ((56 - len(p) % 64) % 64)
    return p + struct.pack(">Q", ml)


def blocks(msg: bytes):
    p = pad(msg)
    return [p[i:i + 64] for i in range(0, len(p), 64)]


def state_to_bytes(state) -> bytes:
    return struct.pack(">8I", *state)


def state_to_int(state) -> int:
    return int.from_bytes(state_to_bytes(state), "big")


def int_to_state(v: int):
    return struct.unpack(">8I", v.to_bytes(32, "big"))


def sha256(msg: bytes, state=IV) -> bytes:
    for blk in blocks(msg):
        state = compress(state, blk)
    return state_to_bytes(state)


def self_test():
    import os
    for n in (0, 1, 55, 56, 63, 64, 65, 119, 1000):
        m = os.urandom(n)
        assert sha256(m) == hashlib.sha256(m).digest(), n
    # Ví dụ "abc" trong NIST_example_SHA256.pdf
    assert sha256(b"abc").hex() == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"


if __name__ == "__main__":
    self_test()
    print("sha256_model self-test OK")
