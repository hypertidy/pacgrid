# Scale and distortion of a projection at given places

The local scale factors of a map projection (Tissot's indicatrix) at
longitude and latitude points on the WGS 84 ellipsoid, found from the
projection's own forward transform by finite differences. Use it to see
how much a projection stretches areas, distances and shapes where your
data are, and to compare candidate projections before choosing one.

## Usage

``` r
pac_distortion(lon, lat, crs)
```

## Arguments

- lon, lat:

  longitude and latitude in degrees (longitudes may exceed 180).

- crs:

  a target CRS: a PACGRID code (`"LAEA_BASIN"`, `"PACGRID:OMERC_TON"`),
  or anything GDAL accepts (`"EPSG:3832"`, a PROJ string, WKT or
  PROJJSON).

## Value

A data frame with `lon`, `lat` and

- `h`, `k`: scale along the meridian and along the parallel;

- `area`: areal scale (1 for an equal-area projection);

- `scale_max`, `scale_min`: largest and smallest scale in any direction
  (equal for a conformal projection);

- `angle`: largest angular distortion in degrees (0 for a conformal
  projection).

## Details

Uses gdalraster when installed, otherwise sf. The step is 1e-5 degrees,
which gives four or more correct decimal places.

## Examples

``` r
if (requireNamespace("gdalraster", quietly = TRUE) ||
    requireNamespace("sf", quietly = TRUE)) {
  # Suva, Nuku'alofa, Honolulu
  lon <- c(178.4, -175.2, -157.9); lat <- c(-18.1, -21.1, 21.3)
  pac_distortion(lon, lat, "LAEA_BASIN")
  pac_distortion(lon, lat, "EPSG:3832")
}
#>      lon   lat        h        k     area scale_max scale_min angle
#> 1  178.4 -18.1 1.051720 1.051720 1.106116  1.051720  1.051720     0
#> 2 -175.2 -21.1 1.071400 1.071400 1.147897  1.071400  1.071400     0
#> 3 -157.9  21.3 1.072843 1.072843 1.150992  1.072843  1.072843     0
```
