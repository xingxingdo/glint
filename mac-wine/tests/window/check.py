"""Verify real WM_NCHITTEST responses on a normal Glint window under Wine."""
from pathlib import Path
import sys

header, _, *rows = Path(sys.argv[1]).read_text().splitlines()
assert 'dpi=96' in header, header
assert len(rows) == 19
for row in rows:
    d, *hits = map(int, row.split())
    for hit, code, limit in zip(hits, [10, 11, 12, 15, 13, 14, 16, 17],
                                [10, 8, 10, 10, 17, 14, 17, 17], strict=True):
        if d < limit:
            assert hit == code, row
        else:
            assert hit not in range(10, 18), row
print("PASS: 152 edge and corner hit tests")
