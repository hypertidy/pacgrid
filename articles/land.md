# Land: coastlines, elevation and small islands

Pacific land comes in very different sizes. New Guinea is the second
largest island on Earth, Viti Levu and the Big Island of Hawaii are each
about 10,000 km2, and most of the rest are atolls and reef islands a few
hundred metres across. Land sources come in different shapes as well:
global outlines in longitude and latitude, Landsat-derived shorelines in
EPSG:3832, and 30 m elevation tiles in one degree squares. This article
puts all three on one grid around Taveuni, the Fijian island that the
180 degree meridian crosses, and then shows small islands at a readable
size.

``` r

library(pacgrid)
library(sf)
library(gdalraster)
library(ximage)
```

## A grid for the island

The grid is the Fiji conformal projection, `PACGRID:STERE_FJI`, at 30 m,
cropped to a box around Taveuni. Write the box in longitude and latitude
however is convenient (here with longitudes past 180), project its
corners, and let
[`pac_grid()`](https://hypertidy.github.io/pacgrid/reference/pac_grid.md)
snap it to the grid’s cells:

``` r

corners <- rbind(c(179.80, -17.10), c(180.15, -16.65))
xy <- sf_project("OGC:CRS84", pac_crs("STERE_FJI"), corners)
g <- pac_grid("stere_fji", res = 30,
              extent = c(min(xy[, 1]), min(xy[, 2]), max(xy[, 1]), max(xy[, 2])))
g$extent
#> [1]  31870  66280  69280 115930
g$dimension
#> [1] 1247 1655
```

## Elevation: Copernicus DEM tiles on both sides of 180

The Copernicus GLO-30 DEM is published as one cloud-optimised GeoTIFF
per one degree square of longitude and latitude. Taveuni needs four of
them, two east of 180 and two west of it:

``` r

cop <- function(lat, lon) {
  ns <- if (lat < 0) sprintf("S%02d", -lat) else sprintf("N%02d", lat)
  ew <- if (lon < 0) sprintf("W%03d", -lon) else sprintf("E%03d", lon)
  id <- sprintf("Copernicus_DSM_COG_10_%s_00_%s_00_DEM", ns, ew)
  sprintf("/vsicurl/https://copernicus-dem-30m.s3.amazonaws.com/%s/%s.tif", id, id)
}
tiles <- c(cop(-17, 179), cop(-18, 179), cop(-17, -180), cop(-18, -180))
basename(tiles)
#> [1] "Copernicus_DSM_COG_10_S17_00_E179_00_DEM.tif"
#> [2] "Copernicus_DSM_COG_10_S18_00_E179_00_DEM.tif"
#> [3] "Copernicus_DSM_COG_10_S17_00_W180_00_DEM.tif"
#> [4] "Copernicus_DSM_COG_10_S18_00_W180_00_DEM.tif"
```

A VRT mosaic of the four tiles is a valid GDAL dataset, but its extent
runs from -180 to 180, the whole width of the Earth, with data only at
the two edges. That is fine: the warp works backwards from the target
grid, so it reads only the pixels the grid needs, from both edges. The
target is about as fine as the source, so name the full-resolution level
with `-ovr NONE` (see [Working across
180](https://hypertidy.github.io/pacgrid/articles/across-180.md) for
why).

``` r

mosaic <- tempfile(fileext = ".vrt")
buildVRT(mosaic, tiles, quiet = TRUE)
ds <- new(GDALRaster, mosaic)
ds$bbox()
#> [1] -180.00014  -17.99986  179.99986  -15.99986
ds$close()

dem <- pac_warp(mosaic, g, options = c("-ovr", "NONE"))
ds <- new(GDALRaster, dem)
z <- read_ds(ds)
ds$close()
range(z)
#> [1]   -1.058868 1226.080933
```

## Shorelines: Digital Earth Pacific, already in EPSG:3832

DEP’s coastlines product holds annual shorelines mapped from Landsat,
stored in EPSG:3832 in one GeoPackage. EPSG:3832 is continuous across
180, so a spatial filter in its metres needs no special handling. Take
the grid’s footprint into EPSG:3832 and read only what falls inside it.
The GeoPackage is 2 GB, but its spatial index means only a few megabytes
are read.

``` r

frame <- st_as_sfc(st_bbox(setNames(g$extent, c("xmin", "ymin", "xmax", "ymax")),
                           crs = st_crs(g$wkt)))
spat <- st_bbox(st_transform(st_segmentize(frame, 1000), "EPSG:3832"))
coast <- "/vsicurl/https://dep-public-data.s3.us-west-2.amazonaws.com/dep_ls_coastlines/dep_ls_coastlines_0-7-0-55.gpkg"
shore <- read_sf(coast, layer = "shorelines_annual",
                 wkt_filter = st_as_text(st_as_sfc(spat)))
st_crs(shore)$input
#> [1] "WGS 84 / PDC Mercator"
table(shore$year)
#> 
#> 1999 2000 2001 2002 2003 2004 2005 2006 2007 2008 2009 2010 2011 2012 2013 2014 
#>    6   10   12   12   12   11   11   11   12   13   11   12   11   11   11   15 
#> 2015 2016 2017 2018 2019 2020 2021 2022 2023 
#>   15   13   16   17   17   17   17   12   16
shore <- st_transform(shore[shore$year == max(shore$year), ], g$wkt)
```

``` r

z[z <= 0] <- NA   # the DEM is 0 over the sea
par(mar = rep(0, 4), bg = "aliceblue")
ximage(z, col = hcl.colors(96, "Terrain 2"), asp = 1, axes = FALSE)
plot(st_geometry(shore), col = "firebrick", lwd = 0.8, add = TRUE)
meridian <- st_transform(st_sfc(st_linestring(cbind(180, seq(-17.2, -16.5, by = 0.01))),
                                crs = "OGC:CRS84"), g$wkt)
plot(meridian, lty = 2, col = "grey30", add = TRUE)
```

![](land_files/figure-html/taveuni-1.png)

The dashed line is the 180 degree meridian. On this grid it is just
another line: the elevation tiles from either side meet without a gap,
and the DEP shoreline (red, the latest year in the file) follows the
coast of the elevation model across it.

## Small islands at a readable size

On a map of a whole country, most islands are a few pixels or less. A
common answer is a panel per island, each drawn at its own scale. That
works well if each panel uses a projection centred on its island, so
that the shape is right, and says how wide it is, so that the scale is
clear.

Here are Tonga’s largest islands from Natural Earth, each projected to
an equal-area projection centred on itself:

``` r

ne <- "/vsicurl/https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_land.geojson"
box <- st_as_sfc("POLYGON ((-176.5 -22.5, -173.5 -22.5, -173.5 -15.5, -176.5 -15.5, -176.5 -22.5))",
                 crs = "OGC:CRS84")
## the filter returns whole features, which can be large multipolygons, so
## clip them to the box as well
ton <- st_intersection(st_geometry(read_sf(ne, wkt_filter = st_as_text(box))), box)
isl <- st_cast(st_union(st_make_valid(st_transform(ton, pac_crs("LAEA_TON")))), "POLYGON")
isl <- isl[order(-as.numeric(st_area(isl)))][1:6]
round(as.numeric(st_area(isl)) / 1e6, 1)   # km2
#> [1] 257.3 119.4  78.7  41.8  41.1  19.4
```

``` r

local_laea <- function(g) {
  cc <- st_coordinates(st_transform(st_centroid(g), "OGC:CRS84"))
  st_transform(g, sprintf("+proj=laea +lat_0=%.3f +lon_0=%.3f +datum=WGS84 +units=m +no_defs",
                          cc[2], cc[1]))
}
op <- par(mfrow = c(2, 3), mar = c(0.5, 0.5, 2.5, 0.5))
for (i in seq_along(isl)) {
  gi <- local_laea(isl[i])
  bb <- st_bbox(gi)
  plot(gi, col = "grey25", border = NA,
       main = sprintf("%.0f km2, panel %.0f km wide", as.numeric(st_area(gi)) / 1e6,
                      (bb$xmax - bb$xmin) / 1000))
}
```

![](land_files/figure-html/panels-1.png)

``` r

par(op)
```

Natural Earth’s 10 m land is generalised for maps at about 1:10 million,
so the atolls and reef islands of Tonga’s Ha’apai group are missing or
reduced to single points. For island-scale outlines, use national survey
data or DEP shorelines as above.

## Land areas

Each island’s area depends on where it is measured. On the ellipsoid (sf
with `sf_use_s2(FALSE)`, which uses lwgeom) or in an equal-area
projection, it is the area on the ground. In EPSG:3832, it is larger by
the Mercator area factor, about 15 percent at Tonga’s latitude:

``` r

sf_use_s2(FALSE)
#> Spherical geometry (s2) switched off
geodesic <- as.numeric(st_area(st_transform(isl, "OGC:CRS84")))
sf_use_s2(TRUE)
#> Spherical geometry (s2) switched on
laea <- as.numeric(st_area(isl))
merc <- as.numeric(st_area(st_transform(isl, "EPSG:3832")))
round(data.frame(geodesic_km2 = geodesic / 1e6, laea_ratio = laea / geodesic,
                 epsg3832_ratio = merc / geodesic), 4)
#>   geodesic_km2 laea_ratio epsg3832_ratio
#> 1     257.3395          1         1.1490
#> 2     119.4372          1         1.1128
#> 3      78.7341          1         1.1522
#> 4      41.8302          1         1.1281
#> 5      41.1207          1         1.0773
#> 6      19.4130          1         1.1287
round(pac_mercator_area_scale(-21.1), 4)
#> [1] 1.1479
```

The [areas
article](https://hypertidy.github.io/pacgrid/articles/areas.md) goes
further, with pixel areas and equal-area hexagons.

## Data

- Copernicus GLO-30 DEM, ESA and Airbus, distributed by the Copernicus
  programme (`s3://copernicus-dem-30m`), free to use with attribution.
- Digital Earth Pacific coastlines 0.7.0, CC BY 4.0.
- Natural Earth 10 m land, public domain.
