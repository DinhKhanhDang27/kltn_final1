"""Đọc test vector NIST CAVP (.rsp) trong docs/references/test_vectors/."""
from pathlib import Path

VEC_DIR = Path(__file__).resolve().parents[2] / "docs" / "references" / "test_vectors"


def parse_rsp(path, section=None):
    """Trả về list dict các bản ghi. Nếu có section (vd '[L=32]') thì chỉ lấy trong section đó."""
    recs, cur, in_sec = [], {}, section is None
    for line in Path(path).read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            if cur:
                if in_sec:
                    recs.append(cur)
                cur = {}
            continue
        if line.startswith("["):
            in_sec = section is None or line == section
            continue
        k, _, v = line.partition("=")
        cur[k.strip()] = v.strip()
    if cur and in_sec:
        recs.append(cur)
    return recs
