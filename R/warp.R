#' Put any GDAL source onto a named Pacific grid
#'
#' `pac_warp_args()` returns the `gdalwarp` arguments that define a grid
#' (target CRS, extent, resolution, resampling). They work the same with the
#' `gdalwarp` command, `gdalraster::warp()`, `osgeo.gdal.Warp()` (as
#' `options=`) and `rasterio`/`odc-geo` equivalents. No pixels are read.
#'
#' `pac_warp()` runs the warp with gdalraster. By default it writes a VRT, so
#' the result is a lazy description of the warp: a DSN that any GDAL reader
#' opens, reading only the source pixels that a request needs.
#'
#' Sources stored in -180..180 longitude are read across 180 in one pass:
#' the `lonlat_basin` grid uses `+lon_wrap=180`, and the projected grids are
#' continuous across 180.
#'
#' @inheritParams pac_grid
#' @param grid a grid name (see [pac_grids()]) or a list from [pac_grid()].
#' @param resampling GDAL resampling method.
#' @param crs_as how to name the target CRS: `"definition"` (the default; the
#'   full PROJJSON, so no extra setup is needed) or `"name"` (for example
#'   `PACGRID:LAEA_FJI`, which needs [pac_use_proj_db()]).
#' @return `pac_warp_args()`: a character vector of `gdalwarp` arguments.
#' @export
#' @examples
#' pac_warp_args("lonlat_basin", res = 0.25)
#' args <- pac_warp_args("omerc_ton", res = 250, crs_as = "name")
#' args
pac_warp_args <- function(grid, res = NULL, extent = NULL, resampling = "bilinear",
                          crs_as = c("definition", "name")) {
  crs_as <- match.arg(crs_as)
  g <- if (is.list(grid)) grid else pac_grid(grid, res = res, extent = extent)
  srs <- if (crs_as == "name") g$crs else g$wkt
  c("-t_srs", srs,
    "-te", fmt_num(g$extent),
    "-ts", fmt_num(g$dimension),
    "-r", resampling)
}

#' @rdname pac_warp_args
#' @param dsn one or more GDAL raster sources (file names, URLs with `/vsicurl/`,
#'   `ZARR:` or `STACIT:` strings, VRTs).
#' @param dest output file; a `.vrt` keeps the warp lazy.
#' @param options further `gdalwarp` arguments, for example
#'   `c("-dstnodata", "-32768")` or `c("-of", "COG")` with a `.tif` `dest`.
#' @return `pac_warp()`: `dest`, the path of the warped dataset.
#' @export
#' @examples
#' \dontrun{
#' gebco <- "/vsicurl/https://example.org/gebco.tif"  # any -180..180 source
#' dsn <- pac_warp(gebco, "laea_fji", res = 1000)
#' gdalraster::GDALRaster$new(dsn)
#' }
pac_warp <- function(dsn, grid, res = NULL, extent = NULL, resampling = "bilinear",
                     dest = tempfile(fileext = ".vrt"), options = character(),
                     crs_as = c("definition", "name")) {
  if (!requireNamespace("gdalraster", quietly = TRUE)) {
    stop("pac_warp() needs gdalraster; pac_warp_args() gives the arguments ",
         "for any other GDAL binding", call. = FALSE)
  }
  args <- pac_warp_args(grid, res = res, extent = extent, resampling = resampling,
                        crs_as = crs_as)
  t_srs <- args[2]
  args <- args[-(1:2)]
  if (grepl("\\.vrt$", dest, ignore.case = TRUE) && !"-of" %in% options) {
    options <- c("-of", "VRT", options)
  }
  ok <- gdalraster::warp(dsn, dest, t_srs = t_srs, cl_arg = c(args, options),
                         quiet = TRUE)
  if (isFALSE(ok)) stop("warp failed", call. = FALSE)
  dest
}

fmt_num <- function(x) trimws(formatC(x, digits = 15, format = "g"))
