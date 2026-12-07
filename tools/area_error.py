"""EEZ areas measured on EPSG:3832 and on PACGRID equal-area grids.

  python3 tools/area_error.py eez.geojson pacgrid.db

eez.geojson: Marine Regions EEZ v12 polygons with an MRGID field.
pacgrid.db:  built by inst/python/pacgrid_proj_db.py.
Prints a Markdown table: geodesic area, the area summed on EPSG:3832 and on
the region's own LAEA and on the basin LAEA, as ratios to the geodesic area.
"""
import csv
import json
import os
import sys

os.environ["PROJ_AUX_DB"] = sys.argv[2]
import shapely  # noqa: E402
from shapely.geometry import shape  # noqa: E402
from pyproj import Geod, Transformer  # noqa: E402

here = os.path.dirname(os.path.abspath(__file__))
regions = list(csv.DictReader(open(os.path.join(here, "..", "inst", "extdata",
                                                 "pacgrid-regions.csv"))))
eez = {int(f["properties"]["MRGID"]): shape(f["geometry"])
       for f in json.load(open(sys.argv[1]))["features"]}
geod = Geod(ellps="WGS84")


def planar_area(geoms, crs):
    t = Transformer.from_crs("EPSG:4326", crs, always_xy=True)
    tot = 0.0
    for g in geoms:
        p = shapely.transform(g, lambda xy: __import__("numpy").c_[t.transform(xy[:, 0], xy[:, 1])])
        tot += p.area
    return tot


print("| Region | Latitude | Area (km2) | EPSG:3832 | Own LAEA | Basin LAEA |")
print("|---|---:|---:|---:|---:|---:|")
for r in regions:
    if r["parent"]:
        continue
    geoms = [eez[int(i)] for i in r["mrgid"].split(";")]
    true = sum(abs(geod.geometry_area_perimeter(g)[0]) for g in geoms)
    m = planar_area(geoms, "EPSG:3832") / true
    own = planar_area(geoms, r["crs_area"]) / true
    basin = planar_area(geoms, "PACGRID:LAEA_BASIN") / true
    print(f"| {r['name']} | {float(r['lat']):.1f} | {true / 1e6:,.0f} | "
          f"{m:.3f} | {own:.4f} | {basin:.4f} |")
