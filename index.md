# pacgrid

Named grids for mapping the Pacific without a seam at 180 degrees.

pacgrid holds definitions only: projections, grids, a tile matrix set
and a table of regions, as plain files that R, Python and web clients
read the same way. It holds no data and reads none; GDAL puts pixels
onto a grid.

| File | What it is |
|----|----|
| `inst/crs/PACGRID_*.json` | 45 projections as PROJJSON, under a `PACGRID` authority |
| `inst/proj/pacgrid.sql` | rows for a PROJ auxiliary database, so `PACGRID:` names resolve in PROJ, GDAL and pyproj |
| `inst/extdata/pacgrid-grids.json` | named grids: CRS, extent, resolution; the DEP tiling |
| `inst/extdata/pacgrid-crs.csv` | the projections as a table, with PROJ strings |
| `inst/extdata/pacgrid-regions.csv` | regions with grouping labels (DEP member, Oceania, subregion, island or continental), keyed to Marine Regions EEZ MRGIDs; defined in `data-raw/regions-input.csv` |
| `inst/tms/PacificLAEABasin.json` | OGC TileMatrixSet 2.0 for web maps of the whole basin |

## Grids

| Grid | CRS | Use |
|----|----|----|
| `dep_3832` | EPSG:3832, 96 km tiles from (-3,000,000, -4,000,000) | joining and caching Digital Earth Pacific products, which are stored on it |
| `lonlat_basin` | longitude and latitude, the physical Pacific: 120 E to 290 E (70 W), 60 S to 60 N (`+lon_wrap=180`) | interchange with lon/lat products such as OISST and ocean models |
| `laea_basin` | `PACGRID:LAEA_BASIN`, Lambert azimuthal equal-area at 5 S, 180, over the same physical box | basin-wide maps and areas |
| `laea_oceania` | `PACGRID:LAEA_BASIN`, extent of the default region set | maps of Oceania |
| `laea_<region>` | `PACGRID:LAEA_<region>`, centred on each EEZ | areas per country or territory |
| `omerc_<region>` | `PACGRID:OMERC_<region>`, along each island chain | shape and distance within Tonga, Hawaii, New Zealand and the Gilbert, Phoenix and Line Islands |
| `stere_fji` | `PACGRID:STERE_FJI`, oblique stereographic centred on Fiji | shape and distance within Fiji |

## Which Pacific

The Pacific has no single boundary, so pacgrid separates the ocean from
the regions in it.

- The basin grids are physical: `lonlat_basin` and `laea_basin` cover
  the ocean from 120 E to 70 W and 60 S to 60 N, with no judgement about
  who is in.
- Regions are a labelled list, not a line. Each row says whether it is a
  Digital Earth Pacific country or territory (`dep`), whether it is in
  Oceania (`oceania`), its subregion (Melanesia, Micronesia, Polynesia),
  and whether it is `island` or `continental`. “Pacific” is whatever set
  you filter to.
