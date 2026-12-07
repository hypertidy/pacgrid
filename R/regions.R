#' Pacific regions
#'
#' The Pacific has no single boundary, so regions are a labelled list rather
#' than a line: each row carries grouping columns, and "Pacific" is whatever
#' set you filter to. The default set is Oceania in the cultural sense,
#' Melanesia, Micronesia and Polynesia, which takes in Hawaii, Easter Island
#' and New Zealand as the corners of Polynesia. Other rows are kept with
#' labels that leave them out of the default: Norfolk Island, Clipperton, the
#' Galapagos and Australia. The basin grids (`lonlat_basin`, `laea_basin`)
#' cover the physical ocean and make no membership judgement at all.
#'
#' Regions are defined in one table, `data-raw/regions-input.csv`; adding a
#' region is one row there and a rebuild.
#'
#' Columns: `region`, `name`, `iso3`, `parent` (the whole, for the Kiribati
#' island groups), `dep` (a Digital Earth Pacific country or territory),
#' `oceania` (in the default set), `subregion` (Melanesia, Micronesia,
#' Polynesia, or empty), `kind` (`island` or `continental`), `sovereign`,
#' `mrgid` (Marine Regions EEZ v12, semicolon-separated where a region has
#' several parts), `lon` and `lat` (the EEZ centroid, computed in the basin
#' equal-area projection so that EEZs split at 180 come out right; longitude
#' in 0..360), the EEZ bounds `west`, `south`, `east`, `north` (longitudes in
#' 0..360, so east may exceed 180), `area_km2` (geodesic, of the EEZ), and the
#' region's PACGRID projections for area (`crs_area`) and for shape and
#' distance (`crs_shape`).
#'
#' @param set which regions: `"oceania"` (the default), `"dep"` (Digital
#'   Earth Pacific countries and territories), or `"all"`.
#' @return A data frame.
#' @export
#' @examples
#' r <- pac_regions()
#' table(r$subregion)
#' setdiff(pac_regions("all")$region, r$region)
#' r[r$region %in% c("FJI", "TON", "USA_HAW"), c("region", "lon", "lat", "crs_shape")]
pac_regions <- function(set = c("oceania", "dep", "all")) {
  set <- match.arg(set)
  r <- utils::read.csv(pac_file("extdata", "pacgrid-regions.csv"),
                       stringsAsFactors = FALSE, colClasses = c(mrgid = "character"))
  for (v in c("parent", "subregion")) r[[v]][is.na(r[[v]])] <- ""
  keep <- switch(set, oceania = r$oceania, dep = r$dep, all = rep(TRUE, nrow(r)))
  r <- r[keep, , drop = FALSE]
  rownames(r) <- NULL
  r
}

#' Marine Regions EEZ request for a region
#'
#' A GDAL vector DSN for the region's EEZ polygons from the Marine Regions
#' web feature service, filtered by MRGID. Open it with
#' `gdalraster::GDALVector`, `sf::read_sf()` or `ogr2ogr`.
#'
#' @param region region codes from [pac_regions()] (any set).
#' @param layer the Marine Regions WFS layer: `"eez"` (sea only, the default,
#'   as used for the region table) or `"eez_land"` (EEZ united with land).
#' @return A character string.
#' @export
#' @examples
#' pac_eez_dsn(c("FJI", "TON"))
pac_eez_dsn <- function(region, layer = c("eez", "eez_land")) {
  layer <- match.arg(layer)
  r <- pac_regions("all")
  bad <- setdiff(region, r$region)
  if (length(bad)) stop("unknown region: ", paste(bad, collapse = ", "), call. = FALSE)
  ids <- unique(unlist(strsplit(r$mrgid[match(region, r$region)], ";", fixed = TRUE)))
  filter <- utils::URLencode(sprintf("mrgid IN (%s)", paste(ids, collapse = ",")),
                             reserved = TRUE)
  sprintf(paste0("WFS:https://geo.vliz.be/geoserver/MarineRegions/wfs?",
                 "TYPENAME=MarineRegions:%s&CQL_FILTER=%s"), layer, filter)
}
