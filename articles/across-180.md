# Working across 180

Fiji, Kiribati, Tuvalu, Wallis and Futuna, and the Aleutians all lie
across the 180 degree meridian, and so does almost any map of the
central Pacific. Longitude jumps from 180 to -180 there, but nothing
else does: the islands, the sea floor and the weather are continuous
across it. This article shows what happens to vectors, rasters, bounding
boxes and plot axes at 180, and the one move that avoids the problem in
each case, which is to project to a CRS centred on the data.

``` r

library(pacgrid)
library(gdalraster)
library(wk)
library(ximage)
```

## Vectors

The Marine Regions EEZs are stored in longitude and latitude from -180
to 180, so an EEZ that crosses 180 is stored as pieces on either side.
Here is Fiji’s EEZ, read with gdalraster’s `GDALVector` and an attribute
filter. The geometry comes back as well-known binary (WKB), which wk and
gdalraster’s `g_*()` functions work with directly:

``` r

eez_dsn <- "/vsicurl/https://dep-public-staging.s3.us-west-2.amazonaws.com/aoi/country_boundary_eez.gpkg"
lyr <- new(GDALVector, eez_dsn)
lyr$setAttributeFilter("ISO_Ter1 = 'FJI' AND Pol_type = '200NM'")
fji <- lyr$fetch(-1)
ll <- lyr$getSpatialRef()
lyr$close()
wk_bbox(wkb(fji$geom))
#> <wk_rct[1]>
#> [1] [-180 -25.09556 180 -9.783335]
wk_meta(wkb(fji$geom))$size   # polygon parts
#> [1] 2
```

The bounding box runs from -180 to 180: it describes the whole globe. A
centroid taken in longitude and latitude falls between the pieces, far
from Fiji:

``` r

g_centroid(fji$geom)
#>             x         y
#> [1,] 95.92386 -17.98536
```

Projected to Fiji’s own equal-area projection, the same polygons sit
side by side, and a union joins them into one:

``` r

laea_fji <- pac_crs("LAEA_FJI")
fji_u <- g_unary_union(g_make_valid(g_transform(fji$geom, ll, laea_fji)))
wk_bbox(wkb(fji_u))
#> <wk_rct[1]>
#> [1] [-516280.2 -799159.7 640306.7 895329.5]
wk_meta(wkb(fji_u))$size
#> [1] 1
transform_xy(g_centroid(fji_u), laea_fji, "OGC:CRS84")
#>          [,1]      [,2]
#> [1,] 177.6586 -17.93158
```

``` r

op <- par(mfrow = c(1, 2), mar = c(2, 2, 2, 1))
plot(wkb(fji$geom), col = "lightsteelblue", main = "longitude and latitude")
plot(wkb(fji_u), col = "lightsteelblue", main = "PACGRID:LAEA_FJI (m)")
```

![](across-180_files/figure-html/fiji-plot-1.png)

``` r

par(op)
```

