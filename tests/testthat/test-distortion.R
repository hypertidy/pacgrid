skip_if_no_transform <- function() {
  if (!requireNamespace("gdalraster", quietly = TRUE) &&
      !requireNamespace("sf", quietly = TRUE)) {
    skip("needs gdalraster or sf")
  }
}

test_that("equal-area projections have area scale 1, conformal have no angular distortion", {
  skip_if_no_transform()
  lon <- c(178.4, -175.2, 185, -157.9)
  lat <- c(-18.1, -21.1, -20, 21.3)
  laea <- pac_distortion(lon, lat, "LAEA_BASIN")
  expect_equal(laea$area, rep(1, 4), tolerance = 1e-6)
  expect_true(all(laea$angle > 0))
  merc <- pac_distortion(lon, lat, "EPSG:3832")
  expect_equal(merc$angle, rep(0, 4), tolerance = 1e-4)
  expect_equal(merc$area, pac_mercator_area_scale(lat), tolerance = 1e-6)
  ton <- pac_distortion(lon, lat, "PACGRID:OMERC_TON")
  expect_equal(ton$h, ton$k, tolerance = 1e-6)
})

test_that("a projection's centre has scale close to 1", {
  skip_if_no_transform()
  d <- pac_distortion(180, -5, "LAEA_BASIN")
  expect_equal(d$scale_max, 1, tolerance = 1e-6)
  expect_equal(d$angle, 0, tolerance = 1e-4)
})
