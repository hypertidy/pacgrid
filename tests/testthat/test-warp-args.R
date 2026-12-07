test_that("warp arguments define the grid", {
  a <- pac_warp_args("laea_fji", res = 1000)
  g <- pac_grid("laea_fji", res = 1000)
  expect_identical(a[1], "-t_srs")
  expect_identical(a[2], g$wkt)
  expect_equal(as.numeric(a[4:7]), g$extent)
  expect_equal(as.numeric(a[9:10]), g$dimension)
  expect_identical(a[11:12], c("-r", "bilinear"))
  expect_identical(pac_warp_args("omerc_ton", crs_as = "name")[2], "PACGRID:OMERC_TON")
  expect_identical(pac_warp_args("dep_3832", res = 30)[2], "EPSG:3832")
})

test_that("warp arguments carry no padding (GDAL 3.9 and later reject it)", {
  a <- pac_warp_args("lonlat_basin", res = 0.25)
  expect_false(any(grepl("^\\s|\\s$", a)))
  expect_identical(a[match("-te", a) + 1:4], c("120", "-60", "290", "60"))
})
