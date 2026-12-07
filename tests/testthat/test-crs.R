test_that("every PACGRID CRS has a PROJJSON file with its id", {
  crs <- pac_crs_list()
  expect_true(nrow(crs) >= 45)
  expect_false(anyDuplicated(crs$code) > 0)
  expect_true(all(crs$kind %in% c("area", "shape")))
  for (code in crs$code) {
    pj <- jsonlite::fromJSON(pac_crs(code, "file"), simplifyVector = FALSE)
    expect_identical(pj$type, "ProjectedCRS")
    expect_identical(pj$id$authority, "PACGRID")
    expect_identical(pj$id$code, code)
    expect_identical(pj$base_crs$id$code, 4326L)
  }
})

test_that("pac_crs accepts codes with or without the authority", {
  a <- pac_crs("LAEA_BASIN", "proj")
  expect_identical(pac_crs("PACGRID:LAEA_BASIN", "proj"), a)
  expect_identical(pac_crs("pacgrid:laea_basin", "proj"), a)
  expect_match(a, "+proj=laea +lat_0=-5 +lon_0=180", fixed = TRUE)
  expect_match(pac_crs("OMERC_TON"), '"Hotine Oblique Mercator (variant B)"', fixed = TRUE)
  expect_match(pac_crs("STERE_FJI"), '"Oblique Stereographic"', fixed = TRUE)
  expect_error(pac_crs("EPSG:3832"), "unknown PACGRID code")
})

test_that("island-group conformal projections; oblique Mercators north-up", {
  crs <- pac_crs_list()
  sh <- crs[crs$kind == "shape", ]
  expect_setequal(sh$region, c("FJI", "TON", "KIR_GIL", "KIR_PHX", "KIR_LIN", "USA_HAW", "NZL"))
  expect_identical(sh$code[sh$region == "FJI"], "STERE_FJI")
  om <- sh[startsWith(sh$code, "OMERC_"), ]
  expect_equal(nrow(om), 6)
  alpha <- as.numeric(sub(".*\\+alpha=([-0-9.]+).*", "\\1", om$proj))
  gamma <- as.numeric(sub(".*\\+gamma=([-0-9.]+).*", "\\1", om$proj))
  expect_true(all(alpha > -90 & alpha <= 90))
  expect_equal(alpha, gamma)
})

test_that("shipped text files are ASCII", {
  files <- c(list.files(pac_file("crs"), full.names = TRUE),
             pac_file("proj", "pacgrid.sql"),
             list.files(pac_file("extdata"), full.names = TRUE),
             list.files(pac_file("tms"), full.names = TRUE))
  for (f in files) {
    bytes <- readBin(f, "raw", file.size(f))
    expect_true(all(as.integer(bytes) < 128L), info = f)
  }
})
