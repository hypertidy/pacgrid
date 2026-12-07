# Areas, pixels and hexagons

Many questions about the Pacific come down to area: how much sea is in
an EEZ, how much reef or shallow water a country has, how many islands
lie in a given patch of ocean. This article measures areas from
polygons, from pixels and from a hexagon grid. Each gives the area on
the ground with no correction factor as long as the calculation runs on
an equal-area grid.

``` r

library(pacgrid)
library(sf)
library(gdalraster)
```

## Polygon areas

The EEZ polygons are read in longitude and latitude, joined at 180 in
the basin projection, and measured four ways: on the ellipsoid, in the
basin equal-area projection, in each region’s own equal-area projection,
and in EPSG:3832.

``` r

eez <- read_sf("/vsicurl/https://dep-public-staging.s3.us-west-2.amazonaws.com/aoi/country_boundary_eez.gpkg")
eez <- eez[eez$Pol_type == "200NM", ]
basin <- pac_crs("LAEA_BASIN")
eez_b <- aggregate(st_transform(eez["MRGID"], basin), list(MRGID = eez$MRGID), FUN = length)
r <- pac_regions("dep")
r <- r[r$region != "KIR", ]   # Kiribati as its three groups
r$mrgid1 <- as.integer(sub(";.*", "", r$mrgid))
eez_b <- merge(eez_b, r[c("region", "mrgid1", "lat", "crs_area")], by.x = "MRGID", by.y = "mrgid1")

suppressMessages(sf_use_s2(FALSE))   # ellipsoidal areas, with lwgeom
ellipsoid <- as.numeric(st_area(st_transform(eez_b, "EPSG:4326")))
suppressMessages(sf_use_s2(TRUE))
own <- mapply(function(g, crs) as.numeric(st_area(st_transform(st_sfc(g, crs = basin), crs))),
              st_geometry(eez_b), vapply(eez_b$crs_area, pac_crs, ""))
a <- data.frame(region = eez_b$region, lat = eez_b$lat,
                km2 = round(ellipsoid / 1e6),
                basin_laea = as.numeric(st_area(eez_b)) / ellipsoid,
                own_laea = own / ellipsoid,
                epsg3832 = as.numeric(st_area(st_transform(eez_b, "EPSG:3832"))) / ellipsoid)
a[order(a$lat), ] |> transform(basin_laea = round(basin_laea, 4), own_laea = round(own_laea, 4),
                               epsg3832 = round(epsg3832, 3))
#>     region   lat     km2 basin_laea own_laea epsg3832
#> 11     PCN -24.6  841542     1.0002   1.0000    1.210
#> 1      NCL -21.0 1197729     0.9999   0.9999    1.150
#> 18     TON -20.2  666459     1.0001   1.0000    1.139
#> 17     NIU -19.5  318197     1.0000   1.0000    1.126
#> 12     PYF -18.6 4775989     1.0001   0.9999    1.128
#> 9      FJI -17.9 1302872     0.9997   0.9998    1.110
#> 2      VUT -16.6  635989     1.0000   1.0000    1.090
#> 16     COK -14.9 1969135     0.9998   0.9999    1.081
#> 14     ASM -13.8  405862     1.0000   0.9999    1.062
#> 15     WSM -13.3  133338     1.0000   0.9999    1.056
#> 21     WLF -12.7  263054     0.9999   0.9999    1.052
#> 3      SLB -10.0 1633634     0.9997   0.9999    1.033
#> 19     TKL  -8.6  320853     0.9999   0.9999    1.023
#> 10     TUV  -7.8  752674     0.9999   0.9999    1.020
#> 8      PNG  -5.4 2861366     0.9999   0.9999    1.015
#> 13 KIR_LIN  -3.8 1641215     1.0003   0.9998    1.015
#> 20 KIR_PHX  -3.7  745264     1.0000   0.9999    1.005
#> 6      NRU  -0.6  308892     1.0004   0.9999    1.001
#> 22 KIR_GIL  -0.3 1053266     0.9997   0.9998    1.002
#> 4      PLW   6.4  615015     1.0004   0.9999    1.014
#> 5      FSM   6.8 3012255     0.9999   0.9999    1.017
#> 7      MHL  10.1 2003768     1.0000   0.9999    1.036
#> 23     GUM  12.9  208697     0.9999   0.9999    1.053
#> 24     MNP  18.2  763625     0.9998   1.0000    1.111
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
the answer is a count of pixels times the area of one:

``` r

