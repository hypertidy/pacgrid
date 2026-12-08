# Bathymetry

GEBCO’s global grid gives elevation and depth every 15 arc seconds, from
-180 to 180 in longitude. This article puts it on two pacgrid grids: the
whole of Oceania at 10 km, and the Tonga Trench at 1 km on Tonga’s
conformal grid. Then it measures a profile across the trench in true
distances. Every other gridded source in longitude and latitude, such as
SRTM15+ or a regional compilation, works the same way.

``` r

library(pacgrid)
library(gdalraster)
library(ximage)
library(reproj)
```

## The source

``` r

gebco <- "/vsicurl/https://s3.us-west-2.amazonaws.com/us-west-2.opendata.source.coop/ausantarctic/gebco/GEBCO_2026.tif"
ds <- new(GDALRaster, gebco)
ds$dim()
#> [1] 86400 43200     1
ds$res() * 3600            # arc seconds
#> [1] 15 15
ds$getOverviewCount(band = 1)
#> [1] 7
ds$close()
```

The file is a cloud-optimised GeoTIFF with seven overviews, each half
the resolution of the one before. A warp to a coarse grid reads from the
overview closest to the target resolution, so a map of the whole region
needs only a few megabytes.

One cell of 15 arc seconds is about 460 m north to south everywhere, and
`460 * cos(latitude)` m east to west. At Tonga that is about 430 m. A
grid of 500 m or coarser is a fair target; finer grids only interpolate.

## Oceania at 10 km

The `laea_oceania` grid is the basin equal-area projection, cropped to
the default region set. At 10 km it is a little over a megapixel. The
target is coarser than the source, so use `average` resampling: each
target cell is then the mean depth over its area, and the warp chooses
overviews the same way on both sides of 180.

``` r

g <- pac_grid("laea_oceania", res = 10000)
g$dimension
#> [1] 1268  950
dsn <- pac_warp(gebco, g, resampling = "average")
ds <- new(GDALRaster, dsn)
z <- read_ds(ds)
ds$close()
range(z)
#> [1] -10423   3906
```

``` r

ocean <- hcl.colors(64, "Blues 3", rev = FALSE)
land <- hcl.colors(16, "Terrain 2")
brk <- c(seq(-10000, 0, length.out = 65), seq(1, 4500, length.out = 16))
par(mar = rep(0, 4))
ximage(z, col = c(ocean, land), breaks = brk, asp = 1, axes = FALSE)
r <- pac_regions()
pts <- transform_xy(cbind(r$lon, r$lat)[r$parent == "", ], "OGC:CRS84", g$wkt)
text(pts, labels = r$region[r$parent == ""], cex = 0.55, col = "grey10")
```

![](bathymetry_files/figure-html/oceania-map-1.png)

The trenches are continuous through 180: the Tonga and Kermadec trenches
run south from Samoa to New Zealand, east of Fiji and across the
meridian, with no seam.

Each cell of this grid is 100 km2 on the ground, anywhere on the map.
That makes it the right grid for summaries like “the area of sea floor
deeper than 6,000 m within each EEZ”. The [areas
article](https://hypertidy.github.io/pacgrid/articles/areas.md) does
that.

## The Tonga Trench at 1 km

For a closer look, use Tonga’s conformal grid. It is an oblique Mercator
along the Tonga chain, which also follows the trench. Crop it to a box
around the deepest part. pacgrid’s `extent` is in the grid’s own metres.
Here it comes from a box in longitude and latitude, with longitudes past
180, because the box is one side of 180 or the other only by convention.

``` r

## reproj extents are c(xmin, xmax, ymin, ymax); pac_grid() wants c(xmin, ymin, xmax, ymax)
ext <- reproj_extent(c(183.5, 187.5, -24.5, -18.5), pac_crs("OMERC_TON"), source = "OGC:CRS84")
gt <- pac_grid("omerc_ton", res = 1000, extent = ext[c(1, 3, 2, 4)])
gt$dimension
#> [1] 424 667
zt <- read_ds(new(GDALRaster, pac_warp(gebco, gt, resampling = "average")))
min(zt)
#> [1] -10770
```

``` r

brk_t <- c(seq(-11000, 0, length.out = 65), seq(1, 1200, length.out = 16))
par(mar = c(3, 3, 1, 1), mgp = c(1.8, 0.6, 0))
ximage(zt, extent = gt$extent[c(1, 3, 2, 4)], col = c(ocean, land), breaks = brk_t,
       asp = 1, xlab = "x (m)", ylab = "y (m)")
## a profile across the trench, from the fore-arc to the Pacific plate
a <- transform_xy(rbind(c(184.4, -23.6), c(187.2, -22.6)), "OGC:CRS84", gt$wkt)
lines(a, col = "firebrick", lwd = 2)
```

![](bathymetry_files/figure-html/tonga-map-1.png)

## A profile in true distance

On a conformal grid fitted to the islands, a metre on the grid is a
metre on the ground to within a few parts in ten thousand (see the
[island group
article](https://hypertidy.github.io/pacgrid/articles/island-projections.md)).
Distances along the profile come straight from the grid coordinates,
with no great-circle formula needed. Sample the grid at points spaced 1
km apart along the red line:

``` r

n <- ceiling(sqrt(sum(diff(a)^2)) / 1000)
p <- cbind(seq(a[1, 1], a[2, 1], length.out = n), seq(a[1, 2], a[2, 2], length.out = n))
col <- floor((p[, 1] - gt$extent[1]) / gt$resolution[1]) + 1
row <- floor((gt$extent[4] - p[, 2]) / gt$resolution[2]) + 1
m <- matrix(zt, ncol = gt$dimension[1], byrow = TRUE)
depth <- m[cbind(row, col)]
km <- c(0, cumsum(sqrt(rowSums(diff(p)^2)))) / 1000
range(depth)
#> [1] -10685  -3872
km[which.min(depth)]
#> [1] 92.15266
pac_distortion(c(184.4, 187.2), c(-23.6, -22.6), "OMERC_TON")$scale_max
#> [1] 0.9998003 1.0006786
```

``` r

par(mar = c(4, 4, 1, 1))
plot(km, depth / 1000, type = "l", xlab = "distance (km)", ylab = "depth (km)", las = 1)
abline(h = 0, col = "grey70")
```

![](bathymetry_files/figure-html/profile-plot-1.png)

The same distances measured on EPSG:3832 would be about 9 percent too
long at this latitude, and the slopes correspondingly too gentle:

``` r

b <- transform_xy(rbind(c(184.4, -23.6), c(187.2, -22.6)), "OGC:CRS84", "EPSG:3832")
c(grid_km = sqrt(sum(diff(a)^2)) / 1000, epsg3832_km = sqrt(sum(diff(b)^2)) / 1000)
#>     grid_km epsg3832_km 
#>    307.5094    334.1182
```

## Data

GEBCO Compilation Group (2026) GEBCO 2026 Grid, distributed as a
cloud-optimised GeoTIFF on Source Cooperative by the Australian
Antarctic Division. The same file is the `gebco26` source in
hypertidy/sds.
