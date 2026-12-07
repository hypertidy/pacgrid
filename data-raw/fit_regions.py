"""Derive pacgrid region attributes and projection parameters.

Inputs
  --eez     Marine Regions EEZ v12 polygons (any OGR-readable file converted
            to GeoJSON, fields MRGID, ISO_Ter1, Sovereign1, Pol_type, GeoName).
  --islands one or more GeoJSON files of island polygons (Natural Earth
            ne_10m_land and ne_10m_minor_islands were used).

Outputs
  inst/extdata/pacgrid-regions.csv  one row per region
  inst/extdata/pacgrid-crs.csv      one row per PACGRID projection

Everything numeric is rounded so the published definitions are short and
stable: centres to 0.1 degree, azimuths to 0.5 degree, scale factors to
4 decimals, grid extents outward to 10 km.

Run from the package root:
  python3 data-raw/fit_regions.py --eez eez.geojson \
      --islands ne_10m_land.geojson ne_10m_minor_islands.geojson
"""

import argparse
import csv
import json
import math

import numpy as np
import shapely
from shapely.geometry import shape
from shapely.ops import unary_union
from pyproj import Geod, Transformer

R_MEAN = 6371008.8
SNAP = 10000.0

# Regions: the Digital Earth Pacific countries and territories (dep-tools
# COUNTRIES_AND_CODES), the Kiribati island groups, and the outer Pacific
# islands beyond DEP. Marine Regions EEZ v12 MRGIDs (200 NM zones, and the
# Wake Island zone, which Marine Regions lists as an overlapping claim).
# Continental EEZs and Japan are left out.
REGIONS = [
    # region, name, iso3, parent, dep, mrgids
    ("ASM", "American Samoa", "ASM", "", True, [8444]),
    ("COK", "Cook Islands", "COK", "", True, [8446]),
    ("FJI", "Fiji", "FJI", "", True, [8325]),
    ("FSM", "Federated States of Micronesia", "FSM", "", True, [8316]),
    ("GUM", "Guam", "GUM", "", True, [48957]),
    ("KIR", "Kiribati", "KIR", "", True, [8488, 8450, 8441]),
    ("KIR_GIL", "Kiribati, Gilbert Islands", "KIR", "KIR", True, [8488]),
    ("KIR_PHX", "Kiribati, Phoenix Islands", "KIR", "KIR", True, [8450]),
    ("KIR_LIN", "Kiribati, Line Islands", "KIR", "KIR", True, [8441]),
    ("MHL", "Marshall Islands", "MHL", "", True, [8318]),
    ("MNP", "Northern Mariana Islands", "MNP", "", True, [48980]),
    ("NCL", "New Caledonia", "NCL", "", True, [8312]),
    ("NIU", "Niue", "NIU", "", True, [8447]),
    ("NRU", "Nauru", "NRU", "", True, [8317]),
    ("PCN", "Pitcairn Islands", "PCN", "", True, [8439]),
    ("PLW", "Palau", "PLW", "", True, [8315]),
    ("PNG", "Papua New Guinea", "PNG", "", True, [8324]),
    ("PYF", "French Polynesia", "PYF", "", True, [8440]),
    ("SLB", "Solomon Islands", "SLB", "", True, [8314]),
    ("TKL", "Tokelau", "TKL", "", True, [8449]),
    ("TON", "Tonga", "TON", "", True, [8448]),
    ("TUV", "Tuvalu", "TUV", "", True, [8326]),
    ("VUT", "Vanuatu", "VUT", "", True, [8313]),
    ("WLF", "Wallis and Futuna", "WLF", "", True, [8454]),
    ("WSM", "Samoa", "WSM", "", True, [8445]),
    # outer Pacific
    ("USA_HAW", "Hawaii", "USA", "", False, [8453]),
    ("UMI_JNS", "Johnston Atoll", "UMI", "", False, [8452]),
    ("UMI_PLM", "Palmyra Atoll and Kingman Reef", "UMI", "", False, [8443]),
    ("UMI_JRV", "Jarvis Island", "UMI", "", False, [8442]),
    ("UMI_HWB", "Howland and Baker Islands", "UMI", "", False, [8451]),
    ("UMI_WAK", "Wake Island", "UMI", "", False, [8319]),
    ("NFK", "Norfolk Island", "NFK", "", False, [8310]),
    ("CHL_EAS", "Easter Island", "CHL", "", False, [21787]),
    ("CPT", "Clipperton Island", "CPT", "", False, [8401]),
    ("ECU_GAL", "Galapagos Islands", "ECU", "", False, [8403]),
]

