test_that("regions cover the DEP countries, the Kiribati groups and the outer Pacific", {
  r <- pac_regions()
  dep <- c("ASM", "COK", "FJI", "PYF", "GUM", "KIR", "MHL", "FSM", "NRU", "NCL",
           "NIU", "MNP", "PLW", "PNG", "PCN", "SLB", "WSM", "TKL", "TON", "TUV",
           "VUT", "WLF")
  expect_setequal(r$region[r$parent == "" & r$dep], dep)
  expect_true(all(c("USA_HAW", "UMI_WAK", "CHL_EAS", "ECU_GAL", "NFK") %in% r$region[!r$dep]))
  expect_false(any(r$iso3 == "JPN"))
  expect_setequal(r$region[r$parent == "KIR"], c("KIR_GIL", "KIR_PHX", "KIR_LIN"))
  codes <- paste0("PACGRID:", pac_crs_list()$code)
  expect_true(all(r$crs_area %in% codes))
  expect_true(all(r$crs_shape %in% codes))
})

test_that("centroids are right for EEZs split at 180", {
  r <- pac_regions()
  fj <- r[r$region == "FJI", ]
  # Fiji's EEZ straddles 180; a centroid in plain -180..180 longitude lands
  # in the Indian Ocean
  expect_true(fj$lon > 170 && fj$lon < 185)
  expect_true(all(r$lon > 125 & r$lon < 275))
  expect_true(all(r$west < r$east))
})

test_that("Marine Regions DSN filters by MRGID", {
  d <- pac_eez_dsn(c("FJI", "KIR"))
  expect_match(d, "^WFS:https://geo.vliz.be/")
  expect_match(d, "8325")
  expect_match(d, "8441")
  expect_error(pac_eez_dsn("XXX"), "unknown region")
})
