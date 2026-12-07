#' Digital Earth Pacific tiles
#'
#' The DEP tiling is EPSG:3832 (WGS 84 Mercator with central meridian 150 E)
#' cut into 96 km tiles from the origin (-3,000,000, -4,000,000), as in
#' dep-tools `grids.py`. Tile `(column, row)` covers
#' `x0 + column * 96000` to `x0 + (column + 1) * 96000`, and likewise in y,
#' with row increasing northward. These are the `x` and `y` columns of DEP's
#' published `dep_grid.parquet`.
#'
#' The query is a longitude and latitude box. Longitudes may run past 180
#' (`c(175, -20, 185, -15)`), or `xmin > xmax` may mean the box crosses 180
#' (`c(175, -20, -175, -15)`); both give the same tiles, because EPSG:3832
#' is continuous across 180. No PROJ is needed: the ellipsoidal Mercator is
#' computed here.
#'
#' @param bbox `c(xmin, ymin, xmax, ymax)` in longitude and latitude, or in
#'   EPSG:3832 metres when `lonlat = FALSE`.
#' @param lonlat is `bbox` in longitude and latitude?
#' @param all return every tile in the box, not only those in the published
#'   DEP tile range (columns 9 to 130, rows 8 to 65).
#' @return A data frame with `column`, `row`, and the tile's `xmin`, `ymin`,
#'   `xmax`, `ymax` in EPSG:3832 metres.
#' @export
#' @examples
#' # Fiji, across 180
#' pac_tiles(c(176, -19.5, -178, -15.5))
#' pac_tile_lonlat(pac_tiles(c(176, -19.5, -178, -15.5))[1, ])
pac_tiles <- function(bbox, lonlat = TRUE, all = FALSE) {
  stopifnot(is.numeric(bbox), length(bbox) == 4L, bbox[2] < bbox[4])
  if (lonlat) {
    w <- lon_rel(bbox[1]); e <- lon_rel(bbox[3])
    if (e <= w) e <- e + 360
    xy0 <- merc_fwd(w + 150, bbox[2])
    xy1 <- merc_fwd(e + 150, bbox[4])
    x <- c(xy0[1], xy1[1]); y <- c(xy0[2], xy1[2])
  } else {
    x <- bbox[c(1, 3)]; y <- bbox[c(2, 4)]
  }
  ts <- dep_tile_size; o <- dep_origin
  cols <- seq(floor((x[1] - o[1]) / ts), ceiling((x[2] - o[1]) / ts) - 1)
  rows <- seq(floor((y[1] - o[2]) / ts), ceiling((y[2] - o[2]) / ts) - 1)
  out <- expand.grid(column = cols, row = rows)
  if (!all) {
    keep <- out$column >= 9 & out$column <= 130 & out$row >= 8 & out$row <= 65
    out <- out[keep, , drop = FALSE]
  }
  out$xmin <- o[1] + out$column * ts
  out$ymin <- o[2] + out$row * ts
  out$xmax <- out$xmin + ts
  out$ymax <- out$ymin + ts
  rownames(out) <- NULL
  out
}

#' @rdname pac_tiles
#' @param tiles a data frame from `pac_tiles()`.
#' @return `pac_tile_lonlat()`: the tiles' longitude and latitude bounds,
#'   with longitudes in -180..180 (`west > east` where a tile crosses 180),
#'   matching the `bbox` column of DEP's `dep_grid.parquet`.
#' @export
pac_tile_lonlat <- function(tiles) {
  ll0 <- merc_inv(tiles$xmin, tiles$ymin)
  ll1 <- merc_inv(tiles$xmax, tiles$ymax)
  data.frame(column = tiles$column, row = tiles$row,
             west = lon180(ll0[, 1]), south = ll0[, 2],
             east = lon180(ll1[, 1]), north = ll1[, 2])
}

dep_tile_size <- 96000
dep_origin <- c(-3000000, -4000000)

# WGS 84
wgs84_a <- 6378137
wgs84_f <- 1 / 298.257223563
wgs84_e <- sqrt(wgs84_f * (2 - wgs84_f))

lon_rel <- function(lon, lon0 = 150) ((lon - lon0 + 180) %% 360) - 180
lon180 <- function(lon) ((lon + 180) %% 360) - 180

# ellipsoidal Mercator, EPSG:3832 (lon_0 = 150, k = 1)
merc_fwd <- function(lon, lat, lon0 = 150) {
  phi <- lat * pi / 180
  es <- wgs84_e * sin(phi)
  x <- wgs84_a * lon_rel(lon, lon0) * pi / 180
  y <- wgs84_a * log(tan(pi / 4 + phi / 2) * ((1 - es) / (1 + es))^(wgs84_e / 2))
  c(x, y)
}

merc_inv <- function(x, y, lon0 = 150) {
  t <- exp(-y / wgs84_a)
  phi <- pi / 2 - 2 * atan(t)
  for (i in 1:15) {
    es <- wgs84_e * sin(phi)
    phi <- pi / 2 - 2 * atan(t * ((1 - es) / (1 + es))^(wgs84_e / 2))
  }
  cbind(lon = lon0 + x / wgs84_a * 180 / pi, lat = phi * 180 / pi)
}

#' Area scale of a Mercator projection
#'
#' On a Mercator projection (such as EPSG:3832) a small area on the ground
#' appears `pac_mercator_area_scale(lat)` times larger on the map, whatever the
#' longitude: the square of the point scale factor
#' `sqrt(1 - e^2 sin^2(lat)) / cos(lat)` on the WGS 84 ellipsoid. Areas
#' summed from Mercator pixels are too large by this factor; an equal-area
#' grid such as `laea_basin` has a factor of exactly 1 everywhere.
#'
#' @param lat latitude in degrees.
#' @return The area scale factor (1 at the equator).
#' @export
#' @examples
#' # southern edge of the DEP tile grid, Fiji, Tonga, Pitcairn, the equator
#' round(pac_mercator_area_scale(c(-28, -17.9, -20.2, -24.6, 0)), 3)
pac_mercator_area_scale <- function(lat) {
  phi <- lat * pi / 180
  k <- sqrt(1 - wgs84_e^2 * sin(phi)^2) / cos(phi)
  k^2
}
