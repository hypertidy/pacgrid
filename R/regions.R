#' Pacific regions
#'
#' One row per Digital Earth Pacific country or territory, the three
#' Kiribati island groups (with `parent = "KIR"`), and the outer Pacific
#' islands beyond DEP (`dep = FALSE`): Hawaii, the US remote islands (Johnston,
#' Palmyra and Kingman, Jarvis, Howland and Baker, Wake), Norfolk Island,
#' Easter Island, Clipperton and the Galapagos. Continental EEZs and Japan
#' are left out. Keyed to the Marine Regions EEZ by MRGID. Attributes only: the polygons come from Marine Regions
#' itself (see `data-raw/regions_geoparquet.R`), so nothing here goes stale
#' when Marine Regions updates.
#'
#' Columns: `region`, `name`, `iso3`, `parent`, `dep`, `sovereign`, `mrgid`
#' (semicolon-separated where a region has several EEZ parts), `lon` and
#' `lat` (the EEZ centroid, computed in the basin equal-area projection so
#' that EEZs split at 180 come out right; longitude in 0..360), the EEZ
#' bounds `west`, `south`, `east`, `north` (longitudes in 0..360, so east may
#' exceed 180), `area_km2` (geodesic, from the Marine Regions v12 EEZ
#' polygons), and the region's PACGRID projections for area
#' (`crs_area`) and for shape and distance (`crs_shape`).
#'
#' @return A data frame.
#' @export
#' @examples
#' r <- pac_regions()
#' r[r$region %in% c("FJI", "TON", "KIR_GIL"), c("region", "lon", "lat", "crs_shape")]
pac_regions <- function() {
  r <- utils::read.csv(pac_file("extdata", "pacgrid-regions.csv"),
                       stringsAsFactors = FALSE, colClasses = c(mrgid = "character"))
  r$parent[is.na(r$parent)] <- ""
  r
}

#' Marine Regions EEZ request for a region
#'
#' A GDAL vector DSN for the region's EEZ polygons from the Marine Regions
#' web feature service, filtered by MRGID. Open it with
#' `gdalraster::GDALVector`, `sf::read_sf()` or `ogr2ogr`.
#'
#' @param region region codes from [pac_regions()].
#' @param layer the Marine Regions WFS layer: `"eez"` (sea only, the default,
#'   as used for the region table) or `"eez_land"` (EEZ united with land).
#' @return A character string.
#' @export
#' @examples
#' pac_eez_dsn(c("FJI", "TON"))
pac_eez_dsn <- function(region, layer = c("eez", "eez_land")) {
  layer <- match.arg(layer)
  r <- pac_regions()
  bad <- setdiff(region, r$region)
  if (length(bad)) stop("unknown region: ", paste(bad, collapse = ", "), call. = FALSE)
  ids <- unique(unlist(strsplit(r$mrgid[match(region, r$region)], ";", fixed = TRUE)))
  filter <- utils::URLencode(sprintf("mrgid IN (%s)", paste(ids, collapse = ",")),
                             reserved = TRUE)
  sprintf(paste0("WFS:https://geo.vliz.be/geoserver/MarineRegions/wfs?",
                 "TYPENAME=MarineRegions:%s&CQL_FILTER=%s"), layer, filter)
}
