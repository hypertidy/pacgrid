<!-- README.md is written by hand; the numbers come from the scripts in tools/ -->

# pacgrid

Named grids for mapping the Pacific without a seam at 180 degrees.

pacgrid holds definitions only: projections, grids, a tile matrix set and a
table of regions, as plain files that R, Python and web clients read the
same way. It holds no data and reads none; GDAL puts pixels onto a grid.

| File | What it is |
|---|---|
| `inst/crs/PACGRID_*.json` | 31 projections as PROJJSON, under a `PACGRID` authority |
| `inst/proj/pacgrid.sql` | rows for a PROJ auxiliary database, so `PACGRID:` names resolve in PROJ, GDAL and pyproj |
| `inst/extdata/pacgrid-grids.json` | named grids: CRS, extent, resolution; the DEP tiling |
| `inst/extdata/pacgrid-crs.csv` | the projections as a table, with PROJ strings |
| `inst/extdata/pacgrid-regions.csv` | Digital Earth Pacific countries and territories and the Kiribati island groups, keyed to Marine Regions EEZ MRGIDs |
| `inst/tms/PacificLAEABasin.json` | OGC TileMatrixSet 2.0 for web maps of the whole basin |

## Grids

| Grid | CRS | Use |
|---|---|---|
| `dep_3832` | EPSG:3832, 96 km tiles from (-3,000,000, -4,000,000) | joining and caching Digital Earth Pacific products, which are stored on it |
| `lonlat_basin` | longitude and latitude, 125 E to 240 E (`+lon_wrap=180`) | interchange with lon/lat products such as OISST and ocean models |
| `laea_basin` | `PACGRID:LAEA_BASIN`, Lambert azimuthal equal-area at 5 S, 180 | basin-wide maps and areas |
| `laea_<region>` | `PACGRID:LAEA_<region>`, centred on each EEZ | areas per country or territory |
| `omerc_<region>` | `PACGRID:OMERC_<region>`, along each island chain | shape and distance within Tonga and the Gilbert, Phoenix and Line Islands |
| `stere_fji` | `PACGRID:STERE_FJI`, oblique stereographic centred on Fiji | shape and distance within Fiji |

## R

```r
# remotes::install_github("hypertidy/pacgrid")
library(pacgrid)

pac_grids()
g <- pac_grid("laea_fji", res = 500)        # CRS, extent, resolution, dimension

# put any GDAL source onto a grid: a lazy VRT, read across 180 in one pass
dsn <- pac_warp("/vsicurl/https://.../gebco.tif", "laea_fji", res = 500)

# the same as plain gdalwarp arguments, for any GDAL binding
pac_warp_args("lonlat_basin", res = 0.05)

# Digital Earth Pacific tiles for a box across 180 (no PROJ needed)
pac_tiles(c(176, -19.5, -178, -15.5))

# PACGRID: names everywhere PROJ is used, after one call per session
pac_use_proj_db()
```

## Python and the web

Nothing needs porting. The PROJJSON files load directly:

```python
import json
from pyproj import CRS
crs = CRS.from_json(open("inst/crs/PACGRID_LAEA_BASIN.json").read())

grids = json.load(open("inst/extdata/pacgrid-grids.json"))["grids"]
```

To use `PACGRID:` names, build the auxiliary database against your own PROJ
(standard library only; it picks up pyproj's `proj.db` if pyproj is
installed) and set `PROJ_AUX_DB` before PROJ is first used:

```sh
python3 inst/python/pacgrid_proj_db.py pacgrid.db
export PROJ_AUX_DB=$PWD/pacgrid.db
gdalwarp -t_srs PACGRID:LAEA_BASIN ...
```

Web map clients that need a PROJ string (proj4js, OpenLayers) take the
`crs_proj` field of each grid. `PacificLAEABasin.json` is a quadtree on the
basin LAEA: level 0 is one 256 pixel tile of 65,536 m pixels, each level
halves that, and level 16 is 1 m. GDAL 3.10 and later read it as a COG
`TILING_SCHEME`; older GDAL wants the `crs` member as a string
(`tools/check_gdal.sh` shows how).

## Projections

Each projection is chosen for the question it answers, and each is a full
definition that travels with the data: GeoTIFF keys in a COG, PROJJSON in
GeoParquet, Zarr and STAC (`proj:projjson`, with `proj:code` null). None
needs an EPSG code. A code is a convenient name that can be registered later
without changing any data.

### Areas

EPSG:3832 is a Mercator projection. That makes it a good tiling for the
whole region, and areas measured on it are larger than on the ground by
`pac_mercator_area_scale(lat)`, about `1 / cos(lat)^2`: 1.03 at 10 degrees,
1.13 at 20, 1.28 at 28 (the southern edge of the DEP tiles). An equal-area
projection has a factor of exactly 1 everywhere.

EEZ areas measured on each projection, as a ratio to the geodesic area of the
same polygons (Marine Regions EEZ v12; `tools/area_error.py`):

