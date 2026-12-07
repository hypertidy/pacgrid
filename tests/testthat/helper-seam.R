# A 1 degree global grid in -180..180 whose value is the longitude of each
# cell centre, written as an ASCII grid (no GDAL needed to make it).
lon_grid_asc <- function(path = tempfile(fileext = ".asc")) {
  lon <- seq(-179.5, 179.5, by = 1)
  row <- paste(sprintf("%.1f", lon), collapse = " ")
  writeLines(c("ncols 360", "nrows 180", "xllcorner -180", "yllcorner -90",
               "cellsize 1", "NODATA_value -9999", rep(row, 180)), path)
  writeLines('GEOGCS["WGS 84",DATUM["WGS_1984",SPHEROID["WGS 84",6378137,298.257223563]],PRIMEM["Greenwich",0],UNIT["degree",0.0174532925199433]]',
             sub("\\.asc$", ".prj", path))
  path
}

gdal_cli <- function(tool) {
  exe <- Sys.which(tool)
  if (!nzchar(exe)) testthat::skip(paste(tool, "not on PATH"))
  exe
}

# value at a georeferenced location, via gdallocationinfo
cli_value <- function(dsn, x, y) {
  out <- system2(gdal_cli("gdallocationinfo"),
                 c("-valonly", "-geoloc", shQuote(dsn), x, y), stdout = TRUE)
  as.numeric(out[1])
}