- The default set,
  [`pac_regions()`](https://hypertidy.github.io/pacgrid/reference/pac_regions.md),
  is Oceania in the cultural sense: Melanesia, Micronesia and Polynesia,
  with Hawaii, Easter Island and New Zealand as the corners of
  Polynesia. Norfolk Island, Clipperton, the Galapagos and Australia
  have rows with labels that keep them out of the default;
  `pac_regions("all")` includes them.
- Adding a region is one row in `data-raw/regions-input.csv` and a
  rebuild; it gets its equal-area projection and grid, and a conformal
  one if asked.

## R

``` r

# remotes::install_github("hypertidy/pacgrid")
library(pacgrid)

pac_regions()                               # Oceania; pac_regions("all") for every row
pac_grids()
pac_distortion(c(178.4, -157.9), c(-18.1, 21.3), "LAEA_BASIN")   # scale and shape error at Suva, Honolulu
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

## Articles

The package site has worked articles on mapping the Pacific with live
data, each run end to end:

- Mapping the Pacific: read native, project once, never shift; one map
  of Oceania and how far one projection stretches.
- Working across 180: vectors, rasters, bounding boxes and ggplot2
  labels.
- Choosing a projection for an island group: equal-area or conformal,
  compact groups and long chains, with measured scale errors.
- Land: Copernicus DEM and Digital Earth Pacific shorelines on Taveuni,
  across 180; small islands at a readable size.
- Bathymetry: GEBCO on the Oceania grid and on the Tonga Trench.
- Ocean and atmosphere: OISST and ERA5 on the lon/lat and equal-area
  grids.
- Digital Earth Pacific: tiles, items, a mosaic across 180, and joining
  on the DEP grid.
- Areas, pixels and hexagons.

The sources are in `vignettes/articles/`; they read data over the
network, so they are built by pkgdown and not by `R CMD check`.

## Python and the web

Nothing needs porting. The PROJJSON files load directly:

``` python
import json
from pyproj import CRS
crs = CRS.from_json(open("inst/crs/PACGRID_LAEA_BASIN.json").read())

grids = json.load(open("inst/extdata/pacgrid-grids.json"))["grids"]
```

To use `PACGRID:` names, build the auxiliary database against your own
PROJ (standard library only; it picks up pyproj’s `proj.db` if pyproj is
installed) and set `PROJ_AUX_DB` before PROJ is first used:

``` sh
python3 inst/python/pacgrid_proj_db.py pacgrid.db
export PROJ_AUX_DB=$PWD/pacgrid.db
gdalwarp -t_srs PACGRID:LAEA_BASIN ...
```

Web map clients that need a PROJ string (proj4js, OpenLayers) take the
`crs_proj` field of each grid. `PacificLAEABasin.json` is a quadtree on
the basin LAEA reaching from Palau to the Galapagos and Hawaii: level 0
is one 256 pixel tile of 131,072 m pixels, each level halves that, and
level 17 is 1 m. GDAL 3.10 and later read it as a COG `TILING_SCHEME`;
older GDAL wants the `crs` member as a string (`tools/check_gdal.sh`
shows how).

## Projections

Each projection is chosen for the question it answers, and each is a
full definition that travels with the data: GeoTIFF keys in a COG,
PROJJSON in GeoParquet, Zarr and STAC (`proj:projjson`, with `proj:code`
null). None needs an EPSG code. A code is a convenient name that can be
registered later without changing any data.

### Areas

EPSG:3832 is a Mercator projection. That makes it a good tiling for the
whole region, and areas measured on it are larger than on the ground by
`pac_mercator_area_scale(lat)`, about `1 / cos(lat)^2`: 1.03 at 10
degrees, 1.13 at 20, 1.28 at 28 (the southern edge of the DEP tiles),
1.31 at Norfolk Island, and close to 2 for New Zealand’s EEZ. An
equal-area projection has a factor of exactly 1 everywhere.

EEZ areas measured on each projection, as a ratio to the geodesic area
of the same polygons (Marine Regions EEZ v12; `tools/area_error.py`):

| Region | Latitude | Area (km2) | EPSG:3832 | Own LAEA | Basin LAEA |
|----|---:|---:|---:|---:|---:|
| American Samoa | -13.8 | 405,830 | 1.062 | 1.0000 | 1.0000 |
| Cook Islands | -14.9 | 1,969,553 | 1.081 | 1.0000 | 0.9998 |
| Fiji | -17.9 | 1,302,114 | 1.109 | 0.9999 | 0.9997 |
| Federated States of Micronesia | 6.8 | 3,007,718 | 1.017 | 1.0000 | 1.0000 |
| Guam | 12.9 | 208,234 | 1.053 | 1.0000 | 1.0000 |
| Kiribati | -2.9 | 3,440,220 | 1.009 | 1.0000 | 1.0000 |
| Marshall Islands | 10.1 | 2,002,220 | 1.036 | 1.0000 | 0.9999 |
| Northern Mariana Islands | 18.2 | 763,626 | 1.111 | 1.0000 | 0.9998 |
| New Caledonia | -21.0 | 1,175,971 | 1.150 | 1.0000 | 0.9999 |
| Niue | -19.5 | 318,140 | 1.126 | 1.0000 | 1.0000 |
| Nauru | -0.6 | 309,261 | 1.001 | 1.0000 | 1.0000 |
| Pitcairn Islands | -24.6 | 842,291 | 1.210 | 1.0000 | 1.0002 |
| Palau | 6.4 | 616,431 | 1.014 | 1.0000 | 1.0000 |
| Papua New Guinea | -5.4 | 2,399,617 | 1.016 | 1.0000 | 1.0001 |
| French Polynesia | -18.6 | 4,766,689 | 1.128 | 1.0000 | 1.0001 |
| Solomon Islands | -10.0 | 1,602,781 | 1.033 | 0.9999 | 0.9998 |
| Tokelau | -8.6 | 320,548 | 1.023 | 0.9999 | 1.0001 |
| Tonga | -20.2 | 666,052 | 1.139 | 1.0000 | 1.0000 |
| Tuvalu | -7.8 | 753,133 | 1.020 | 1.0000 | 1.0000 |
| Vanuatu | -16.6 | 625,850 | 1.090 | 1.0000 | 1.0000 |
| Wallis and Futuna | -12.7 | 250,614 | 1.052 | 1.0000 | 1.0000 |
| Samoa | -13.3 | 130,480 | 1.056 | 1.0000 | 1.0000 |
| New Zealand | -41.9 | 4,104,551 | 1.909 | 1.0000 | 1.0000 |
| Hawaii | 23.9 | 2,474,715 | 1.204 | 1.0000 | 1.0000 |
| Easter Island | -26.8 | 729,763 | 1.256 | 1.0000 | 1.0000 |
| Johnston Atoll | 16.7 | 442,443 | 1.091 | 1.0000 | 1.0000 |
| Palmyra Atoll and Kingman Reef | 6.7 | 353,670 | 1.015 | 1.0000 | 0.9998 |
| Jarvis Island | -0.9 | 323,186 | 1.001 | 0.9999 | 0.9997 |
| Howland and Baker Islands | 0.8 | 434,894 | 1.001 | 1.0000 | 1.0000 |
| Wake Island | 19.5 | 406,970 | 1.126 | 1.0000 | 1.0004 |
| Norfolk Island | -29.1 | 430,600 | 1.309 | 1.0000 | 1.0002 |
| Clipperton Island | 10.3 | 435,657 | 1.034 | 1.0000 | 1.0000 |
| Galapagos Islands | -0.1 | 841,438 | 1.002 | 1.0000 | 0.9999 |
| Australia | -26.8 | 6,873,830 | 1.321 | 1.0000 | 1.0000 |

The equal-area columns differ from 1 by at most 0.04 percent, the basin
LAEA included even at the Galapagos, 90 degrees from its centre; and
that residue is the straight polygon edges between vertices, not the
projection. Habitat or land-cover areas summed from pixels behave the
same way: on EPSG:3832 they need a per-pixel
`1 / pac_mercator_area_scale(lat)` weight; on an LAEA grid every pixel
has the same area.

### Shape and distance

For maps and distances within an island group, a conformal projection
centred on the group keeps scale closest to true: an oblique Mercator
along an elongated chain, a stereographic where the islands spread about
equally in every direction (Fiji). Largest point-scale departure from 1
at the group’s islands (Natural Earth 10 m islands;
`tools/scale_error.py` computes the same over the EEZ boundary):

| Island group | EPSG:3832 | Own LAEA | Own conformal | Conformal projection |
|----|---:|---:|---:|----|
| Fiji | 7.6% | 0.10% | 0.14% | `PACGRID:STERE_FJI` |
| Kiribati, Gilbert Islands | 0.1% | 0.07% | 0.12% | `PACGRID:OMERC_KIR_GIL` |
| Kiribati, Phoenix Islands | 0.3% | 0.01% | 0.01% | `PACGRID:OMERC_KIR_PHX` |
| Kiribati, Line Islands | 2.0% | 0.19% | 0.03% | `PACGRID:OMERC_KIR_LIN` |
| Tonga | 8.1% | 0.07% | 0.03% | `PACGRID:OMERC_TON` |
| Hawaii | 13.6% | 0.41% | 0.01% | `PACGRID:OMERC_USA_HAW` |
| New Zealand (North, South and Stewart Islands) | 47.1% | 0.19% | 0.07% | `PACGRID:OMERC_NZL` |

The LAEA column is the larger of its two scales: an equal-area
projection stretches one way as much as it shrinks the other, so shapes
change slightly. The conformal projections have a single scale at each
point and keep angles exact. The oblique Mercator pays off most along
long chains: Tonga, the Line Islands, and the Hawaiian chain, which runs
2,500 km from Hawaii Island to Kure Atoll within 100 km of one line.

## The 180 meridian

Sources disagree: GEBCO, CMEMS and MUR are stored in -180..180, OISST in
0..360, DEP in EPSG:3832. pacgrid’s rule is to warp onto a named grid at
read time and never store a shifted copy:

- the `lonlat_basin` grid has `+lon_wrap=180`, and GDAL reads both
  halves of a -180..180 source into it in one warp;
- every projected grid is continuous across 180;
- [`pac_tiles()`](https://hypertidy.github.io/pacgrid/reference/pac_tiles.md)
  accepts boxes written either way (`c(175, -20, 185, -15)` or
  `c(175, -20, -175, -15)`);
- region centroids are computed in the basin LAEA, because a centroid of
  an EEZ split at 180, taken in lon/lat, lands on the wrong side of the
  world (Fiji’s lands in the Indian Ocean).

## Checks

- `tests/testthat`: grids, tiles against DEP’s published
  `dep_grid.parquet`, the auxiliary database, and warps of a -180..180
  test grid onto the lon/lat and projected grids with the `gdalwarp`
  command line (and with gdalraster where it is installed), checking
  values on both sides of 180 and no gap at the seam.
- `tools/check_gdal.sh`: the same seam checks with GDAL and PROJ alone,
  COG round trips of code-less PACGRID projections, and tiling on the
  TMS.
- `tools/check_dep_grid.py`: all 531 tiles of DEP’s `dep_grid.parquet`
  against the `dep_3832` definition, from Python with pyproj only.

## Sources

- Digital Earth Pacific tiling: `digitalearthpacific/dep-tools`,
  `dep_tools/grids.py`; tile grid
  `s3://dep-public-data/ancillary/grids/dep_grid.parquet`.
- EEZs: Flanders Marine Institute, Maritime Boundaries Geodatabase
  version 12, <https://www.marineregions.org/> (CC BY 4.0). See
  `data-raw/README.md` for how the region table and projection
  parameters were derived.
- Islands: Natural Earth 10 m land and minor islands (public domain).
