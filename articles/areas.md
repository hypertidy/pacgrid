# Areas, pixels and hexagons

Many questions about the Pacific come down to area: how much sea is in
an EEZ, how much reef or shallow water a country has, how many islands
lie in a given patch of ocean. This article measures areas from
polygons, from pixels and from a hexagon grid. Each gives the area on
the ground with no correction factor as long as the calculation runs on
an equal-area grid.

``` r

library(pacgrid)
library(gdalraster)
library(wk)
```

Vector data are read with gdalraster’s `GDALVector` and handled as
well-known binary (WKB) with wk and gdalraster’s `g_*()` functions. Two
things in this article come from elsewhere. Ellipsoidal areas come from
lwgeom, because
[`gdalraster::g_geodesic_area()`](https://firelab.github.io/gdalraster/reference/g_measures.html)
needs GDAL 3.9 and these articles were built with GDAL 3.8. The hexagon
grid and the count of islands in each hexagon use sf, whose
`st_make_grid()` and indexed `st_intersects()` are the most direct tools
for those two jobs.

``` r

geod_area <- function(x) {
  as.numeric(lwgeom::st_geod_area(sf::st_as_sfc(wkb(x, crs = "OGC:CRS84"))))
}
```

## Polygon areas

The EEZ polygons are read in longitude and latitude, joined at 180 in
the basin projection, and measured four ways: on the ellipsoid, in the
basin equal-area projection, in each region’s own equal-area projection,
and in EPSG:3832. The ellipsoidal area is taken from the pieces as
stored, and summed.

``` r

eez_dsn <- "/vsicurl/https://dep-public-staging.s3.us-west-2.amazonaws.com/aoi/country_boundary_eez.gpkg"
lyr <- new(GDALVector, eez_dsn)
lyr$setAttributeFilter("Pol_type = '200NM'")
eez <- lyr$fetch(-1)
lyr$close()

basin <- pac_crs("LAEA_BASIN")
union_by <- function(x, by) {
  lapply(split(x, by), function(x) g_unary_union(unclass(as_wkb(wk_collection(wkb(x)))))[[1]])
}
eez_b <- union_by(g_transform(eez$geom, "OGC:CRS84", basin), eez$MRGID)
ellipsoid <- tapply(geod_area(eez$geom), eez$MRGID, sum)
#> Linking to GEOS 3.14.1, GDAL 3.12.2, PROJ 9.7.1; sf_use_s2() is TRUE

r <- pac_regions("dep")
r <- r[r$region != "KIR", ]   # Kiribati as its three groups
r$mrgid1 <- sub(";.*", "", r$mrgid)
r <- r[r$mrgid1 %in% names(eez_b), ]
geom <- unname(eez_b[r$mrgid1])
ell <- as.numeric(ellipsoid[r$mrgid1])

own <- mapply(function(x, crs) g_area(g_transform(x, basin, pac_crs(crs))), geom, r$crs_area,
              USE.NAMES = FALSE)
a <- data.frame(region = r$region, lat = r$lat,
                km2 = round(ell / 1e6),
                basin_laea = g_area(geom) / ell,
                own_laea = own / ell,
                epsg3832 = g_area(g_transform(geom, basin, "EPSG:3832")) / ell)
a[order(a$lat), ] |> transform(basin_laea = round(basin_laea, 4), own_laea = round(own_laea, 4),
                               epsg3832 = round(epsg3832, 3))
#>     region   lat     km2 basin_laea own_laea epsg3832
#> 14     PCN -24.6  841542     1.0002   1.0000    1.210
#> 11     NCL -21.0 1197729     0.9999   0.9999    1.150
#> 20     TON -20.2  666459     1.0001   1.0000    1.139
#> 12     NIU -19.5  318197     1.0000   1.0000    1.126
#> 17     PYF -18.6 4775989     1.0001   0.9999    1.128
#> 3      FJI -17.9 1302872     0.9997   0.9998    1.110
#> 22     VUT -16.6  635989     1.0000   1.0000    1.090
#> 2      COK -14.9 1969135     0.9998   0.9999    1.081
#> 1      ASM -13.8  405862     1.0000   0.9999    1.062
#> 24     WSM -13.3  133338     1.0000   0.9999    1.056
#> 23     WLF -12.7  263054     0.9999   0.9999    1.052
#> 18     SLB -10.0 1633634     0.9997   0.9999    1.033
#> 19     TKL  -8.6  320853     0.9999   0.9999    1.023
#> 21     TUV  -7.8  752674     0.9999   0.9999    1.020
#> 16     PNG  -5.4 2861366     0.9999   0.9999    1.015
#> 8  KIR_LIN  -3.8 1641215     1.0003   0.9998    1.015
#> 7  KIR_PHX  -3.7  745264     1.0000   0.9999    1.005
#> 13     NRU  -0.6  308892     1.0004   0.9999    1.001
#> 6  KIR_GIL  -0.3 1053266     0.9997   0.9998    1.002
#> 15     PLW   6.4  615015     1.0004   0.9999    1.014
#> 4      FSM   6.8 3012255     0.9999   0.9999    1.017
#> 9      MHL  10.1 2003768     1.0000   0.9999    1.036
#> 5      GUM  12.9  208697     0.9999   0.9999    1.053
#> 10     MNP  18.2  763625     0.9998   1.0000    1.111
```

Both equal-area columns agree with the ellipsoid to a few parts in ten
thousand. The small residue is the straight edges between polygon
vertices, which become slightly different curves on the ground in each
projection. EPSG:3832 overstates every EEZ by a factor that grows with
distance from the equator, from almost nothing at Nauru to 1.21 at
Pitcairn. The factor is
[`pac_mercator_area_scale()`](https://hypertidy.github.io/pacgrid/reference/pac_mercator_area_scale.md)
at each latitude.

## Pixel areas

Pixels are the same story. How much of Fiji’s EEZ is shallower than 200
m? On Fiji’s equal-area grid every pixel covers the same ground area, so
the answer is a count of pixels times the area of one.

Which pixels are in the EEZ is a question for GDAL’s rasterizer: burn
the EEZ, read straight from the source file, into an in-memory raster on
the target grid. GDAL projects the polygon pieces to the grid as it
burns them, so the pieces either side of 180 fill one mask.

``` r

gebco <- "/vsicurl/https://s3.us-west-2.amazonaws.com/us-west-2.opendata.source.coop/ausantarctic/gebco/GEBCO_2026.tif"
fji <- r$mrgid1[r$region == "FJI"]

in_eez <- function(grid, mrgid) {
  ds <- create("MEM", "", grid$dimension[1], grid$dimension[2], 1, "Byte", return_obj = TRUE)
  on.exit(ds$close())
  ds$setGeoTransform(c(grid$extent[1], grid$resolution[1], 0,
                       grid$extent[4], 0, -grid$resolution[2]))
  ds$setProjection(grid$wkt)
  rasterize(eez_dsn, ds, where = sprintf("MRGID = %s AND Pol_type = '200NM'", mrgid),
            burn_value = 1, quiet = TRUE)
  read_ds(ds) == 1
}

shelf_area <- function(grid, weight = function(lat) rep(1, length(lat))) {
  z <- read_ds(new(GDALRaster, pac_warp(gebco, grid, resampling = "average")))
  inside <- in_eez(grid, fji)
  ## latitude of each cell centre, in the same row-major order as the pixels
  x <- grid$extent[1] + (seq_len(grid$dimension[1]) - 0.5) * grid$resolution[1]
  y <- grid$extent[4] - (seq_len(grid$dimension[2]) - 0.5) * grid$resolution[2]
  xy <- cbind(rep(x, grid$dimension[2]), rep(y, each = grid$dimension[1]))
  lat <- transform_xy(xy, grid$wkt, "OGC:CRS84")[, 2]
  sel <- inside & z < 0 & z > -200
  c(pixels = sum(sel),
    km2 = sum(prod(grid$resolution) * weight(lat[sel])) / 1e6)
}
g_laea <- pac_grid("laea_fji", res = 2000)
shelf_area(g_laea)
#> pixels    km2 
#>   8893  35572
```

On the DEP grid, EPSG:3832, the same count gives the wrong area: each 2
km cell at Fiji’s latitude covers about 3.6 km2 of ground, not 4.
Weighting each pixel by `1 / pac_mercator_area_scale(lat)` fixes it:

``` r

fb <- wk_bbox(wkb(g_transform(eez_b[fji], basin, "EPSG:3832")))
g_merc <- pac_grid("dep_3832", res = 2000, extent = unlist(unclass(fb)))
shelf_area(g_merc)
#> pixels    km2 
#>   9695  38780
shelf_area(g_merc, weight = function(lat) 1 / pac_mercator_area_scale(lat))
#>   pixels      km2 
#>  9695.00 35390.42
```

The weighted Mercator total and the equal-area total agree closely. The
small difference is in how the two grids’ cells fall along the 200 m
contour and the EEZ boundary. The equal-area grid needs no weight at
all, and that is the practical argument for it: a sum of pixels is an
area, for any product, without having to remember a correction.

## Equal-area hexagons

A hexagon grid is a common way to summarise scattered features such as
islands, reefs or observations, because every cell has the same shape
and the same number of neighbours. It only gives a fair comparison if
every cell also has the same area. Hexagons built in the basin
equal-area projection do:

``` r

g <- pac_grid("laea_oceania")
frame <- bbox_to_wkt(g$extent)
hex <- sf::st_make_grid(sf::st_as_sfc(frame, crs = basin), cellsize = 300000, square = FALSE)
length(hex)
#> [1] 1653
hex_area <- geod_area(g_transform(unclass(as_wkb(hex)), basin, "OGC:CRS84")) / 1e6
range(hex_area)   # km2 on the ellipsoid
#> [1] 77937.04 77951.31
```

For comparison, a similar number of hexagons sized in degrees over about
the same part of the ocean, from 120 E to 110 W and 50 S to 35 N. A
hexagon at 50 S covers about two thirds of the ground of one on the
equator:

``` r

deg <- sf::st_make_grid(sf::st_as_sfc(bbox_to_wkt(c(120, -50, 250, 35)), crs = "OGC:CRS84"),
                        cellsize = 2.7, square = FALSE)
length(deg)
#> [1] 1881
deg_area <- geod_area(unclass(as_wkb(deg))) / 1e6
range(deg_area)
#> [1] 50342.35 77702.11
```

Islands from Natural Earth, counted per equal-area hexagon. Read with a
spatial filter in two parts either side of 180, and project once:

``` r

ne <- function(layer) {
  sprintf("/vsicurl/https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_%s.geojson", layer)
}
filter <- "MULTIPOLYGON (((120 -55, 180 -55, 180 45, 120 45, 120 -55)),
                         ((-180 -55, -100 -55, -100 45, -180 45, -180 -55)))"
read_geom <- function(dsn, filter) {
  lyr <- new(GDALVector, dsn)
  on.exit(lyr$close())
  lyr$setSpatialFilter(filter)
  lyr$fetch(-1)$geom
}
land <- c(read_geom(ne("land"), filter), read_geom(ne("minor_islands"), filter))
land_b <- g_make_valid(g_transform(land, "OGC:CRS84", basin))
## union everything, then split the result into single polygons
isl <- g_unary_union(unclass(as_wkb(wk_collection(wkb(land_b)))))
isl <- unclass(as_wkb(wk_flatten(wkb(isl))))
isl <- isl[g_area(isl) < 1e10]   # islands smaller than 10,000 km2
cen <- g_centroid(isl)
n <- lengths(sf::st_intersects(hex, sf::st_as_sfc(xy(cen[, 1], cen[, 2], crs = basin))))
sum(n)
#> [1] 1154
table(cut(n, c(-1, 0, 1, 5, 20, Inf), labels = c("0", "1", "2-5", "6-20", ">20")))
#> 
#>    0    1  2-5 6-20  >20 
#> 1383   87  115   65    3
```

``` r

cols <- c("aliceblue", hcl.colors(4, "YlOrRd", rev = TRUE))
cls <- cut(n, c(-1, 0, 1, 5, 20, Inf))
land_f <- g_intersection(land_b, rep(frame, length(land_b)))
par(mar = rep(0, 4), bty = "n", xaxt = "n", yaxt = "n")
plot(as_wkb(hex), col = cols[cls], border = "grey85", lwd = 0.3)
plot(wkb(land_f[!g_is_empty(land_f)]), col = "grey40", border = NA, add = TRUE)
legend("bottomright", c("no islands", "1", "2 to 5", "6 to 20", "more than 20"),
       fill = cols, bty = "n", cex = 0.8, title = "islands per hexagon")
```

![](areas_files/figure-html/hex-map-1.png)

Every hexagon covers 77,949 km2, so the colours compare like with like,
from the Carolines to the Tuamotus.

## Summary

- Measure areas on the ellipsoid, or in an equal-area projection centred
  on the data: the basin projection for the whole region, a region’s own
  for one EEZ.
- Sum pixels on an equal-area grid, or weight Mercator pixels by
  `1 / pac_mercator_area_scale(lat)`.
- Build tile and hexagon summaries in the basin equal-area projection.

## Data

Marine Regions EEZ v12 (CC BY 4.0) as staged by Digital Earth Pacific,
GEBCO 2026, Natural Earth 10 m land and minor islands.
