"""Verify real WM_NCHITTEST responses on a normal Glint window under Wine."""
from pathlib import Path
import sys

header, _, *rows = Path(sys.argv[1]).read_text().splitlines()
assert 'dpi=96' in header, header
wings = list(map(int, rows.pop().split()[1:]))
controls = list(map(int, rows.pop().split()[1:]))
assert len(rows) == 55
for row in rows:
    d, *hits = map(int, row.split())
    for hit, code, limit in zip(hits, [10, 11, 12, 15, 13, 14, 16, 17],
                                [16, 9, 14, 16, 16, 14, 16, 34], strict=True):
        if d < limit:
            assert hit == code, row
        else:
            assert hit not in range(10, 18), row
assert all(h not in range(10,18) for h in controls), controls
assert wings == [13,14,16,17,11,11], wings
print("PASS: 452 edge, corner, control and scroll hit tests")
