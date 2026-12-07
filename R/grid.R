#' Named Pacific grids
#'
#' A grid is a CRS, an extent and a resolution. The definitions live in
#' `extdata/pacgrid-grids.json`, which Python and web code read directly.
#'
#' * `dep_3832`: the Digital Earth Pacific join grid, EPSG:3832 with the
#'   dep-tools 96 km tiling (see [pac_tiles()]).
#' * `lonlat_basin`: the physical Pacific in longitude and latitude, 120 E
#'   to 290 E (70 W; longitudes past 180, `+lon_wrap=180`), 60 S to 60 N.
#' * `laea_basin`: the same ocean on the Lambert azimuthal equal-area centred
#'   at 5 S, 180.
#' * `laea_oceania`: the default region set (Melanesia, Micronesia,
#'   Polynesia; see [pac_regions()]) on the same projection.
#' * `laea_<region>`: equal-area per country or territory, centred on its
#'   EEZ, extent covering the EEZ.
#' * `omerc_<region>`: oblique Mercator along an island chain's axis (Tonga,
#'   Hawaii, New Zealand, and the Gilbert, Phoenix and Line groups of
#'   Kiribati).
#' * `stere_fji`: oblique stereographic centred on Fiji, whose islands
#'   spread about equally in every direction.
#'
#' @param name grid name, see `pac_grids()`.
#' @param res resolution in CRS units, length 1 or 2; the default is the
#'   grid's own. The extent keeps its top-left corner and grows to a whole
#'   number of cells.
#' @param extent optional `c(xmin, ymin, xmax, ymax)` in grid CRS units to
#'   replace the default extent; it is snapped outward to the grid's cells,
#'   relative to the default extent's top-left corner.
#' @return `pac_grids()`: a data frame of grid names, CRS and kind.
#'   `pac_grid()`: a list with `name`, `crs` (an identifier such as
#'   `"PACGRID:LAEA_FJI"` or `"EPSG:3832"`), `wkt` (a CRS definition any GDAL
#'   accepts without the PACGRID database: PROJJSON text, or a PROJ string for
#'   the lon/lat grid), `extent`, `resolution` and `dimension` (columns, rows).
#' @export
#' @examples
#' pac_grids()
#' g <- pac_grid("laea_fji", res = 500)
#' g$dimension
#' pac_grid("lonlat_basin")$extent
pac_grid <- function(name, res = NULL, extent = NULL) {
  grids <- pac_grid_defs()
  name <- tolower(name)
  if (!name %in% names(grids)) {
    stop("unknown grid '", name, "'; see pac_grids()", call. = FALSE)
  }
  g <- grids[[name]]
  ext0 <- as.numeric(unlist(g$extent))
  res <- if (is.null(res)) as.numeric(unlist(g$resolution)) else rep_len(as.numeric(res), 2L)
  if (any(!is.finite(res)) || any(res <= 0)) stop("'res' must be positive", call. = FALSE)
  ext <- ext0
  if (!is.null(extent)) {
    stopifnot(length(extent) == 4L, extent[1] < extent[3], extent[2] < extent[4])
    ext <- c(ext0[1] + floor((extent[1] - ext0[1]) / res[1]) * res[1],
             ext0[4] - ceiling((ext0[4] - extent[2]) / res[2]) * res[2],
             ext0[1] + ceiling((extent[3] - ext0[1]) / res[1]) * res[1],
             ext0[4] - floor((ext0[4] - extent[4]) / res[2]) * res[2])
  }
  dim <- c(ceiling(round((ext[3] - ext[1]) / res[1], 6)),
           ceiling(round((ext[4] - ext[2]) / res[2], 6)))
  ext <- c(ext[1], ext[4] - dim[2] * res[2], ext[1] + dim[1] * res[1], ext[4])
  crs <- g$crs
  wkt <- if (startsWith(crs, "PACGRID:")) pac_crs(crs) else crs
  list(name = name, crs = crs, wkt = wkt, extent = ext, resolution = res,
       dimension = dim)
}

#' @rdname pac_grid
#' @export
pac_grids <- function() {
  grids <- pac_grid_defs()
  data.frame(name = names(grids),
             crs = vapply(grids, function(g) g$crs, ""),
             kind = vapply(grids, function(g) g$kind, ""),
             region = vapply(grids, function(g) g$region, ""),
             row.names = NULL, stringsAsFactors = FALSE)
}

pac_grid_defs <- function() {
  x <- jsonlite::fromJSON(pac_file("extdata", "pacgrid-grids.json"),
                          simplifyVector = FALSE)
  stats::setNames(x$grids, vapply(x$grids, function(g) g$name, ""))
}
