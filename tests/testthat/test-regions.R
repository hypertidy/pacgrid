test_that("regions are a labelled list with Oceania as the default", {
  all <- pac_regions("all")
  dep <- c("ASM", "COK", "FJI", "PYF", "GUM", "KIR", "MHL", "FSM", "NRU", "NCL",
           "NIU", "MNP", "PLW", "PNG", "PCN", "SLB", "WSM", "TKL", "TON", "TUV",
           "VUT", "WLF")
  d <- pac_regions("dep")
  expect_setequal(d$region[d$parent == ""], dep)
  expect_setequal(all$region[all$parent == "KIR"], c("KIR_GIL", "KIR_PHX", "KIR_LIN"))
  o <- pac_regions()
  expect_identical(o, pac_regions("oceania"))
  expect_true(all(o$oceania))
  # the corners of Polynesia are in the default set
  expect_true(all(c("USA_HAW", "CHL_EAS", "NZL") %in% o$region))
  expect_setequal(unique(o$subregion), c("Melanesia", "Micronesia", "Polynesia"))
  # grey cases have rows, outside the default
  grey <- c("NFK", "CPT", "ECU_GAL", "AUS")
  expect_true(all(grey %in% all$region))
  expect_false(any(grey %in% o$region))
  expect_identical(all$kind[all$region == "AUS"], "continental")
  expect_false(any(all$iso3 == "JPN"))
  codes <- paste0("PACGRID:", pac_crs_list()$code)
  expect_true(all(all$crs_area %in% codes))
  expect_true(all(all$crs_shape %in% codes))
})

test_that("centroids are right for EEZs split at 180", {
  r <- pac_regions("all")
  fj <- r[r$region == "FJI", ]
  # Fiji's EEZ straddles 180; a centroid in plain -180..180 longitude lands
  # in the Indian Ocean
  expect_true(fj$lon > 170 && fj$lon < 185)
  expect_true(all(r$lon > 120 & r$lon < 290))
  expect_true(all(r$west < r$east))
})

test_that("Marine Regions DSN filters by MRGID", {
  d <- pac_eez_dsn(c("FJI", "KIR"))
  expect_match(d, "^WFS:https://geo.vliz.be/")
  expect_match(d, "8325")
  expect_match(d, "8441")
  expect_error(pac_eez_dsn("XXX"), "unknown region")
})