# Island groups that get a conformal projection of their own, first round:
# an oblique Mercator along elongated chains, an oblique stereographic where
# the islands spread about equally in every direction (Fiji).
OMERC = ["TON", "KIR_GIL", "KIR_PHX", "KIR_LIN", "USA_HAW"]
STERE = ["FJI"]

BASIN = "+proj=laea +lat_0=-5 +lon_0=180 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs"


def lon180(lon):
    return ((lon + 180.0) % 360.0) - 180.0


def fmt(v, nd):
    s = f"{v:.{nd}f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def laea(lat0, lon0):
    return (f"+proj=laea +lat_0={fmt(lat0, 1)} +lon_0={fmt(lon180(lon0), 1)} "
            "+x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs")


def sterea(lat0, lon0, k0):
    return (f"+proj=sterea +lat_0={fmt(lat0, 1)} +lon_0={fmt(lon180(lon0), 1)} "
            f"+k={fmt(k0, 4)} +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs")


def omerc(lat0, lonc, alpha, k0):
    return (f"+proj=omerc +lat_0={fmt(lat0, 1)} +lonc={fmt(lon180(lonc), 1)} "
            f"+alpha={fmt(alpha, 1)} +gamma={fmt(alpha, 1)} +k_0={fmt(k0, 4)} "
            "+x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs")


def project(geom, proj):
    t = Transformer.from_crs("EPSG:4326", proj, always_xy=True)
    return shapely.transform(geom, lambda xy: np.c_[t.transform(xy[:, 0], xy[:, 1])])


