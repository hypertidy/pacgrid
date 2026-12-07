# Data crossing 180: the warp arguments from pac_warp_args() must read both
# halves of a -180..180 source in one pass, with nothing missing at the seam.

run_warp_cli <- function(src, grid, ...) {
  dst <- tempfile(fileext = ".tif")
  args <- pac_warp_args(grid, resampling = "near", ...)
  status <- system2(gdal_cli("gdalwarp"),
                    c("-q", "-overwrite", shQuote(args), shQuote(src), shQuote(dst)))
  expect_equal(status, 0)
  dst
}

test_that("lon/lat basin grid reads both halves (gdalwarp)", {
  src <- lon_grid_asc()
  dst <- run_warp_cli(src, "lonlat_basin", res = 0.5)
  expect_equal(cli_value(dst, 175.25, -5.25), 175.5)
  expect_equal(cli_value(dst, 179.75, -5.25), 179.5)
  expect_equal(cli_value(dst, 180.25, -5.25), -179.5)
  expect_equal(cli_value(dst, 239.75, -5.25), -120.5)
})

test_that("projected grids are whole across 180 (gdalwarp)", {
  src <- lon_grid_asc()
  # laea_basin is left out: the rectangle around the whole physical ocean
  # reaches past the antipode at its corners, where there is nothing to read
  for (grid in c("laea_oceania", "laea_fji", "stere_fji", "laea_kir", "omerc_kir_gil", "laea_tuv")) {
    g <- pac_grid(grid, res = 20000)
    dst <- run_warp_cli(src, g)
    info <- system2(gdal_cli("gdalinfo"), c("-stats", shQuote(dst)), stdout = TRUE)
    # every cell is filled: no nodata gap at the seam
    expect_true(any(grepl("STATISTICS_VALID_PERCENT=100", info)), info = grid)
    vals <- as.numeric(sub(".*STATISTICS_(MINIMUM|MAXIMUM)=", "",
                           grep("STATISTICS_(MINIMUM|MAXIMUM)=", info, value = TRUE)))
    if (grid != "laea_oceania") {
      # the region straddles 180, so both signs of longitude are present
      expect_true(min(vals) < -170 && max(vals) > 170, info = grid)
    }
  }
})

test_that("pac_warp builds a lazy VRT across 180 (gdalraster)", {
  skip_if_not_installed("gdalraster")
  src <- lon_grid_asc()
  dsn <- pac_warp(src, "lonlat_basin", res = 0.5, resampling = "near")
  expect_match(dsn, "\\.vrt$")
  ds <- gdalraster::GDALRaster$new(dsn)
  on.exit(ds$close())
  g <- pac_grid("lonlat_basin", res = 0.5)
  expect_equal(c(ds$getRasterXSize(), ds$getRasterYSize()), g$dimension)
  col <- function(lon) floor((lon - g$extent[1]) / 0.5)
  row <- floor((g$extent[4] - (-5.25)) / 0.5)
  v <- ds$read(1, col(179.75), row, 2, 1, 2, 1)
  expect_equal(as.numeric(v), c(179.5, -179.5))
})
