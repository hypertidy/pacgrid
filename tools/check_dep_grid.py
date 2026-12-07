"""Check the dep_3832 grid definition against DEP's published tile grid.

  python3 tools/check_dep_grid.py dep_grid.parquet

dep_grid.parquet is s3://dep-public-data/ancillary/grids/dep_grid.parquet
(https://dep-public-data.s3.us-west-2.amazonaws.com/ancillary/grids/dep_grid.parquet).
Reads only inst/extdata/pacgrid-grids.json, so it also shows the grid file
is usable from Python with pyproj alone.
"""
import json
import os
import sys

import pyarrow.parquet as pq
from pyproj import Transformer

here = os.path.dirname(os.path.abspath(__file__))
grids = json.load(open(os.path.join(here, "..", "inst", "extdata", "pacgrid-grids.json")))
dep = next(g for g in grids["grids"] if g["name"] == "dep_3832")
(x0, y0), (tx, ty) = dep["tile_origin"], dep["tile_size"]
t = Transformer.from_crs(dep["crs"], "EPSG:4326", always_xy=True)

tab = pq.read_table(sys.argv[1], columns=["x", "y", "bbox"]).to_pylist()
worst = 0.0
for r in tab:
    w, s = t.transform(x0 + r["x"] * tx, y0 + r["y"] * ty)
    e, n = t.transform(x0 + (r["x"] + 1) * tx, y0 + (r["y"] + 1) * ty)
    ref = [float(v) for v in r["bbox"].split(",")]
    got = [w, s, e, n]
    d = max(abs(((a - b + 180) % 360) - 180) for a, b in zip(got, ref))
    worst = max(worst, d)
    assert dep["extent"][0] <= x0 + r["x"] * tx and x0 + (r["x"] + 1) * tx <= dep["extent"][2]
    assert dep["extent"][1] <= y0 + r["y"] * ty and y0 + (r["y"] + 1) * ty <= dep["extent"][3]
print(f"{len(tab)} DEP tiles match the dep_3832 definition; "
      f"largest bbox difference {worst:.2e} degrees (bbox is rounded to 1e-4)")
assert worst < 1e-4
