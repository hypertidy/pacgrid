# Digital Earth Pacific

Digital Earth Pacific (DEP) publishes analysis-ready satellite products
for its member countries and territories: annual Sentinel-2 and Landsat
composites, water, mangroves, coastlines and more. They are stored as
cloud-optimised GeoTIFFs on a single grid, EPSG:3832, cut into 96 km
tiles. This article finds tiles for an area, reads their metadata,
mosaics them across 180, puts them on a pacgrid grid, and goes the other
way, putting another source onto a DEP tile so that the two can be
joined pixel for pixel.

``` r

library(pacgrid)
library(gdalraster)
library(ximage)
library(reproj)
```

## The DEP grid

EPSG:3832 is a Mercator projection with its central meridian at 150 E.
It is continuous across 180, which makes it a good storage grid for the
whole region. Its tile layout, from the DEP tools, is part of pacgrid as
the `dep_3832` grid:

``` r

g <- pac_grid("dep_3832")
g$crs
#> [1] "EPSG:3832"
g$extent
#> [1] -2136000 -3232000  9576000  2336000
g$resolution
#> [1] 30 30
```

[`pac_tiles()`](https://hypertidy.github.io/pacgrid/reference/pac_tiles.md)
lists the tiles that cover a box in longitude and latitude, without
PROJ. Here is the box around Taveuni and eastern Vanua Levu in Fiji,
which crosses 180:

``` r

tiles <- pac_tiles(c(179.3, -17.2, -179.7, -16.1))
tiles
#>   column row    xmin     ymin    xmax     ymax
#> 1     65  21 3240000 -1984000 3336000 -1888000
#> 2     66  21 3336000 -1984000 3432000 -1888000
#> 3     65  22 3240000 -1888000 3336000 -1792000
#> 4     66  22 3336000 -1888000 3432000 -1792000
pac_tile_lonlat(tiles)
#>   column row     west     south      east     north
#> 1     65  21 179.1054 -17.65281  179.9678 -16.82411
#> 2     66  21 179.9678 -17.65281 -179.1698 -16.82411
#> 3     65  22 179.1054 -16.82411  179.9678 -15.99173
#> 4     66  22 179.9678 -16.82411 -179.1698 -15.99173
```

The tiles’ longitude and latitude bounds are given in -180..180, so the
eastern column has `west > east`. In EPSG:3832 the same tiles are four
adjacent squares.

The published tile index agrees. It is a GeoPackage (and GeoParquet) in
the DEP bucket:

``` r

lyr <- new(GDALVector, "/vsicurl/https://dep-public-data.s3.us-west-2.amazonaws.com/ancillary/grids/dep_grid.gpkg")
lyr$returnGeomAs <- "NONE"   # the attributes are enough here
idx <- lyr$fetch(-1)
lyr$close()
idx[c("x", "y")] <- lapply(idx[c("x", "y")], as.integer)   # stored as 64-bit integers
nrow(idx)
#> [1] 531
names(idx)
#> [1] "FID"  "id"   "x"    "y"    "bbox"
m <- merge(tiles, idx, by.x = c("column", "row"), by.y = c("x", "y"))
nrow(m) == nrow(tiles)
#> [1] TRUE
```

## Item metadata

Every tile of every product has a STAC item next to its files. The
item’s geometry and bounding box are in longitude and latitude, so for a
tile that crosses 180 they are split and the box covers the whole globe.
Its projection fields are in EPSG:3832 and describe the tile exactly:

``` r

key <- function(product, version, column, row, year) {
  sprintf("%s/%s/%03d/%03d/%d/%s_%03d_%03d_%d", product, version, column, row, year,
          product, column, row, year)
}
base <- "https://dep-public-data.s3.us-west-2.amazonaws.com"
k <- key("dep_s2_geomad", "0-3-3", 66, 21, 2023)
item <- jsonlite::fromJSON(sprintf("%s/%s.stac-item.json", base, k))
item$bbox
#> [1] -180.00000  -17.65281  180.00000  -16.82411
item$properties[c("proj:epsg", "proj:shape")]
#> $`proj:epsg`
#> NULL
#> 
#> $`proj:shape`
#> [1] 9600 9600
unlist(item$properties[["proj:transform"]])[c(1, 3, 6)]
#> [1]       10  3336000 -1888000
names(item$assets)
#>  [1] "smad"     "green"    "count"    "rededge2" "bcmad"    "rededge3"
#>  [7] "blue"     "nir"      "nir09"    "swir22"   "emad"     "coastal" 
#> [13] "swir16"   "nir08"    "red"      "rededge1"
```

This is why a lon/lat bounding box is the wrong thing to search or
mosaic on in the Pacific, and why tools that read `proj:transform`
mosaic DEP tiles across 180 without a seam. With hypertidy/sds,
`stacit()` gives a GDAL `STACIT:` source for a STAC search against the
DEP catalogue. The DEP STAC API could not be reached from the machine
that built these articles, so the steps below build the same mosaic from
the file layout directly.

## A mosaic across 180

Every DEP product in a tile uses the same grid, so a VRT of the four
tiles is a seamless mosaic in EPSG:3832 with no reprojection:

``` r

band_files <- function(band, year = 2023) {
  sprintf("/vsicurl/%s/%s_%s.tif", base,
          key("dep_s2_geomad", "0-3-3", tiles$column, tiles$row, year), band)
}
rgb <- sapply(c("red", "green", "blue"), function(b) {
  f <- tempfile(fileext = ".vrt")
  buildVRT(f, band_files(b), quiet = TRUE)
  f
})
ds <- new(GDALRaster, rgb[1])
ds$bbox()
#> [1]  3240000 -1984000  3432000 -1792000
ds$res()
#> [1] 10 10
ds$dim()
#> [1] 19200 19200     1
ds$close()
```

The mosaic is 19,200 pixels square at 10 m. To put it on Taveuni’s
conformal grid at 30 m, warp each band with `average`. The target is
coarser than the source, and GDAL reads the tiles’ overviews:

``` r

## reproj extents are c(xmin, xmax, ymin, ymax); pac_grid() wants c(xmin, ymin, xmax, ymax)
ext <- reproj_extent(c(179.80, 180.15, -17.10, -16.65), pac_crs("STERE_FJI"), source = "OGC:CRS84")
gt <- pac_grid("stere_fji", res = 30, extent = ext[c(1, 3, 2, 4)])
img <- sapply(rgb, function(f) read_ds(new(GDALRaster, pac_warp(f, gt, resampling = "average"))))
dim(img)
#> [1] 2072514       3
```

``` r

## one linear stretch for all three bands, between the 1st and 99th percentiles
q <- quantile(img, c(0.01, 0.99), na.rm = TRUE)
q
#>   1%  99% 
#> 1208 2006
arr <- array(pmin(pmax((img - q[1]) / (q[2] - q[1]), 0), 1),
             c(gt$dimension[1], gt$dimension[2], 3))
arr <- aperm(arr, c(2, 1, 3))   # rows, columns, bands
par(mar = rep(0, 4))
ximage(arr, asp = 1, axes = FALSE)
```

![](digital-earth-pacific_files/figure-html/taveuni-plot-1.png)

The 2023 Sentinel-2 geometric median for Taveuni, with Qamea and Laucala
to the north east and the coast of Vanua Levu to the north west. The 180
degree meridian runs down the middle of Taveuni.

## From pacgrid to DEP: joining on the DEP grid

To join another source with a DEP product, put the other source onto the
DEP tile grid. `pac_grid("dep_3832", extent = )` snaps a tile’s extent
to DEP’s cells, so every pixel lines up. Here GEBCO depth goes onto tile
(66, 21) at 120 m, a twelfth of the 10 m resolution:

``` r

tile <- tiles[tiles$column == 66 & tiles$row == 21, ]
gd <- pac_grid("dep_3832", res = 120, extent = unname(unlist(tile[c("xmin", "ymin", "xmax", "ymax")])))
gd$extent
#> [1]  3336000 -1984000  3432000 -1888000
gd$dimension
#> [1] 800 800
gebco <- "/vsicurl/https://s3.us-west-2.amazonaws.com/us-west-2.opendata.source.coop/ausantarctic/gebco/GEBCO_2026.tif"
depth <- read_ds(new(GDALRaster, pac_warp(gebco, gd, resampling = "average")))
red <- read_ds(new(GDALRaster, pac_warp(band_files("red")[tiles$column == 66 & tiles$row == 21],
                                        gd, resampling = "average")))
length(depth) == length(red)
#> [1] TRUE
## shallow water (0 to 30 m deep) by GEBCO, as a fraction of the tile
mean(depth < 0 & depth > -30)
#> [1] 0.02560469
```

Both arrays now share the same 800 x 800 cells, so any per-pixel
comparison is a plain vector operation. The same
[`pac_grid()`](https://hypertidy.github.io/pacgrid/reference/pac_grid.md)
call at 10 m would line up with DEP’s own pixels.

## Areas on the DEP grid

EPSG:3832 cells are equal in metres on the map but not on the ground: a
10 m DEP pixel at Taveuni covers 91.6 m2 of ground, not 100. To report
areas from DEP pixels, either weight each pixel by
`1 / pac_mercator_area_scale(lat)` or warp to an equal-area grid first.
The [areas
article](https://hypertidy.github.io/pacgrid/articles/areas.md) shows
both.

## Data

Digital Earth Pacific, Sentinel-2 GeoMAD 0.3.3 and tile grid, CC BY 4.0,
<https://digitalearthpacific.org>. GEBCO Compilation Group (2026) GEBCO
2026 Grid.