This is the whole recipe for vectors:
[`g_transform()`](https://firelab.github.io/gdalraster/reference/g_transform.html)
to a projection centred on the data. It works for any source CRS. Files
stored in EPSG:3832 or in UTM zone 60 S are continuous across 180
already, so they project directly. Files stored in -180..180 or in
0..360 longitude give the same result after projection, because PROJ
treats a longitude of 182 and one of -178 as the same meridian.

``` r

p <- rbind(c(182, -17), c(-178, -17))
transform_xy(p, "OGC:CRS84", laea_fji)
#>          [,1]     [,2]
#> [1,] 457762.3 94420.18
#> [2,] 457762.3 94420.18
```

## Rasters

GEBCO is a global grid in longitude and latitude from -180 to 180. A
warp to a projected grid centred on Fiji reads both sides of 180 in one
pass, because GDAL works from the target grid back to the source.
[`pac_warp()`](https://hypertidy.github.io/pacgrid/reference/pac_warp_args.md)
writes the warp as a VRT, a short text file that describes the warp.
Only the pixels that a read requests are fetched.

``` r

gebco <- "/vsicurl/https://s3.us-west-2.amazonaws.com/us-west-2.opendata.source.coop/ausantarctic/gebco/GEBCO_2026.tif"
fji_grid <- pac_grid("stere_fji", res = 2000)
fji_grid$dimension
#> [1] 580 855
dsn <- pac_warp(gebco, fji_grid, resampling = "average")
ds <- new(GDALRaster, dsn)
z <- read_ds(ds)
ds$close()
range(z)
#> [1] -7087  1087
```

``` r

par(mar = rep(0, 4), bty = "n", xaxt = "n", yaxt = "n")
ximage(z, col = hcl.colors(64, "Blues 3", rev = FALSE), asp = 1, axes = FALSE)
fji_s <- g_transform(fji_u, laea_fji, pac_crs("STERE_FJI"))
plot(wkb(fji_s), border = "white", add = TRUE)
```

![](across-180_files/figure-html/gebco-plot-1.png)

There is no seam in the image. To check that with numbers, warp onto the
lon/lat basin grid, whose CRS has `+lon_wrap=180`. Its longitudes run
past 180, and GDAL fills them from the -180..-175 part of the source.
Then compare the step between the two columns that meet at 180 with the
steps between all other neighbouring columns:

``` r

g <- pac_grid("lonlat_basin", res = 0.05, extent = c(175, -20, 185, -15))
g$extent
#> [1] 175 -20 185 -15
read_grid <- function(dsn, g) {
  ds <- new(GDALRaster, dsn)
  on.exit(ds$close())
  matrix(read_ds(ds), ncol = g$dimension[1], byrow = TRUE)
}
col_steps <- function(m) {
  steps <- abs(m[, -1] - m[, -ncol(m)])
  at180 <- (180 - g$extent[1]) / g$resolution[1]   # columns at180 and at180 + 1 meet at 180
  c(at_180 = median(steps[, at180]), elsewhere = median(steps[, -at180]))
}
m <- read_grid(pac_warp(gebco, g, resampling = "average"), g)
anyNA(m)
#> [1] FALSE
col_steps(m)
#>    at_180 elsewhere 
#>     100.5      96.0
```

The step across 180 is the same size as any other step between
neighbouring columns.

### Resampling and overviews

The strictest check is to warp the two halves separately, 175 to 180 and
-180 to -175, each without crossing anything, and compare them with the
single warp across 180:

``` r

halves <- function(resampling) {
  west <- pac_grid("lonlat_basin", res = 0.05, extent = c(175, -20, 180, -15))
  east <- pac_grid("lonlat_basin", res = 0.05, extent = c(180, -20, 185, -15))
  cbind(read_grid(pac_warp(gebco, west, resampling = resampling), west),
        read_grid(pac_warp(gebco, east, resampling = resampling), east))
}
sapply(c("near", "average", "bilinear"), function(r) {
  median(abs(read_grid(pac_warp(gebco, g, resampling = r), g) - halves(r)))
})
#>     near  average bilinear 
#>        0        0      227
```

With `near` and `average` the two results are identical. With `bilinear`
they are not. GEBCO, like most cloud-optimised GeoTIFFs, has overviews,
which are reduced-resolution copies that GDAL reads when the target grid
is coarser than the source. With GDAL 3.8.4, the version these articles
were run with, a warp whose target crosses 180 sees a source window as
wide as the whole source, and for interpolating methods it then chooses
a different overview than it would for the same area on one side. So
when the target is coarser than the source, use `average` (or another
method that summarises, such as `med`). When the target is about as fine
as the source or finer, name the overview yourself, for example
`options = c("-ovr", "NONE")`.

The same warp is available as plain `gdalwarp` arguments, for the
command line, Python’s `gdal.Warp()` or any other GDAL binding:

``` r

a <- pac_warp_args(g)
a[-2]   # the second element is the full lon/lat CRS definition
#>  [1] "-t_srs"   "-te"      "175"      "-20"      "185"      "-15"     
#>  [7] "-ts"      "200"      "100"      "-r"       "bilinear"
```

## Bounding boxes and queries

A box that crosses 180 has two forms in longitude and latitude: with
longitudes past 180 (`c(175, -20, 185, -15)`), or with `xmin > xmax`
(`c(175, -20, -175, -15)`). Tools that expect `xmin < xmax` in -180..180
cannot read either form. pacgrid’s own functions accept both:

``` r

identical(pac_tiles(c(175, -20, 185, -15)), pac_tiles(c(175, -20, -175, -15)))
#> [1] TRUE
```

To filter a source stored in -180..180, such as a GeoPackage or GeoJSON,
build the box in the target projection, take it back to longitude and
latitude, and let `g_transform(wrap_date_line = TRUE)` split it into the
two pieces that the source’s index understands. The split happens only
for the query. The data are never stored that way.

``` r

stere_fji <- pac_crs("STERE_FJI")
box <- bbox_to_wkt(fji_grid$extent)
box_ll <- g_transform(g_segmentize(box, 10000), stere_fji, "OGC:CRS84",
                      wrap_date_line = TRUE, as_wkb = FALSE)
substr(box_ll, 1, 13)
#> [1] "MULTIPOLYGON "
wk_envelope(wk_flatten(wkt(box_ll)))
#> <wk_rct[2]>
#> [1] [ 172.488 -25.19597  180.0000 -9.662365]
#> [2] [-180.000 -25.19525 -176.0511 -9.713365]
```

`GDALVector` takes the two-part polygon as one spatial filter:

``` r

ne <- "/vsicurl/https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_land.geojson"
lyr <- new(GDALVector, ne)
lyr$setSpatialFilter(box_ll)
land <- lyr$fetch(-1)
lyr$close()
land <- g_make_valid(g_transform(land$geom, "OGC:CRS84", stere_fji))
land <- g_intersection(land, rep(box, length(land)))
land <- land[!g_is_empty(land)]
length(land)
#> [1] 8
```

## Axis labels in ggplot2

ggplot2 draws maps through sf, so this is the one place these articles
hand geometry to sf:
[`sf::st_as_sfc()`](https://r-spatial.github.io/sf/reference/st_as_sfc.html)
converts wk geometry without copying any coordinates through text. A
projected map in ggplot2 draws its graticule from longitude and
latitude. When the data cross 180, ggplot2 (3.4 and later) chooses
breaks from a -180..180 range, and on a map of Fiji the only break it
finds is 180 itself. Give the breaks explicitly, written in -180..180
form, and the labels come out as 176 E, 178 E, 180, 178 W:

``` r

library(ggplot2)
wrap180 <- function(x) ((x + 180) %% 360) - 180
to_sf <- function(x, crs) sf::st_as_sfc(wkb(x, crs = crs))
ggplot() +
  geom_sf(data = to_sf(fji_u, laea_fji), fill = "lightsteelblue", colour = "steelblue") +
  geom_sf(data = to_sf(land, stere_fji), fill = "grey25", colour = NA) +
  coord_sf(crs = stere_fji) +
  scale_x_continuous(breaks = wrap180(seq(172, 186, by = 2))) +
  theme_minimal()
```

![](across-180_files/figure-html/ggplot-1.png)

`coord_sf(crs = )` accepts the PACGRID definition as it is. The data can
stay in any CRS; ggplot2 projects each layer.

## Summary

| Task | Across 180 |
|----|----|
| Vector data | [`g_transform()`](https://firelab.github.io/gdalraster/reference/g_transform.html) to a projection centred on the data; [`g_unary_union()`](https://firelab.github.io/gdalraster/reference/g_unary_op.html) there to join pieces split at 180 |
| Centroids, areas, buffers | compute in the projected CRS |
| Raster data | warp onto a projected grid, or onto `lonlat_basin` (`+lon_wrap=180`) when lon/lat is required |
| Box queries on lon/lat sources | build the box in the projection, `g_transform(wrap_date_line = TRUE)` it for the query only |
| DEP tiles | [`pac_tiles()`](https://hypertidy.github.io/pacgrid/reference/pac_tiles.md) accepts both box forms; EPSG:3832 is continuous across 180 |
| ggplot2 axes | `scale_x_continuous(breaks = wrap180(...))` |
