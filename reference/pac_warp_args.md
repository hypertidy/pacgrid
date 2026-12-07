# Put any GDAL source onto a named Pacific grid

`pac_warp_args()` returns the `gdalwarp` arguments that define a grid
(target CRS, extent, resolution, resampling). They work the same with
the `gdalwarp` command,
[`gdalraster::warp()`](https://firelab.github.io/gdalraster/reference/warp.html),
`osgeo.gdal.Warp()` (as `options=`) and `rasterio`/`odc-geo`
equivalents. No pixels are read.

## Usage

``` r
pac_warp_args(
  grid,
  res = NULL,
  extent = NULL,
  resampling = "bilinear",
  crs_as = c("definition", "name")
)

pac_warp(
  dsn,
  grid,
  res = NULL,
  extent = NULL,
  resampling = "bilinear",
  dest = tempfile(fileext = ".vrt"),
  options = character(),
  crs_as = c("definition", "name")
)
```

## Arguments

- grid:

  a grid name (see
  [`pac_grids()`](https://hypertidy.github.io/pacgrid/reference/pac_grid.md))
  or a list from
  [`pac_grid()`](https://hypertidy.github.io/pacgrid/reference/pac_grid.md).

- res:

  resolution in CRS units, length 1 or 2; the default is the grid's own.
  The extent keeps its top-left corner and grows to a whole number of
  cells.

- extent:

  optional `c(xmin, ymin, xmax, ymax)` in grid CRS units to replace the
  default extent; it is snapped outward to the grid's cells, relative to
  the default extent's top-left corner.

- resampling:

  GDAL resampling method.

- crs_as:

  how to name the target CRS: `"definition"` (the default; the full
  PROJJSON, so no extra setup is needed) or `"name"` (for example
  `PACGRID:LAEA_FJI`, which needs
  [`pac_use_proj_db()`](https://hypertidy.github.io/pacgrid/reference/pac_proj_db.md)).

- dsn:

  one or more GDAL raster sources (file names, URLs with `/vsicurl/`,
  `ZARR:` or `STACIT:` strings, VRTs).

- dest:

  output file; a `.vrt` keeps the warp lazy.

- options:

  further `gdalwarp` arguments, for example `c("-dstnodata", "-32768")`
  or `c("-of", "COG")` with a `.tif` `dest`.

## Value

`pac_warp_args()`: a character vector of `gdalwarp` arguments.

`pac_warp()`: `dest`, the path of the warped dataset.

## Details

`pac_warp()` runs the warp with gdalraster. By default it writes a VRT,
so the result is a lazy description of the warp: a DSN that any GDAL
reader opens, reading only the source pixels that a request needs.

Sources stored in -180..180 longitude are read across 180 in one pass:
the `lonlat_basin` grid uses `+lon_wrap=180`, and the projected grids
are continuous across 180.

## Examples

``` r
pac_warp_args("lonlat_basin", res = 0.25)
#>  [1] "-t_srs"                                                     
#>  [2] "+proj=longlat +datum=WGS84 +lon_wrap=180 +no_defs +type=crs"
#>  [3] "-te"                                                        
#>  [4] "120"                                                        
#>  [5] "-60"                                                        
#>  [6] "290"                                                        
#>  [7] "60"                                                         
#>  [8] "-ts"                                                        
#>  [9] "680"                                                        
#> [10] "480"                                                        
#> [11] "-r"                                                         
#> [12] "bilinear"                                                   
args <- pac_warp_args("omerc_ton", res = 250, crs_as = "name")
args
#>  [1] "-t_srs"            "PACGRID:OMERC_TON" "-te"              
#>  [4] "-470000"           "-790000"           "350000"           
#>  [7] "500000"            "-ts"               "3280"             
#> [10] "5160"              "-r"                "bilinear"         
if (FALSE) { # \dontrun{
gebco <- "/vsicurl/https://example.org/gebco.tif"  # any -180..180 source
dsn <- pac_warp(gebco, "laea_fji", res = 1000)
gdalraster::GDALRaster$new(dsn)
} # }
```
