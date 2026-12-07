"""Build the pacgrid CRS, grid and tile matrix set files.

Reads   inst/extdata/pacgrid-crs.csv  (written by fit_regions.py)
Writes  inst/crs/PACGRID_<code>.json   PROJJSON, one per CRS
        inst/proj/pacgrid.sql          rows for a PROJ auxiliary database; the
                                       database itself is built against the
                                       reader's own proj.db (pac_proj_db() in
                                       R, inst/python/pacgrid_proj_db.py)
        inst/extdata/pacgrid-grids.json
        inst/tms/PacificLAEABasin.json OGC TileMatrixSet 2.0

Needs pyproj and the PROJ command line tools (projinfo). Run from the
package root:  python3 data-raw/build_crs.py
"""

import csv
import json
import math
import os
import subprocess
import tempfile

from pyproj import CRS

AUTH = "PACGRID"
CRS_DIR = "inst/crs"
PROJ_DIR = "inst/proj"


def lon180(lon):
    v = ((float(lon) + 180.0) % 360.0) - 180.0
    return 180.0 if v == -180.0 and float(lon) > 0 else v


def area_name(row):
    if row["region"] == "BASIN":
        return "Pacific Ocean, 120 E to 70 W, 60 S to 60 N."
    nm = row["name"].replace("WGS 84 / ", "")
    for suffix in (" LAEA", " oblique Mercator", " stereographic"):
        nm = nm.replace(suffix, "")
    return f"{nm}, exclusive economic zone (Marine Regions MRGID {row['mrgid']})."


def projjson(row):
    """A ProjectedCRS on EPSG:4326 with the conversion from the PROJ string."""
    base = CRS.from_epsg(4326).to_json_dict()
    base.pop("$schema", None)
    for k in ("scope", "area", "bbox", "usages"):
        base.pop(k, None)
    conv = CRS.from_proj4(row["proj"]).to_json_dict()["conversion"]
    conv["name"] = row["name"].replace("WGS 84 / ", "")
    west, east = lon180(row["west"]), lon180(row["east"])
    return {
        "$schema": "https://proj.org/schemas/v0.7/projjson.schema.json",
        "type": "ProjectedCRS",
        "name": row["name"],
        "base_crs": base,
        "conversion": conv,
        "coordinate_system": {
            "subtype": "Cartesian",
            "axis": [
                {"name": "Easting", "abbreviation": "E", "direction": "east", "unit": "metre"},
                {"name": "Northing", "abbreviation": "N", "direction": "north", "unit": "metre"},
            ],
        },
        "scope": ("Area statistics and maps." if row["kind"] == "area"
                  else "Shape and distance within an island group."),
        "area": area_name(row),
        "bbox": {"south_latitude": float(row["south"]), "west_longitude": west,
                 "north_latitude": float(row["north"]), "east_longitude": east},
        "id": {"authority": AUTH, "code": row["code"]},
    }


# Newer EPSG releases renamed two Hotine parameters; the PROJ database
# constraints of the projinfo that writes the SQL may want the older names.
# Parameters are matched by EPSG code when read, so either name is safe.
PARAM_NAMES = {
    "Azimuth at projection centre": "Azimuth of initial line",
    "Scale factor at projection centre": "Scale factor on initial line",
}


def sql_for(row, path):
    """INSERT statements from projinfo, with our own extent and scope."""
    pj = json.load(open(path))
    for p in pj["conversion"]["parameters"]:
        p["name"] = PARAM_NAMES.get(p["name"], p["name"])
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as tf:
        json.dump(pj, tf)
    out = subprocess.run(["projinfo", "-q", "-o", "SQL", "--output-id",
                          f"{AUTH}:{row['code']}", f"@{tf.name}"],
                         check=True, capture_output=True, text=True)
    os.remove(tf.name)
    if "INSERT INTO projected_crs" not in out.stdout:
        raise RuntimeError(f"projinfo SQL export failed for {row['code']}: {out.stderr}")
    out = out.stdout
    code = row["code"]
    west, east = lon180(row["west"]), lon180(row["east"])
    ext = (f"INSERT INTO extent VALUES('{AUTH}','EXTENT_{code}','{row['name']}',"
           f"'{row['name']} area of use.',{float(row['south'])},{float(row['north'])},"
           f"{west},{east},0);")
    out = out.replace("'PROJ','EXTENT_UNKNOWN'", f"'{AUTH}','EXTENT_{code}'")
    return ext + "\n" + out


def grid_entry(row, crsjson):
    return {
        "name": row["code"].lower(),
        "crs": f"{AUTH}:{row['code']}",
        "crs_file": f"crs/{AUTH}_{row['code']}.json",
        "crs_proj": row["proj"],
        "extent": [int(row["xmin"]), int(row["ymin"]), int(row["xmax"]), int(row["ymax"])],
        "resolution": [1000, 1000],
        "region": row["region"],
        "kind": row["kind"],
    }


