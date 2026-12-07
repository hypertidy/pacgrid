test_that("every grid resolves, with a known CRS", {
  g <- pac_grids()
  expect_true(all(c("dep_3832", "lonlat_basin", "laea_basin", "omerc_ton") %in% g$name))
  pac <- g$crs[startsWith(g$crs, "PACGRID:")]
  expect_true(all(sub("PACGRID:", "", pac) %in% pac_crs_list()$code))
  for (nm in g$name) {
    x <- pac_grid(nm)
    expect_equal(x$extent[3] - x$extent[1], x$dimension[1] * x$resolution[1])
    expect_equal(x$extent[4] - x$extent[2], x$dimension[2] * x$resolution[2])
  }
})

test_that("a new resolution keeps the top-left corner", {
  a <- pac_grid("laea_fji")
  b <- pac_grid("laea_fji", res = 300)
  expect_equal(b$extent[c(1, 4)], a$extent[c(1, 4)])
  expect_true(all(b$extent[3:2] * c(1, -1) >= a$extent[3:2] * c(1, -1)))
  expect_equal(b$dimension, ceiling(c(a$extent[3] - a$extent[1],
                                      a$extent[4] - a$extent[2]) / 300))
})

test_that("a sub-extent snaps outward onto the grid's cells", {
  g <- pac_grid("laea_basin", res = 5000, extent = c(-12345, -6789, 23456, 4321))
  expect_equal(g$extent, c(-15000, -10000, 25000, 5000))
  expect_equal(g$dimension, c(8, 3))
})

test_that("the lon/lat basin grid runs past 180", {
  g <- pac_grid("lonlat_basin")
  expect_match(g$crs, "+lon_wrap=180", fixed = TRUE)
  expect_true(g$extent[1] < 180 && g$extent[3] > 180)
  expect_equal(g$extent, c(120, -60, 290, 60))
})

test_that("the Oceania grid sits inside the physical basin grid", {
  b <- pac_grid("laea_basin"); o <- pac_grid("laea_oceania")
  expect_identical(b$crs, o$crs)
  expect_true(o$extent[1] >= b$extent[1] && o$extent[2] >= b$extent[2] &&
              o$extent[3] <= b$extent[3] && o$extent[4] <= b$extent[4])
})

test_that("the DEP grid matches dep-tools", {
  g <- pacgrid:::pac_grid_defs()$dep_3832
  expect_identical(g$crs, "EPSG:3832")
  expect_equal(unlist(g$tile_origin), c(-3e6, -4e6))
  expect_equal(unlist(g$tile_size), c(96000, 96000))
})
