"""Point scale error of each island-group projection over its EEZ.

  python3 tools/scale_error.py eez.geojson pacgrid.db

Prints, per island group, the largest departure of the point scale factor
from 1 (percent) over the EEZ boundary vertices, for EPSG:3832, the
group's LAEA (meridional and parallel scale differ there, the larger is
shown) and its own conformal projection (oblique Mercator or stereographic,
one scale).
"""
import csv
import json
import os
import sys

os.environ["PROJ_AUX_DB"] = sys.argv[2]
import numpy as np  # noqa: E402
from shapely.geometry import shape  # noqa: E402
from pyproj import CRS, Proj  # noqa: E402

here = os.path.dirname(os.path.abspath(__file__))
regions = list(csv.DictReader(open(os.path.join(here, "..", "inst", "extdata",
                                                 "pacgrid-regions.csv"))))
eez = {int(f["properties"]["MRGID"]): shape(f["geometry"])
       for f in json.load(open(sys.argv[1]))["features"]}


def worst(crs, lon, lat):
    f = Proj(CRS(crs)).get_factors(lon, lat)
    k = np.maximum(np.abs(f.meridional_scale - 1), np.abs(f.parallel_scale - 1))
    return 100 * k.max()


print("| Island group | EPSG:3832 | Own LAEA | Conformal | Projection |")
print("|---|---:|---:|---:|---|")
for r in regions:
    if r["crs_shape"] == r["crs_area"]:
        continue
    lon, lat = [], []
    for i in r["mrgid"].split(";"):
        g = eez[int(i)]
        for p in getattr(g, "geoms", [g]):
            x, y = p.exterior.xy
            lon.extend(x)
            lat.extend(y)
    lon, lat = np.array(lon), np.array(lat)
    print(f"| {r['name']} | {worst('EPSG:3832', lon, lat):.1f}% | "
          f"{worst(r['crs_area'], lon, lat):.2f}% | {worst(r['crs_shape'], lon, lat):.2f}% | "
          f"{r['crs_shape']} |")