def main():
    rows = list(csv.DictReader(open("inst/extdata/pacgrid-crs.csv")))
    mrgid = {r["region"]: r["mrgid"] for r in csv.DictReader(open("inst/extdata/pacgrid-regions.csv"))}
    for r in rows:
        r["mrgid"] = mrgid.get(r["region"], "")
    os.makedirs(CRS_DIR, exist_ok=True)
    os.makedirs(PROJ_DIR, exist_ok=True)
    for f in os.listdir(CRS_DIR):
        if f.endswith(".json"):
            os.remove(os.path.join(CRS_DIR, f))

    sql = ["-- pacgrid PROJ auxiliary database content, generated by data-raw/build_crs.py"]
    grids = []
    crs_json = {}
    for row in rows:
        pj = projjson(row)
        CRS.from_json_dict(pj)  # must parse
        path = os.path.join(CRS_DIR, f"{AUTH}_{row['code']}.json")
        with open(path, "w") as fh:
            json.dump(pj, fh, indent=2)
            fh.write("\n")
        crs_json[row["code"]] = pj
        sql.append(sql_for(row, path))
        grids.append(grid_entry(row, pj))

    # the DEP join grid and the lon/lat interchange grid
    dep = {
        "name": "dep_3832",
        "crs": "EPSG:3832",
        "extent": [-3000000 + 9 * 96000, -4000000 + 8 * 96000,
                   -3000000 + 131 * 96000, -4000000 + 66 * 96000],
        "resolution": [30, 30],
        "tile_origin": [-3000000, -4000000],
        "tile_size": [96000, 96000],
        "tile_index": "column from tile_origin x, row from tile_origin y, both increasing "
                      "(north is up); tile (c, r) covers x0 + c * size to x0 + (c + 1) * size",
        "region": "BASIN",
        "kind": "join",
        "note": "Digital Earth Pacific tiling (dep-tools grids.py); extent covers the "
                "published dep_grid.parquet tiles, columns 9 to 130 and rows 8 to 65",
    }
    lonlat = {
        "name": "lonlat_basin",
        "crs": "+proj=longlat +datum=WGS84 +lon_wrap=180 +no_defs +type=crs",
        "extent": [120, -60, 290, 60],
        "resolution": [0.05, 0.05],
        "region": "BASIN",
        "kind": "interchange",
        "note": "Longitudes run past 180; GDAL reads both halves of a -180..180 "
                "source in one warp when the target CRS has +lon_wrap=180",
    }
    oce = json.load(open("data-raw/derived-grids.json"))["laea_oceania"]
    oceania = {
        "name": "laea_oceania",
        "crs": f"{AUTH}:LAEA_BASIN",
        "crs_file": f"crs/{AUTH}_LAEA_BASIN.json",
        "crs_proj": next(r["proj"] for r in rows if r["code"] == "LAEA_BASIN"),
        "extent": oce,
        "resolution": [5000, 5000],
        "region": "OCEANIA",
        "kind": "area",
        "note": "The default region set (pac_regions()): the EEZs of Melanesia, "
                "Micronesia and Polynesia, on the basin LAEA",
    }
    grids = [dep, lonlat] + grids
    grids.insert([g["name"] for g in grids].index("laea_basin") + 1, oceania)
    for g in grids:
        if g["name"] == "laea_basin":
            g["resolution"] = [5000, 5000]
            g["note"] = "The physical Pacific, 120 E to 70 W, 60 S to 60 N"
    with open("inst/extdata/pacgrid-grids.json", "w") as fh:
        json.dump({"pacgrid_grids": "0.1", "grids": grids}, fh, indent=1)
        fh.write("\n")

    sqltext = "\n".join(sql) + "\n"
    with open(os.path.join(PROJ_DIR, "pacgrid.sql"), "w") as fh:
        fh.write(sqltext)

    # OGC TileMatrixSet 2.0 on the basin LAEA: a square of side 2^25 m
    # centred on (5 S, 180), reaching Galapagos and Hawaii, 256 pixel tiles,
    # level z pixel size 2^(17 - z) m.
    half = 2.0 ** 24
    mats = []
    for z in range(0, 18):
        cell = 2.0 ** (17 - z)
        n = 2 ** z
        mats.append({
            "id": str(z),
            "scaleDenominator": cell / 0.00028,
            "cellSize": cell,
            "cornerOfOrigin": "topLeft",
            "pointOfOrigin": [-half, half],
            "tileWidth": 256, "tileHeight": 256,
            "matrixWidth": n, "matrixHeight": n,
        })
    tms = {
        "id": "PacificLAEABasin",
        "title": "Pacific basin, Lambert azimuthal equal-area at 5 S, 180",
        "description": "Quadtree tile matrix set on PACGRID:LAEA_BASIN. Level 0 is one "
                       "256 pixel tile of 131072 m pixels; each level halves the pixel size.",
        "uri": "https://github.com/hypertidy/pacgrid/inst/tms/PacificLAEABasin.json",
        "crs": {"wkt": crs_json["LAEA_BASIN"]},
        "orderedAxes": ["E", "N"],
        "boundingBox": {"lowerLeft": [-half, -half], "upperRight": [half, half],
                        "crs": {"wkt": crs_json["LAEA_BASIN"]}},
        "tileMatrices": mats,
    }
    with open("inst/tms/PacificLAEABasin.json", "w") as fh:
        json.dump(tms, fh, indent=1)
        fh.write("\n")


if __name__ == "__main__":
    main()
