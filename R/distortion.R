#' Scale and distortion of a projection at given places
#'
#' The local scale factors of a map projection (Tissot's indicatrix) at
#' longitude and latitude points on the WGS 84 ellipsoid, found from the
#' projection's own forward transform by finite differences. Use it to see
#' how much a projection stretches areas, distances and shapes where your
#' data are, and to compare candidate projections before choosing one.
#'
#' @param lon,lat longitude and latitude in degrees (longitudes may exceed
#'   180).
#' @param crs a target CRS: a PACGRID code (`"LAEA_BASIN"`,
#'   `"PACGRID:OMERC_TON"`), or anything GDAL accepts (`"EPSG:3832"`, a PROJ
#'   string, WKT or PROJJSON).
#' @return A data frame with `lon`, `lat` and
#'   * `h`, `k`: scale along the meridian and along the parallel;
#'   * `area`: areal scale (1 for an equal-area projection);
#'   * `scale_max`, `scale_min`: largest and smallest scale in any direction
#'     (equal for a conformal projection);
#'   * `angle`: largest angular distortion in degrees (0 for a conformal
#'     projection).
#' @details Uses gdalraster when installed, otherwise sf. The step is 1e-5
#'   degrees, which gives four or more correct decimal places.
#' @export
#' @examples
#' if (requireNamespace("gdalraster", quietly = TRUE) ||
#'     requireNamespace("sf", quietly = TRUE)) {
#'   # Suva, Nuku'alofa, Honolulu
#'   lon <- c(178.4, -175.2, -157.9); lat <- c(-18.1, -21.1, 21.3)
#'   pac_distortion(lon, lat, "LAEA_BASIN")
#'   pac_distortion(lon, lat, "EPSG:3832")
#' }
pac_distortion <- function(lon, lat, crs) {
  stopifnot(is.numeric(lon), is.numeric(lat), length(lon) == length(lat))
  srs <- pac_srs(crs)
  d <- 1e-5
  n <- length(lon)
  ll <- rbind(cbind(lon + d, lat), cbind(lon - d, lat),
              cbind(lon, lat + d), cbind(lon, lat - d))
  xy <- lonlat_to(ll, srs)
  i <- seq_len(n)
  rad <- 2 * d * pi / 180
  x_lam <- (xy[i, 1] - xy[i + n, 1]) / rad
  y_lam <- (xy[i, 2] - xy[i + n, 2]) / rad
  x_phi <- (xy[i + 2 * n, 1] - xy[i + 3 * n, 1]) / rad
  y_phi <- (xy[i + 2 * n, 2] - xy[i + 3 * n, 2]) / rad
  phi <- lat * pi / 180
  w <- sqrt(1 - wgs84_e^2 * sin(phi)^2)
  M <- wgs84_a * (1 - wgs84_e^2) / w^3
  N <- wgs84_a / w
  h <- sqrt(x_phi^2 + y_phi^2) / M
  k <- sqrt(x_lam^2 + y_lam^2) / (N * cos(phi))
  s <- abs(y_phi * x_lam - x_phi * y_lam) / (M * N * cos(phi))
  ap <- sqrt(pmax(h^2 + k^2 + 2 * s, 0))
  bp <- sqrt(pmax(h^2 + k^2 - 2 * s, 0))
  smax <- (ap + bp) / 2
  smin <- (ap - bp) / 2
  data.frame(lon = lon, lat = lat, h = h, k = k, area = s,
             scale_max = smax, scale_min = smin,
             angle = 2 * asin((smax - smin) / (smax + smin)) * 180 / pi)
}

# a CRS definition GDAL reads without the PACGRID database
pac_srs <- function(crs) {
  stopifnot(is.character(crs), length(crs) == 1L)
  code <- sub("^PACGRID:", "", toupper(crs))
  if (code %in% pac_crs_list()$code) pac_crs(code) else crs
}

# longitude and latitude (degrees, lon first) to a CRS
lonlat_to <- function(ll, srs) {
  if (requireNamespace("gdalraster", quietly = TRUE)) {
    return(gdalraster::transform_xy(ll, "OGC:CRS84", srs))
  }
  if (requireNamespace("sf", quietly = TRUE)) {
    return(sf::sf_project("OGC:CRS84", srs, ll, warn = FALSE))
  }
  stop("pac_distortion() needs gdalraster or sf", call. = FALSE)
}
