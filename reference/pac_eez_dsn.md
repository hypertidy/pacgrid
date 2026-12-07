# Marine Regions EEZ request for a region

A GDAL vector DSN for the region's EEZ polygons from the Marine Regions
web feature service, filtered by MRGID. Open it with
[`gdalraster::GDALVector`](https://firelab.github.io/gdalraster/reference/GDALVector-class.html),
[`sf::read_sf()`](https://r-spatial.github.io/sf/reference/st_read.html)
or `ogr2ogr`.

## Usage

``` r
pac_eez_dsn(region, layer = c("eez", "eez_land"))
```

## Arguments

- region:

  region codes from
  [`pac_regions()`](https://hypertidy.github.io/pacgrid/reference/pac_regions.md)
  (any set).

- layer:

  the Marine Regions WFS layer: `"eez"` (sea only, the default, as used
  for the region table) or `"eez_land"` (EEZ united with land).

## Value

A character string.

## Examples

``` r
pac_eez_dsn(c("FJI", "TON"))
#> [1] "WFS:https://geo.vliz.be/geoserver/MarineRegions/wfs?TYPENAME=MarineRegions:eez&CQL_FILTER=mrgid%20IN%20%288325%2C8448%29"
```
