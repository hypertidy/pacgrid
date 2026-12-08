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
library(gdalraster)
library(wk)
library(ximage)
library(reproj)
```

## A grid for the island

The grid is the Fiji conformal projection, `PACGRID:STERE_FJI`, at 30 m,
cropped to a box around Taveuni. Write the box in longitude and latitude
however is convenient (here with longitudes past 180), and project it
with
[`reproj::reproj_extent()`](https://hypertidy.github.io/reproj/reference/reproj_extent.html).
That samples points along every edge of the box, not only its corners,
so the projected extent covers the whole box. reproj writes extents as
`c(xmin, xmax, ymin, ymax)`, and pacgrid as `c(xmin, ymin, xmax, ymax)`,
so reorder before
[`pac_grid()`](https://hypertidy.github.io/pacgrid/reference/pac_grid.md)
snaps the extent to the grid’s cells:

``` r

ext <- reproj_extent(c(179.80, 180.15, -17.10, -16.65), pac_crs("STERE_FJI"),
                     source = "OGC:CRS84")
ext
#> [1]  31884.98  69252.23  66194.64 116020.58
g <- pac_grid("stere_fji", res = 30, extent = ext[c(1, 3, 2, 4)])
g$extent
#> [1]  31870  66190  69280 116050
g$dimension
#> [1] 1247 1662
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
are read. gdalraster’s `GDALVector` sets the filter rectangle on the
layer, then fetches the features as a data frame with the geometry as
well-known binary:

``` r

spat <- reproj_extent(g$extent[c(1, 3, 2, 4)], "EPSG:3832", source = g$wkt)
coast <- "/vsicurl/https://dep-public-data.s3.us-west-2.amazonaws.com/dep_ls_coastlines/dep_ls_coastlines_0-7-0-55.gpkg"
lyr <- new(GDALVector, coast, "shorelines_annual")
srs_coast <- lyr$getSpatialRef()
lyr$setSpatialFilterRect(spat[c(1, 3, 2, 4)])
shore <- lyr$fetch(-1)
lyr$close()
srs_find_epsg(srs_coast)
#> [1] "EPSG:3832"
table(shore$year)
#> 
#> 1999 2000 2001 2002 2003 2004 2005 2006 2007 2008 2009 2010 2011 2012 2013 2014 
#>    6   10   12   12   12   11   11   11   12   13   11   12   11   11   11   15 
#> 2015 2016 2017 2018 2019 2020 2021 2022 2023 
#>   15   13   16   17   17   17   17   12   16
shore <- g_transform(shore$geom[shore$year == max(shore$year)], srs_coast, g$wkt)
```

``` r

z[z <= 0] <- NA   # the DEM is 0 over the sea
par(mar = rep(0, 4), bg = "aliceblue")
ximage(z, col = hcl.colors(96, "Terrain 2"), asp = 1, axes = FALSE)
plot(wkb(shore), col = "firebrick", lwd = 0.8, add = TRUE)
meridian <- transform_xy(cbind(180, seq(-17.2, -16.5, by = 0.01)), "OGC:CRS84", g$wkt)
lines(meridian, lty = 2, col = "grey30")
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
bb <- c(-176.5, -22.5, -173.5, -15.5)
lyr <- new(GDALVector, ne)
lyr$setSpatialFilterRect(bb)
ton <- lyr$fetch(-1)$geom
lyr$close()
## the filter returns whole features, which can be large multipolygons, so
## clip them to the box as well
ton <- g_intersection(ton, rep(bbox_to_wkt(bb), length(ton)))
laea_ton <- pac_crs("LAEA_TON")
ton <- g_make_valid(g_transform(ton[!g_is_empty(ton)], "OGC:CRS84", laea_ton))
## union everything, then split the result into single polygons
isl <- g_unary_union(unclass(as_wkb(wk_collection(wkb(ton)))))
isl <- unclass(as_wkb(wk_flatten(wkb(isl))))
isl <- isl[order(-g_area(isl))][1:6]
round(g_area(isl) / 1e6, 1)   # km2
#> [1] 257.3 119.4  78.7  41.8  41.1  19.4
```

``` r

local_laea <- function(x, crs) {
  cc <- transform_xy(g_centroid(x), crs, "OGC:CRS84")
  g_transform(x, crs, sprintf("+proj=laea +lat_0=%.3f +lon_0=%.3f +datum=WGS84 +units=m +no_defs",
                              cc[2], cc[1]))
}
op <- par(mfrow = c(2, 3), mar = c(0.5, 0.5, 2.5, 0.5), bty = "n", xaxt = "n", yaxt = "n")
for (i in seq_along(isl)) {
  gi <- local_laea(isl[i], laea_ton)
  bb <- unclass(wk_bbox(wkb(gi)))
  plot(wkb(gi), col = "grey25", border = NA)
  title(sprintf("%.0f km2, panel %.0f km wide", g_area(gi) / 1e6,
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

Each island’s area depends on where it is measured. On the ellipsoid or
in an equal-area projection, it is the area on the ground. In EPSG:3832,
it is larger by the Mercator area factor, about 15 percent at Tonga’s
latitude.
[`gdalraster::g_geodesic_area()`](https://firelab.github.io/gdalraster/reference/g_measures.html)
gives the ellipsoidal area with GDAL 3.9 or later; these articles were
built with GDAL 3.8, so here it comes from lwgeom, through sf:

``` r

ll <- wkb(g_transform(isl, laea_ton, "OGC:CRS84"), crs = "OGC:CRS84")
geodesic <- as.numeric(lwgeom::st_geod_area(sf::st_as_sfc(ll)))
#> Linking to GEOS 3.14.1, GDAL 3.12.2, PROJ 9.7.1; sf_use_s2() is TRUE
laea <- g_area(isl)
merc <- g_area(g_transform(isl, laea_ton, "EPSG:3832"))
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