gebco <- "/vsicurl/https://s3.us-west-2.amazonaws.com/us-west-2.opendata.source.coop/ausantarctic/gebco/GEBCO_2026.tif"
fji <- eez_b[eez_b$region == "FJI", ]

shelf_area <- function(grid, crs, weight = function(lat) rep(1, length(lat))) {
  z <- read_ds(new(GDALRaster, pac_warp(gebco, grid, resampling = "average")))
  ## cell centres, and which fall in the EEZ
  x <- grid$extent[1] + (seq_len(grid$dimension[1]) - 0.5) * grid$resolution[1]
  y <- grid$extent[4] - (seq_len(grid$dimension[2]) - 0.5) * grid$resolution[2]
  xy <- cbind(rep(x, grid$dimension[2]), rep(y, each = grid$dimension[1]))
  inside <- lengths(st_intersects(st_as_sf(as.data.frame(xy), coords = 1:2, crs = crs),
                                  st_transform(fji, crs))) > 0
  lat <- sf_project(crs, "OGC:CRS84", xy)[, 2]
  sel <- inside & z < 0 & z > -200
  c(pixels = sum(sel),
    km2 = sum(prod(grid$resolution) * weight(lat[sel])) / 1e6)
}
g_laea <- pac_grid("laea_fji", res = 2000)
shelf_area(g_laea, g_laea$wkt)
#> pixels    km2 
#>   8893  35572
```

On the DEP grid, EPSG:3832, the same count gives the wrong area: each 2
km cell at Fiji’s latitude covers about 3.6 km2 of ground, not 4.
Weighting each pixel by `1 / pac_mercator_area_scale(lat)` fixes it:

``` r

fb <- st_bbox(st_transform(fji, "EPSG:3832"))
g_merc <- pac_grid("dep_3832", res = 2000, extent = as.numeric(fb))
shelf_area(g_merc, "EPSG:3832")
#> pixels    km2 
#>   9695  38780
shelf_area(g_merc, "EPSG:3832", weight = function(lat) 1 / pac_mercator_area_scale(lat))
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
frame <- st_as_sfc(st_bbox(setNames(g$extent, c("xmin", "ymin", "xmax", "ymax")),
                           crs = st_crs(basin)))
hex <- st_make_grid(frame, cellsize = 300000, square = FALSE)
length(hex)
#> [1] 1653
suppressMessages(sf_use_s2(FALSE))
hex_area <- as.numeric(st_area(st_transform(hex, "EPSG:4326"))) / 1e6
suppressMessages(sf_use_s2(TRUE))
range(hex_area)   # km2 on the ellipsoid
#> [1] 77949.03 77951.31
```

For comparison, a similar number of hexagons sized in degrees over about
the same part of the ocean, from 120 E to 110 W and 50 S to 35 N. A
hexagon at 50 S covers about two thirds of the ground of one on the
equator:

``` r

deg <- st_make_grid(st_as_sfc(st_bbox(c(xmin = 120, ymin = -50, xmax = 250, ymax = 35)),
                              crs = "OGC:CRS84"),
                    cellsize = 2.7, square = FALSE)
length(deg)
#> [1] 1881
suppressMessages(sf_use_s2(FALSE))
deg_area <- as.numeric(st_area(st_set_crs(deg, "EPSG:4326"))) / 1e6
suppressMessages(sf_use_s2(TRUE))
range(deg_area)
#> [1] 50342.35 77702.11
```

Islands from Natural Earth, counted per equal-area hexagon. Read in two
boxes either side of 180, and project once:

``` r

ne <- function(layer) {
  sprintf("/vsicurl/https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_%s.geojson", layer)
}
boxes <- c("POLYGON ((120 -55, 180 -55, 180 45, 120 45, 120 -55))",
           "POLYGON ((-180 -55, -100 -55, -100 45, -180 45, -180 -55))")
land <- do.call(rbind, lapply(c("land", "minor_islands"), function(layer)
  do.call(rbind, lapply(boxes, function(b) read_sf(ne(layer), wkt_filter = b)["geometry"]))))
isl <- st_cast(st_union(st_make_valid(st_transform(land, basin))), "POLYGON")
isl <- isl[as.numeric(st_area(isl)) < 1e10]   # islands smaller than 10,000 km2
cen <- st_centroid(isl)
n <- lengths(st_intersects(hex, cen))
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
par(mar = rep(0, 4))
plot(hex, col = cols[cls], border = "grey85", lwd = 0.3)
plot(st_intersection(st_make_valid(st_transform(land, basin)), frame) |> st_geometry(),
     col = "grey40", border = NA, add = TRUE)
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
