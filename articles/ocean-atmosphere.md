# Ocean and atmosphere

Ocean and atmosphere products are mostly regular grids in longitude and
latitude. Some are stored from 0 to 360 (NOAA OISST, ERA5), others from
-180 to 180 (GEBCO, Copernicus Marine, MUR). This article puts a day of
sea surface temperature and air temperature onto the same two pacgrid
grids, with one call each and no shifting. Then it shows why an
equal-area grid makes regional averages simple.

``` r

library(pacgrid)
library(gdalraster)
library(ximage)
```

## Two sources, two longitude conventions

``` r

day <- as.Date("2024-11-15")

## NOAA OISST v2.1, daily, 0.25 degree, longitude 0..360, one netCDF file per day
oisst <- sprintf('NETCDF:"/vsicurl/https://noaa-cdr-sea-surface-temp-optimum-interpolation-pds.s3.amazonaws.com/data/v2.1/avhrr/%s/oisst-avhrr-v02r01.%s.nc":sst',
                 format(day, "%Y%m"), format(day, "%Y%m%d"))

## ERA5 2 m air temperature, hourly, 0.25 degree, longitude 0..360, one Zarr store;
## the array index is hours since 1900-01-01
hour <- as.numeric(difftime(as.POSIXct(paste(day, "00:00"), tz = "UTC"),
                            as.POSIXct("1900-01-01", tz = "UTC"), units = "hours"))
era5 <- sprintf('ZARR:"/vsicurl/https://storage.googleapis.com/gcp-public-data-arco-era5/ar/full_37-1h-0p25deg-chunk-1.zarr-v3":/2m_temperature:%d', hour)

for (dsn in c(oisst, era5)) {
  ds <- new(GDALRaster, dsn)
  print(round(ds$bbox(), 3))
  print(nzchar(ds$getProjection()))   # is a CRS recorded?
  ds$close()
}
#> [1]   0 -90 360  90
#> ✖ failed to get projection ref
#> [1] FALSE
#> [1]  -0.125 -90.125 359.875  90.125
#> ✖ failed to get projection ref
#> [1] FALSE
```

Both are global and start at (or just before) 0 degrees longitude.
Neither file records its CRS, which is common for netCDF and Zarr.
Without one, GDAL cannot warp them to a projected grid, and it fills the
result with no data rather than stopping with an error. Tell GDAL what
the source is, longitude and latitude on WGS 84, with `-s_srs`:

``` r

src <- c("-s_srs", "OGC:CRS84")
```

