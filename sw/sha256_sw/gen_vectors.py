"""Sinh vectors.h cho chương trình Ibex từ NIST CAVP (docs/references/test_vectors).
ShortMsg: toàn bộ 65 vector (0..512 bit). LongMsg: N_LONG vector đầu (giới hạn RAM 192 kB)."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "hw" / "dv" / "common"))
from nist_vectors import VEC_DIR, parse_rsp  # noqa: E402

N_LONG = 16
out = ["// Sinh bởi gen_vectors.py — KHÔNG sửa tay. Nguồn: NIST CAVP SHA256ShortMsg/LongMsg.rsp",
       "#include <stdint.h>", "typedef struct { uint32_t len; const uint8_t *msg; uint8_t md[32]; } vec_t;"]
recs = [("short", r) for r in parse_rsp(VEC_DIR / "SHA256ShortMsg.rsp")]
recs += [("long", r) for r in parse_rsp(VEC_DIR / "SHA256LongMsg.rsp")[:N_LONG]]
for i, (_, r) in enumerate(recs):
    m = bytes.fromhex(r["Msg"])[: int(r["Len"]) // 8]
    out.append(f"static const uint8_t m{i}[{max(len(m), 1)}] = {{{','.join(str(b) for b in m) or '0'}}};")
out.append(f"static const vec_t VECS[{len(recs)}] = {{")
for i, (_, r) in enumerate(recs):
    md = bytes.fromhex(r["MD"])
    out.append(f"  {{{int(r['Len']) // 8}, m{i}, {{{','.join(str(b) for b in md)}}}}},")
out.append("};")
out.append(f"#define N_SHORT {sum(k == 'short' for k, _ in recs)}")
out.append(f"#define N_VECS {len(recs)}")
Path(sys.argv[1] if len(sys.argv) > 1 else "vectors.h").write_text("\n".join(out) + "\n")
