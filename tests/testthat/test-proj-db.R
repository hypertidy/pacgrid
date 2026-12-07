test_that("the auxiliary database holds every PACGRID CRS", {
  skip_if_not_installed("RSQLite")
  skip_if_not_installed("DBI")
  proj_db <- pacgrid:::find_proj_db()
  skip_if(!nzchar(proj_db), "no proj.db found")
  db <- pac_proj_db(proj_db = proj_db, path = tempfile(fileext = ".db"))
  con <- DBI::dbConnect(RSQLite::SQLite(), db)
  on.exit(DBI::dbDisconnect(con))
  got <- DBI::dbGetQuery(con, "SELECT code FROM projected_crs WHERE auth_name = 'PACGRID'")$code
  expect_setequal(got, pac_crs_list()$code)
  # the conversion view sees the parameters through the insert triggers
  n <- DBI::dbGetQuery(con, "SELECT count(*) AS n FROM conversion WHERE auth_name = 'PACGRID'")$n
  expect_equal(n, nrow(pac_crs_list()))
})

test_that("PROJ resolves PACGRID names through the database", {
  skip_if_not_installed("RSQLite")
  proj_db <- pacgrid:::find_proj_db()
  skip_if(!nzchar(proj_db), "no proj.db found")
  exe <- Sys.which("projinfo")
  skip_if(!nzchar(exe), "projinfo not on PATH")
  # build against the proj.db of the projinfo on PATH
  sp <- system2(exe, "--searchpaths", stdout = TRUE)
  cand <- file.path(sp, "proj.db")
  skip_if(!any(file.exists(cand)), "projinfo has no proj.db")
  db <- pac_proj_db(proj_db = cand[file.exists(cand)][1], path = tempfile(fileext = ".db"))
  for (code in c("LAEA_BASIN", "OMERC_TON", "OMERC_KIR_LIN")) {
    out <- system2(exe, c(paste0("PACGRID:", code), "-o", "PROJ", "-q"),
                   stdout = TRUE, env = paste0("PROJ_AUX_DB=", shQuote(db)))
    got <- sub(" \\+type=crs$", "", out[length(out)])
    want <- sub("\\+k_0=", "+k=", pac_crs(code, "proj"))
    expect_setequal(strsplit(got, " ")[[1]], strsplit(want, " ")[[1]])
  }
})