That is all the longitude convention needs too: GDAL reads a 0..360
source correctly once it knows the source is longitude and latitude.
GEBCO, in the [bathymetry
article](https://hypertidy.github.io/pacgrid/articles/bathymetry.md),
starts at -180. None of the code below depends on which.

## On the lon/lat basin grid

The `lonlat_basin` grid is the physical Pacific, 120 E to 70 W (290 E)
and 60 S to 60 N, with longitudes that run past 180. At the sources’ own
0.25 degree resolution, the warp only cuts out the basin, so use `near`
to keep the values exactly as they are:

``` r

g <- pac_grid("lonlat_basin", res = 0.25)
g$extent
#> [1] 120 -60 290  60
g$dimension
#> [1] 680 480

read_grid <- function(dsn, g) {
  ds <- new(GDALRaster, dsn)
  on.exit(ds$close())
  matrix(read_ds(ds), ncol = g$dimension[1], byrow = TRUE)
}
## OISST stores hundredths of a degree as integers, with a fill value
ds <- new(GDALRaster, oisst)
sst_scale <- ds$getScale(1); sst_nodata <- ds$getNoDataValue(1)
ds$close()
c(scale = sst_scale, nodata = sst_nodata)
#>   scale  nodata 
#>    0.01 -999.00

sst <- read_grid(pac_warp(oisst, g, resampling = "near", options = src), g)
sst[sst == sst_nodata] <- NA
sst <- sst * sst_scale
t2m <- read_grid(pac_warp(era5, g, resampling = "near", options = src), g) - 273.15
range(sst, na.rm = TRUE)
#> [1] -1.61 31.66
range(t2m)
#> [1] -36.06495  36.84521
```

``` r

op <- par(mfrow = c(2, 1), mar = c(2, 2, 1.5, 1))
ext <- g$extent[c(1, 3, 2, 4)]
ximage(sst, extent = ext, col = hcl.colors(64, "Spectral", rev = TRUE),
       zlim = c(-2, 32), asp = 1, main = "OISST, 2024-11-15")
ximage(t2m, extent = ext, col = hcl.colors(64, "Spectral", rev = TRUE),
       zlim = c(-40, 40), asp = 1, main = "ERA5 2 m air temperature, 2024-11-15 00 UTC")
```

![](ocean-atmosphere_files/figure-html/lonlat-plot-1.png)

``` r

par(op)
```

The axes read 120 to 290, so 180 is in the middle of the map and needs
nothing special. A lon/lat grid like this is the right choice for
exchange with ocean and climate tools that expect regular longitude and
latitude. It is not an equal-area grid: a cell at 60 degrees covers half
the area of a cell at the equator.

## On the basin equal-area grid

The same two sources go onto the Oceania grid at 25 km in the same way.
Now the target is a different shape from the source, so interpolate with
`bilinear`. Neither source has overviews and neither crosses 180 in its
own storage, so the overview advice in [Working across
180](https://hypertidy.github.io/pacgrid/articles/across-180.md) does
not apply here. ERA5’s grid runs half a cell past each pole, and GDAL
warns about those edge cells as it reads them
(`push_error_handler("quiet")` hides the messages here). They do not
affect the result.

``` r

ge <- pac_grid("laea_oceania", res = 25000)
ge$dimension
#> [1] 508 380
sst_e <- read_grid(pac_warp(oisst, ge, options = c(src, "-srcnodata", sst_nodata)), ge) * sst_scale
push_error_handler("quiet")
t2m_e <- read_grid(pac_warp(era5, ge, options = src), ge) - 273.15
pop_error_handler()
c(sst = mean(is.na(sst_e)), t2m = mean(is.na(t2m_e)))   # fraction of empty cells: land, for SST
#>        sst        t2m 
#> 0.06207004 0.00000000
```

``` r

par(mar = rep(0, 4))
ximage(sst_e, extent = ge$extent[c(1, 3, 2, 4)], col = hcl.colors(64, "Spectral", rev = TRUE),
       zlim = c(-2, 32), asp = 1, axes = FALSE)
## contour() wants y increasing, so flip the rows (row 1 is the top of the grid)
x <- seq(ge$extent[1], ge$extent[3], length.out = ge$dimension[1])
y <- seq(ge$extent[2], ge$extent[4], length.out = ge$dimension[2])
contour(x, y, t(t2m_e[nrow(t2m_e):1, ]), levels = c(0, 10, 20, 25), add = TRUE, col = "grey20",
        drawlabels = TRUE, labcex = 0.6)
```

![](ocean-atmosphere_files/figure-html/laea-plot-1.png)

Colours are sea surface temperature. The contours are ERA5 air
temperature at the same time (over land too), drawn from the matrix with
[`contour()`](https://rdrr.io/r/graphics/contour.html), which takes the
grid’s x and y coordinates in metres directly.

## Regional averages

What is the mean sea surface temperature of the region? On the lon/lat
grid a plain mean over cells is wrong, because high-latitude cells are
smaller. It needs a weight of `cos(latitude)`. On the equal-area grid
every cell has the same area, so a plain mean is already area-weighted:

``` r

lat <- seq(g$extent[4] - 0.125, g$extent[2] + 0.125, length.out = g$dimension[2])
w <- matrix(cos(lat * pi / 180), nrow = g$dimension[2], ncol = g$dimension[1])
c(lonlat_plain = mean(sst, na.rm = TRUE),
  lonlat_weighted = sum(sst * w, na.rm = TRUE) / sum(w[!is.na(sst)]))
#>    lonlat_plain lonlat_weighted 
#>        19.68883        21.18009

## the same comparison over exactly the same region: the Oceania grid's footprint
inside <- function(lon, lat) {
  xy <- transform_xy(cbind(lon, lat), "OGC:CRS84", ge$wkt)
  xy[, 1] >= ge$extent[1] & xy[, 1] <= ge$extent[3] & xy[, 2] >= ge$extent[2] & xy[, 2] <= ge$extent[4]
}
lon <- seq(g$extent[1] + 0.125, g$extent[3] - 0.125, length.out = g$dimension[1])
keep <- matrix(inside(rep(lon, each = length(lat)), rep(lat, length(lon))), nrow = length(lat))
c(lonlat_plain = mean(sst[keep], na.rm = TRUE),
  lonlat_weighted = sum((sst * w)[keep], na.rm = TRUE) / sum(w[keep & !is.na(sst)]),
  equal_area_plain = mean(sst_e, na.rm = TRUE))
#>     lonlat_plain  lonlat_weighted equal_area_plain 
#>         22.83830         23.69254         23.58789
```

Over the same footprint, the cos-weighted lon/lat mean and the plain
equal-area mean agree to about a tenth of a degree. The rest of the
difference comes from interpolating onto 25 km cells and from cells
along coasts. The unweighted lon/lat mean is lower, because it gives the
cold high-latitude cells too much weight. The same applies to any sum or
mean over cells: rainfall totals, heat content, habitat area. On an
equal-area grid there is nothing to remember.

## Copernicus Marine

Copernicus Marine (CMEMS) publishes its products as ARCO Zarr stores,
which GDAL reads directly. hypertidy/cmemsarco has a catalogue of the
stores and gives GDAL sources for them, and these go into
[`pac_warp()`](https://hypertidy.github.io/pacgrid/reference/pac_warp_args.md)
like the sources above. The CMEMS hosts could not be reached from the
machine that built these articles, so this chunk is shown but was not
run:

``` r

library(cmemsarco)
data(cmems_catalog_data)
sla <- cmems_latest(cmems_catalog_data[cmems_catalog_data$product_id ==
                                       "SEALEVEL_GLO_PHY_L4_MY_008_047", ])
dsn <- sprintf("%s:/adt:0", sla$timeChunked_gdal[1])   # first time step
adt <- read_grid(pac_warp(dsn, ge, options = src), ge)
```

## Data

- NOAA Optimum Interpolation SST v2.1 (Huang et al. 2021), NOAA Open
  Data Dissemination on AWS
  (`s3://noaa-cdr-sea-surface-temp-optimum-interpolation-pds`).
- ERA5 (Hersbach et al. 2020), Copernicus Climate Change Service, via
  the Google Cloud analysis-ready store
  (`gs://gcp-public-data-arco-era5`). The ERA5 and other atmosphere rows
  in hypertidy/sds point to the same stores.
