# Reference tiles from DEP's published ancillary/grids/dep_grid.parquet
# (columns x, y and bbox), read 2026-12-07.
dep_ref <- data.frame(
  column = c(66, 66, 130, 9, 25, 107),
  row = c(19, 21, 12, 45, 65, 8),
  bbox = c("179.9678,-19.2985,-179.1698,-18.4777",
           "179.9678,-17.6528,-179.1698,-16.8241",
           "-124.8397,-24.9206,-123.9773,-24.1317",
           "130.8120,2.8927,131.6744,3.7594",
           "144.6101,19.8435,145.4725,20.6573",
           "-144.6745,-28.0246,-143.8121,-27.2566")
)

test_that("tile bounds match DEP's published grid", {
  t <- dep_ref[, c("column", "row")]
  t$xmin <- -3e6 + t$column * 96000; t$ymin <- -4e6 + t$row * 96000
  t$xmax <- t$xmin + 96000; t$ymax <- t$ymin + 96000
  ll <- pac_tile_lonlat(t)
  ref <- do.call(rbind, lapply(strsplit(dep_ref$bbox, ","), as.numeric))
  expect_equal(unname(as.matrix(ll[, c("west", "south", "east", "north")])), ref,
               tolerance = 1e-4)
})

test_that("pac_tiles finds the DEP tile at a point", {
  for (i in seq_len(nrow(dep_ref))) {
    b <- as.numeric(strsplit(dep_ref$bbox[i], ",")[[1]])
    lon <- b[1] + ((b[3] - b[1]) %% 360) / 2
    lat <- mean(b[c(2, 4)])
    hit <- pac_tiles(c(lon - 0.01, lat - 0.01, lon + 0.01, lat + 0.01))
    expect_equal(nrow(hit), 1)
    expect_equal(c(hit$column, hit$row), c(dep_ref$column[i], dep_ref$row[i]))
  }
})

test_that("a box across 180 gives the same tiles however it is written", {
  a <- pac_tiles(c(175, -20, 185, -15))
  b <- pac_tiles(c(175, -20, -175, -15))
  c <- pac_tiles(c(-185, -20, -175, -15))
  expect_identical(a, b)
  expect_identical(a, c)
  expect_true(any(a$column == 65) && any(a$column == 66) && any(a$column == 67))
  # contiguous columns: no gap at the seam
  expect_identical(sort(unique(a$column)), seq(min(a$column), max(a$column)))
})

test_that("projected and lon/lat queries agree", {
  a <- pac_tiles(c(176, -19.5, -178, -15.5))
  b <- pac_tiles(c(min(a$xmin) + 1, min(a$ymin) + 1, max(a$xmax) - 1, max(a$ymax) - 1),
                 lonlat = FALSE)
  expect_identical(a, b)
})

test_that("the Mercator is exact both ways", {
  ll <- cbind(lon = c(130.5, 179.99, 180.01, 236), lat = c(-28, -17.9, 0, 20.6))
  xy <- t(mapply(pacgrid:::merc_fwd, ll[, 1], ll[, 2]))
  back <- pacgrid:::merc_inv(xy[, 1], xy[, 2])
  expect_equal(unname(back[, 2]), unname(ll[, 2]), tolerance = 1e-10)
  expect_equal(pacgrid:::lon180(back[, 1]), pacgrid:::lon180(ll[, 1]), tolerance = 1e-10)
})

test_that("Mercator area scale", {
  expect_equal(pac_mercator_area_scale(0), 1)
  s <- pac_mercator_area_scale(c(10, 20, 28))
  # sec^2 on the sphere is 1.031, 1.132, 1.283; the ellipsoid is a little less
  expect_equal(round(1 / cos(c(10, 20, 28) * pi / 180)^2, 3), c(1.031, 1.132, 1.283))
  expect_true(all(s < 1 / cos(c(10, 20, 28) * pi / 180)^2))
  expect_equal(round(s, 3), c(1.031, 1.132, 1.281))
})
