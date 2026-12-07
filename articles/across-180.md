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
library(sf)
library(gdalraster)
library(ximage)
```

## Vectors

The Marine Regions EEZs are stored in longitude and latitude from -180
to 180, so an EEZ that crosses 180 is stored as pieces on either side.
Here is Fiji’s EEZ:

``` r

eez <- read_sf("/vsicurl/https://dep-public-staging.s3.us-west-2.amazonaws.com/aoi/country_boundary_eez.gpkg")
fji <- eez[eez$ISO_Ter1 %in% "FJI" & eez$Pol_type == "200NM", ]
st_bbox(fji)
#>        xmin        ymin        xmax        ymax 
#> -180.000000  -25.095556  180.000000   -9.783335
lengths(st_geometry(fji))   # polygon parts
#> [1] 2
```

The bounding box runs from -180 to 180: it describes the whole globe. A
centroid taken in longitude and latitude falls between the pieces, far
from Fiji:

``` r

sf_use_s2(FALSE)
#> Spherical geometry (s2) switched off
st_coordinates(st_centroid(st_geometry(fji)))
#>             X         Y
#> [1,] 95.92386 -17.98536
sf_use_s2(TRUE)
#> Spherical geometry (s2) switched on
```

Projected to Fiji’s own equal-area projection, the same polygons sit
side by side, and a union joins them into one:

``` r

fji_l <- st_transform(fji, pac_crs("LAEA_FJI"))
fji_u <- st_union(st_make_valid(fji_l))
st_bbox(fji_u)
#>      xmin      ymin      xmax      ymax 
#> -516280.2 -799159.7  640306.7  895329.5
lengths(fji_u)
#> [1] 1
st_coordinates(st_transform(st_centroid(fji_u), "OGC:CRS84"))
#>             X         Y
#> [1,] 177.6586 -17.93158
```

``` r

op <- par(mfrow = c(1, 2), mar = c(2, 2, 2, 1))
plot(st_geometry(fji), col = "lightsteelblue", axes = TRUE, main = "longitude and latitude")
plot(fji_u, col = "lightsteelblue", axes = TRUE, main = "PACGRID:LAEA_FJI (m)")
```

![](across-180_files/figure-html/fiji-plot-1.png)

``` r

par(op)
```

This is the whole recipe for vectors:
[`st_transform()`](https://r-spatial.github.io/sf/reference/st_transform.html)
to a projection centred on the data. It works for any source CRS. Files
stored in EPSG:3832 or in UTM zone 60 S are continuous across 180
already, so they project directly. Files stored in -180..180 or in
0..360 longitude give the same result after projection, because PROJ
treats a longitude of 182 and one of -178 as the same meridian.

``` r

p <- rbind(c(182, -17), c(-178, -17))
sf_project("OGC:CRS84", pac_crs("LAEA_FJI"), p)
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

par(mar = rep(0, 4))
ximage(z, col = hcl.colors(64, "Blues 3", rev = FALSE), asp = 1, axes = FALSE)
plot(st_transform(st_geometry(fji_u), pac_crs("STERE_FJI")), border = "white", add = TRUE)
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

To filter a source stored in -180..180, such as a GeoPackage or GeoJSON
read with `read_sf(wkt_filter = )`, build the box in the target
projection, take it back to longitude and latitude, and let
[`st_wrap_dateline()`](https://r-spatial.github.io/sf/reference/st_transform.html)
split it into the two pieces that the source’s index understands. The
split happens only for the query. The data are never stored that way.

``` r

box <- st_as_sfc(st_bbox(setNames(fji_grid$extent, c("xmin", "ymin", "xmax", "ymax")),
                         crs = st_crs(pac_crs("STERE_FJI"))))
box_ll <- st_wrap_dateline(st_transform(st_segmentize(box, 10000), "OGC:CRS84"))
st_geometry_type(box_ll)
#> [1] MULTIPOLYGON
#> 18 Levels: GEOMETRY POINT LINESTRING POLYGON MULTIPOINT ... TRIANGLE
lapply(st_geometry(st_cast(box_ll, "POLYGON")), st_bbox)
#> [[1]]
#>       xmin       ymin       xmax       ymax 
#> 172.488037 -25.195973 180.000000  -9.662365 
#> 
#> [[2]]
#>        xmin        ymin        xmax        ymax 
#> -180.000000  -25.195244 -176.051125   -9.713365
```

``` r

ne <- "/vsicurl/https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_land.geojson"
parts <- st_geometry(st_cast(box_ll, "POLYGON"))
land <- do.call(rbind, lapply(seq_along(parts), function(i)
  read_sf(ne, wkt_filter = st_as_text(parts[i]))["geometry"]))
land <- st_intersection(st_make_valid(st_transform(land, pac_crs("STERE_FJI"))), box)
nrow(land)
#> [1] 12
```

## Axis labels in ggplot2

A projected map in ggplot2 draws its graticule from longitude and
latitude. When the data cross 180, ggplot2 (3.4 and later) chooses
breaks from a -180..180 range, and on a map of Fiji the only break it
finds is 180 itself. Give the breaks explicitly, written in -180..180
form, and the labels come out as 176 E, 178 E, 180, 178 W:

``` r

library(ggplot2)
wrap180 <- function(x) ((x + 180) %% 360) - 180
ggplot() +
  geom_sf(data = fji_u, fill = "lightsteelblue", colour = "steelblue") +
  geom_sf(data = land, fill = "grey25", colour = NA) +
  coord_sf(crs = pac_crs("STERE_FJI")) +
  scale_x_continuous(breaks = wrap180(seq(172, 186, by = 2))) +
  theme_minimal()
```

![](across-180_files/figure-html/ggplot-1.png)

`coord_sf(crs = )` accepts the PACGRID definition as it is. The data can
stay in any CRS; ggplot2 projects each layer.

## Summary

| Task | Across 180 |
|----|----|
| Vector data | [`st_transform()`](https://r-spatial.github.io/sf/reference/st_transform.html) to a projection centred on the data; [`st_union()`](https://r-spatial.github.io/sf/reference/geos_combine.html) there to join pieces split at 180 |
| Centroids, areas, buffers | compute in the projected CRS, or on the sphere with s2 |
| Raster data | warp onto a projected grid, or onto `lonlat_basin` (`+lon_wrap=180`) when lon/lat is required |
| Box queries on lon/lat sources | build the box in the projection, [`st_wrap_dateline()`](https://r-spatial.github.io/sf/reference/st_transform.html) it for the query only |
| DEP tiles | [`pac_tiles()`](https://hypertidy.github.io/pacgrid/reference/pac_tiles.md) accepts both box forms; EPSG:3832 is continuous across 180 |
| ggplot2 axes | `scale_x_continuous(breaks = wrap180(...))` |