| Region | Latitude | Area (km2) | EPSG:3832 | Own LAEA | Basin LAEA |
|---|---:|---:|---:|---:|---:|
| American Samoa | -13.8 | 405,862 | 1.062 | 0.9999 | 1.0000 |
| Cook Islands | -14.9 | 1,969,135 | 1.081 | 0.9999 | 0.9998 |
| Fiji | -17.9 | 1,302,872 | 1.110 | 0.9998 | 0.9997 |
| Federated States of Micronesia | 6.8 | 3,012,255 | 1.017 | 0.9999 | 0.9999 |
| Guam | 12.9 | 208,697 | 1.053 | 0.9999 | 0.9999 |
| Kiribati | -2.9 | 3,439,745 | 1.009 | 0.9999 | 1.0000 |
| Marshall Islands | 10.1 | 2,003,768 | 1.036 | 0.9999 | 1.0000 |
| Northern Mariana Islands | 18.2 | 763,625 | 1.111 | 1.0000 | 0.9998 |
| New Caledonia | -21.0 | 1,197,729 | 1.150 | 0.9999 | 0.9999 |
| Niue | -19.5 | 318,197 | 1.126 | 1.0000 | 1.0000 |
| Nauru | -0.6 | 308,892 | 1.001 | 0.9999 | 1.0004 |
| Pitcairn Islands | -24.6 | 841,542 | 1.210 | 1.0000 | 1.0002 |
| Palau | 6.4 | 615,015 | 1.014 | 0.9999 | 1.0004 |
| Papua New Guinea | -5.6 | 2,861,366 | 1.015 | 0.9999 | 0.9999 |
| French Polynesia | -18.6 | 4,775,989 | 1.128 | 0.9999 | 1.0001 |
| Solomon Islands | -10.0 | 1,633,634 | 1.033 | 0.9999 | 0.9997 |
| Tokelau | -8.6 | 320,853 | 1.023 | 0.9999 | 0.9999 |
| Tonga | -20.2 | 666,459 | 1.139 | 1.0000 | 1.0001 |
| Tuvalu | -7.8 | 752,674 | 1.020 | 0.9999 | 0.9999 |
| Vanuatu | -16.6 | 635,989 | 1.090 | 1.0000 | 1.0000 |
| Wallis and Futuna | -12.8 | 263,054 | 1.052 | 0.9999 | 0.9999 |
| Samoa | -13.3 | 133,338 | 1.056 | 0.9999 | 1.0000 |

The equal-area columns differ from 1 by at most 0.04 percent, and that
residue is the straight polygon edges between vertices, not the projection.
Habitat or land-cover areas summed from pixels behave the same way: on
EPSG:3832 they need a per-pixel `1 / pac_mercator_area_scale(lat)` weight; on
an LAEA grid every pixel has the same area.

### Shape and distance

For maps and distances within an island group, a conformal projection
centred on the group keeps scale closest to true: an oblique Mercator along
an elongated chain, a stereographic where the islands spread about equally in
every direction (Fiji). Largest point-scale departure from 1 at the group's
islands (Natural Earth 10 m islands; `tools/scale_error.py` computes the same
over the EEZ boundary):

| Island group | EPSG:3832 | Own LAEA | Own conformal | Conformal projection |
|---|---:|---:|---:|---|
| Fiji | 7.6% | 0.10% | 0.14% | `PACGRID:STERE_FJI` |
| Kiribati, Gilbert Islands | 0.1% | 0.07% | 0.12% | `PACGRID:OMERC_KIR_GIL` |
| Kiribati, Phoenix Islands | 0.3% | 0.01% | 0.01% | `PACGRID:OMERC_KIR_PHX` |
| Kiribati, Line Islands | 2.0% | 0.19% | 0.03% | `PACGRID:OMERC_KIR_LIN` |
| Tonga | 8.1% | 0.07% | 0.03% | `PACGRID:OMERC_TON` |

The LAEA column is the larger of its two scales: an equal-area projection
stretches one way as much as it shrinks the other, so shapes change slightly.
The conformal projections have a single scale at each point and keep angles
exact. The oblique Mercator pays off most along long chains (Tonga, the Line
Islands).

## The 180 meridian

Sources disagree: GEBCO, CMEMS and MUR are stored in -180..180, OISST in
0..360, DEP in EPSG:3832. pacgrid's rule is to warp onto a named grid at read
time and never store a shifted copy:

* the `lonlat_basin` grid has `+lon_wrap=180`, and GDAL reads both halves of a
  -180..180 source into it in one warp;
* every projected grid is continuous across 180;
* `pac_tiles()` accepts boxes written either way (`c(175, -20, 185, -15)` or
  `c(175, -20, -175, -15)`);
* region centroids are computed in the basin LAEA, because a centroid of an
  EEZ split at 180, taken in lon/lat, lands on the wrong side of the world
  (Fiji's lands in the Indian Ocean).

## Checks

* `tests/testthat`: grids, tiles against DEP's published `dep_grid.parquet`,
  the auxiliary database, and warps of a -180..180 test grid onto the lon/lat
  and projected grids with the `gdalwarp` command line (and with gdalraster
  where it is installed), checking values on both sides of 180 and no gap at
  the seam.
* `tools/check_gdal.sh`: the same seam checks with GDAL and PROJ alone, COG
  round trips of code-less PACGRID projections, and tiling on the TMS.
* `tools/check_dep_grid.py`: all 531 tiles of DEP's `dep_grid.parquet`
  against the `dep_3832` definition, from Python with pyproj only.

## Sources

* Digital Earth Pacific tiling: `digitalearthpacific/dep-tools`,
  `dep_tools/grids.py`; tile grid `s3://dep-public-data/ancillary/grids/dep_grid.parquet`.
* EEZs: Flanders Marine Institute, Maritime Boundaries Geodatabase version 12,
  https://www.marineregions.org/ (CC BY 4.0). See `data-raw/README.md` for
  how the region table and projection parameters were derived.
* Islands: Natural Earth 10 m land and minor islands (public domain).
