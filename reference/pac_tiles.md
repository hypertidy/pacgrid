# Digital Earth Pacific tiles

The DEP tiling is EPSG:3832 (WGS 84 Mercator with central meridian 150
E) cut into 96 km tiles from the origin (-3,000,000, -4,000,000), as in
dep-tools `grids.py`. Tile `(column, row)` covers `x0 + column * 96000`
to `x0 + (column + 1) * 96000`, and likewise in y, with row increasing
northward. These are the `x` and `y` columns of DEP's published
`dep_grid.parquet`.

## Usage

``` r
pac_tiles(bbox, lonlat = TRUE, all = FALSE)

pac_tile_lonlat(tiles)
```

## Arguments

- bbox:

  `c(xmin, ymin, xmax, ymax)` in longitude and latitude, or in EPSG:3832
  metres when `lonlat = FALSE`.

- lonlat:

  is `bbox` in longitude and latitude?

- all:

  return every tile in the box, not only those in the published DEP tile
  range (columns 9 to 130, rows 8 to 65).

- tiles:

  a data frame from `pac_tiles()`.

## Value

A data frame with `column`, `row`, and the tile's `xmin`, `ymin`,
`xmax`, `ymax` in EPSG:3832 metres.

`pac_tile_lonlat()`: the tiles' longitude and latitude bounds, with
longitudes in -180..180 (`west > east` where a tile crosses 180),
matching the `bbox` column of DEP's `dep_grid.parquet`.

## Details

The query is a longitude and latitude box. Longitudes may run past 180
(`c(175, -20, 185, -15)`), or `xmin > xmax` may mean the box crosses 180
(`c(175, -20, -175, -15)`); both give the same tiles, because EPSG:3832
is continuous across 180. No PROJ is needed: the ellipsoidal Mercator is
computed here.

## Examples

``` r
# Fiji, across 180
pac_tiles(c(176, -19.5, -178, -15.5))
#>    column row    xmin     ymin    xmax     ymax
#> 1      61  18 2856000 -2272000 2952000 -2176000
#> 2      62  18 2952000 -2272000 3048000 -2176000
#> 3      63  18 3048000 -2272000 3144000 -2176000
#> 4      64  18 3144000 -2272000 3240000 -2176000
#> 5      65  18 3240000 -2272000 3336000 -2176000
#> 6      66  18 3336000 -2272000 3432000 -2176000
#> 7      67  18 3432000 -2272000 3528000 -2176000
#> 8      68  18 3528000 -2272000 3624000 -2176000
#> 9      61  19 2856000 -2176000 2952000 -2080000
#> 10     62  19 2952000 -2176000 3048000 -2080000
#> 11     63  19 3048000 -2176000 3144000 -2080000
#> 12     64  19 3144000 -2176000 3240000 -2080000
#> 13     65  19 3240000 -2176000 3336000 -2080000
#> 14     66  19 3336000 -2176000 3432000 -2080000
#> 15     67  19 3432000 -2176000 3528000 -2080000
#> 16     68  19 3528000 -2176000 3624000 -2080000
#> 17     61  20 2856000 -2080000 2952000 -1984000
#> 18     62  20 2952000 -2080000 3048000 -1984000
#> 19     63  20 3048000 -2080000 3144000 -1984000
#> 20     64  20 3144000 -2080000 3240000 -1984000
#> 21     65  20 3240000 -2080000 3336000 -1984000
#> 22     66  20 3336000 -2080000 3432000 -1984000
#> 23     67  20 3432000 -2080000 3528000 -1984000
#> 24     68  20 3528000 -2080000 3624000 -1984000
#> 25     61  21 2856000 -1984000 2952000 -1888000
#> 26     62  21 2952000 -1984000 3048000 -1888000
#> 27     63  21 3048000 -1984000 3144000 -1888000
#> 28     64  21 3144000 -1984000 3240000 -1888000
#> 29     65  21 3240000 -1984000 3336000 -1888000
#> 30     66  21 3336000 -1984000 3432000 -1888000
#> 31     67  21 3432000 -1984000 3528000 -1888000
#> 32     68  21 3528000 -1984000 3624000 -1888000
#> 33     61  22 2856000 -1888000 2952000 -1792000
#> 34     62  22 2952000 -1888000 3048000 -1792000
#> 35     63  22 3048000 -1888000 3144000 -1792000
#> 36     64  22 3144000 -1888000 3240000 -1792000
#> 37     65  22 3240000 -1888000 3336000 -1792000
#> 38     66  22 3336000 -1888000 3432000 -1792000
#> 39     67  22 3432000 -1888000 3528000 -1792000
#> 40     68  22 3528000 -1888000 3624000 -1792000
#> 41     61  23 2856000 -1792000 2952000 -1696000
#> 42     62  23 2952000 -1792000 3048000 -1696000
#> 43     63  23 3048000 -1792000 3144000 -1696000
#> 44     64  23 3144000 -1792000 3240000 -1696000
#> 45     65  23 3240000 -1792000 3336000 -1696000
#> 46     66  23 3336000 -1792000 3432000 -1696000
#> 47     67  23 3432000 -1792000 3528000 -1696000
#> 48     68  23 3528000 -1792000 3624000 -1696000
pac_tile_lonlat(pac_tiles(c(176, -19.5, -178, -15.5))[1, ])
#>     column row     west     south     east     north
#> lon     61  18 175.6559 -20.11524 176.5183 -19.29853
```