def snapped_bounds(geom):
    x0, y0, x1, y1 = geom.bounds
    return [math.floor(x0 / SNAP) * SNAP, math.floor(y0 / SNAP) * SNAP,
            math.ceil(x1 / SNAP) * SNAP, math.ceil(y1 / SNAP) * SNAP]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--eez", required=True)
    ap.add_argument("--islands", nargs="+", required=True)
    ap.add_argument("--out", default="inst/extdata")
    a = ap.parse_args()

    eez = {}
    for f in json.load(open(a.eez))["features"]:
        eez[int(f["properties"]["MRGID"])] = (f["properties"], shape(f["geometry"]))

    land = []
    for fn in a.islands:
        for f in json.load(open(fn))["features"]:
            g = shape(f["geometry"])
            land.extend(getattr(g, "geoms", [g]))
    tree = shapely.STRtree(land)

    geod = Geod(ellps="WGS84")
    regions, crs = [], []
    crs.append(dict(code="LAEA_BASIN", name="WGS 84 / Pacific basin LAEA",
                    kind="area", proj=BASIN, region="BASIN"))
    basin_parts = []

    for region, name, iso3, parent, dep, ids in REGIONS:
        # EEZ polygons are split at 180 in lon/lat; unite them in the basin
        # LAEA where they are whole, and take the centroid there.
        parts = [eez[i][1] for i in ids]
        sov = eez[ids[0]][0]["Sovereign1"]
        gb = unary_union([project(p, BASIN).buffer(0) for p in parts])
        if not parent:
            basin_parts.append(gb)
        c = gb.centroid
        inv = Transformer.from_crs(BASIN, "EPSG:4326", always_xy=True)
        clon, clat = inv.transform(c.x, c.y)
        clon, clat = round(clon % 360.0, 1), round(clat, 1)

        # lon/lat bounds in 0..360 (east may exceed 180)
        lons, lats = [], []
        for p in parts:
            for poly in getattr(p, "geoms", [p]):
                xs, ys = poly.exterior.xy
                lons.extend(np.mod(xs, 360.0))
                lats.extend(ys)
        west, east = math.floor(min(lons) * 10) / 10, math.ceil(max(lons) * 10) / 10
        south, north = math.floor(min(lats) * 10) / 10, math.ceil(max(lats) * 10) / 10

        area = sum(abs(geod.geometry_area_perimeter(p)[0]) for p in parts) / 1e6

        p_area = laea(clat, clon)
        crs.append(dict(code=f"LAEA_{region}", name=f"WGS 84 / {name} LAEA",
                        kind="area", proj=p_area, region=region))
        shape_code = f"LAEA_{region}"

        if region in OMERC or region in STERE:
            # EEZs exclude land, so fill their holes before looking for islands
            filled = [shapely.Polygon(q.exterior) for p in parts
                      for q in getattr(p, "geoms", [p])]
            hits = [land[i] for i in tree.query(unary_union(filled))]
            pts = []
            for h in hits:
                for p in filled:
                    if h.intersects(p):
                        q = h.intersection(p).representative_point()
                        pts.append((q.x % 360.0, q.y))
            pts = np.array(pts)
            loc = Transformer.from_crs("EPSG:4326", laea(clat, clon), always_xy=True)
            x, y = loc.transform(pts[:, 0], pts[:, 1])
            P = np.c_[x, y]
            P0 = P - P.mean(axis=0)
            mlon, mlat = Transformer.from_crs(laea(clat, clon), "EPSG:4326",
                                              always_xy=True).transform(*P.mean(axis=0))
            mlon, mlat = round(mlon % 360.0, 1), round(mlat, 1)

        if region in STERE:
            # centred on the islands' mean position; stereographic scale grows
            # as k0 (1 + d^2 / (4 R^2)) with distance d from the centre, so
            # k0 = 1 - d^2 / (8 R^2) balances it over the islands
            sloc = Transformer.from_crs("EPSG:4326", sterea(mlat, mlon, 1.0), always_xy=True)
            sx, sy = sloc.transform(pts[:, 0], pts[:, 1])
            dmax = np.hypot(sx, sy).max()
            k0 = round(1.0 - dmax ** 2 / (8 * R_MEAN ** 2), 4)
            shape_code = f"STERE_{region}"
            crs.append(dict(code=shape_code, name=f"WGS 84 / {name} stereographic",
                            kind="shape", proj=sterea(mlat, mlon, k0), region=region,
                            note=f"{len(pts)} islands; islands within {dmax / 1e3:.0f} km "
                                 "of the centre"))

        if region in OMERC:
            w, v = np.linalg.eigh(np.cov(P0.T))
            major = v[:, 1]
            # azimuth of the central line in (-90, 90], so that gamma = alpha
            # gives a grid that is north-up at the centre
            alpha = math.degrees(math.atan2(major[0], major[1]))
            alpha = ((alpha + 90.0) % 180.0) - 90.0
            alpha = round(alpha * 2) / 2
            # central line through the islands' mean position
            olon, olat = mlon, mlat
            perp = np.abs(P0 @ np.array([-major[1], major[0]]))
            dmax = perp.max()
            # balance scale error over the islands: k0 = 1 - d^2 / (4 R^2)
            k0 = round(1.0 - dmax ** 2 / (4 * R_MEAN ** 2), 4)
            shape_code = f"OMERC_{region}"
            crs.append(dict(code=shape_code, name=f"WGS 84 / {name} oblique Mercator",
                            kind="shape", proj=omerc(olat, olon, alpha, k0),
                            region=region,
                            note=f"{len(pts)} islands; central line azimuth {fmt(alpha, 1)}; "
                                 f"islands within {dmax / 1e3:.0f} km of the line"))

        regions.append(dict(region=region, name=name, iso3=iso3, parent=parent,
                            dep=str(dep).upper(), sovereign=sov, mrgid=";".join(str(i) for i in ids),
                            lon=fmt(clon, 1), lat=fmt(clat, 1),
                            west=fmt(west, 1), south=fmt(south, 1),
                            east=fmt(east, 1), north=fmt(north, 1),
                            area_km2=round(area),
                            crs_area=f"PACGRID:LAEA_{region}",
                            crs_shape=f"PACGRID:{shape_code}"))

    # grid extents: each region's EEZ in each of its projections
    byregion = {r["region"]: r for r in regions}
    allparts = unary_union(basin_parts)
    for c in crs:
        if c["region"] == "BASIN":
            ext = snapped_bounds(allparts)
            c.update(west=125, south=-35, east=275, north=35)
        else:
            ids = [int(i) for i in byregion[c["region"]]["mrgid"].split(";")]
            g = unary_union([project(eez[i][1], c["proj"]).buffer(0) for i in ids])
            ext = snapped_bounds(g)
            r = byregion[c["region"]]
            c.update(west=r["west"], south=r["south"], east=r["east"], north=r["north"])
        c.update(xmin=int(ext[0]), ymin=int(ext[1]), xmax=int(ext[2]), ymax=int(ext[3]))
        c.setdefault("note", "")

    with open(f"{a.out}/pacgrid-regions.csv", "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=list(regions[0].keys()), lineterminator="\n")
        w.writeheader()
        w.writerows(regions)
    cols = ["code", "name", "kind", "region", "proj", "west", "south", "east", "north",
            "xmin", "ymin", "xmax", "ymax", "note"]
    with open(f"{a.out}/pacgrid-crs.csv", "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=cols, lineterminator="\n")
        w.writeheader()
        w.writerows(crs)


if __name__ == "__main__":
    main()
