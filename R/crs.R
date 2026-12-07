#' Path to a file shipped with pacgrid
#'
#' @param ... path components below the installed package root, for example
#'   `"crs"`, `"extdata"`, `"proj"`, `"tms"`.
#' @return A file path; an error if it does not exist.
#' @export
#' @examples
#' pac_file("tms", "PacificLAEABasin.json")
pac_file <- function(...) {
  path <- system.file(..., package = "pacgrid", mustWork = FALSE)
  if (!nzchar(path)) {
    stop("not a pacgrid file: ", file.path(...), call. = FALSE)
  }
  path
}

#' PACGRID projections
#'
#' Every PACGRID projection is a full definition (PROJJSON) under the
#' `PACGRID` authority. None needs an EPSG code: GDAL, PROJ and pyproj read
#' the definition itself, COGs keep it in their GeoTIFF keys, and GeoParquet,
#' Zarr and STAC carry it as PROJJSON.
#'
#' `pac_crs_list()` lists them. `pac_crs()` returns one definition, as PROJJSON
#' text (accepted directly by GDAL `-t_srs`, `gdalraster`, `pyproj` and
#' `sf::st_crs()`), as a PROJ string (for clients such as proj4js), or as the
#' path to its PROJJSON file.
#'
#' @param code a PACGRID code, with or without the `"PACGRID:"` prefix, for
#'   example `"LAEA_BASIN"`, `"PACGRID:OMERC_TON"`.
#' @param format one of `"projjson"`, `"proj"`, `"file"`.
#' @return `pac_crs()`: a character string. `pac_crs_list()`: a data frame
#'   with the code, name, kind (`area` for equal-area, `shape` for conformal),
#'   region, PROJ string, area of use in longitude and latitude (east may
#'   exceed 180), and the default grid extent in metres.
#' @export
#' @examples
#' pac_crs_list()[, c("code", "kind", "region")]
#' pac_crs("LAEA_BASIN", "proj")
#' substr(pac_crs("PACGRID:OMERC_TON"), 1, 60)
pac_crs <- function(code, format = c("projjson", "proj", "file")) {
  format <- match.arg(format)
  code <- pac_code(code)
  if (format == "proj") {
    crs <- pac_crs_list()
    return(crs$proj[match(code, crs$code)])
  }
  path <- pac_file("crs", sprintf("PACGRID_%s.json", code))
  if (format == "file") return(path)
  paste(readLines(path, warn = FALSE), collapse = "\n")
}

#' @rdname pac_crs
#' @export
pac_crs_list <- function() {
  utils::read.csv(pac_file("extdata", "pacgrid-crs.csv"), stringsAsFactors = FALSE)
}

pac_code <- function(code) {
  stopifnot(is.character(code), length(code) == 1L)
  code <- sub("^PACGRID:", "", toupper(code))
  known <- pac_crs_list()$code
  if (!code %in% known) {
    stop("unknown PACGRID code '", code, "'; see pac_crs_list()", call. = FALSE)
  }
  code
}

#' A PROJ auxiliary database for PACGRID names
#'
#' With this database on `PROJ_AUX_DB`, names such as `PACGRID:LAEA_BASIN`
#' resolve anywhere PROJ does: GDAL `-t_srs`, `gdalsrsinfo`, `projinfo`,
#' gdalraster, sf, terra and pyproj.
#'
#' PROJ accepts an auxiliary database only if its layout version matches the
#' PROJ that reads it, so the database is built here against your own
#' `proj.db` rather than shipped. The rows come from the package's
#' `proj/pacgrid.sql`. Python users can do the same with
#' `inst/python/pacgrid_proj_db.py` (standard library only).
#'
#' `pac_use_proj_db()` builds the database if needed and adds it to
#' `PROJ_AUX_DB`. PROJ reads that variable when a context first opens its
#' database, so call it before the first CRS operation of the session (or
#' set `PROJ_AUX_DB` in `.Renviron`).
#'
#' @param proj_db path to the `proj.db` of the PROJ that will read the
#'   database. The default looks in `PROJ_DATA` and `PROJ_LIB`, then asks
#'   gdalraster or sf for their PROJ search paths, then tries common install
#'   locations.
#' @param path where to write the database.
#' @param overwrite rebuild even if `path` exists.
#' @return The path to the database, invisibly for `pac_use_proj_db()`.
#' @export
#' @examples
#' if (requireNamespace("RSQLite", quietly = TRUE) &&
#'     nzchar(pacgrid:::find_proj_db())) {
#'   db <- pac_proj_db(path = tempfile(fileext = ".db"))
#'   file.exists(db)
#' }
pac_proj_db <- function(proj_db = find_proj_db(),
                        path = file.path(tools::R_user_dir("pacgrid", "cache"), "pacgrid.db"),
                        overwrite = FALSE) {
  if (file.exists(path) && !overwrite) return(path)
  if (!requireNamespace("RSQLite", quietly = TRUE) ||
      !requireNamespace("DBI", quietly = TRUE)) {
    stop("pac_proj_db() needs the RSQLite package", call. = FALSE)
  }
  if (!nzchar(proj_db) || !file.exists(proj_db)) {
    stop("cannot find proj.db; give its path as 'proj_db'", call. = FALSE)
  }
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  src <- DBI::dbConnect(RSQLite::SQLite(), proj_db, flags = RSQLite::SQLITE_RO)
  on.exit(DBI::dbDisconnect(src), add = TRUE)
  schema <- DBI::dbGetQuery(src, paste(
    "SELECT sql FROM sqlite_master WHERE type IN ('table', 'view', 'trigger')",
    "AND name NOT LIKE 'sqlite_%' AND sql IS NOT NULL",
    "AND NOT (type = 'trigger' AND sql LIKE '%RAISE(%')",
    "ORDER BY CASE type WHEN 'table' THEN 0 WHEN 'view' THEN 1 ELSE 2 END"))$sql
  layout <- DBI::dbGetQuery(src, paste(
    "SELECT key, value FROM metadata",
    "WHERE key LIKE 'DATABASE.LAYOUT.VERSION.%'"))
  if (file.exists(path)) unlink(path)
  con <- DBI::dbConnect(RSQLite::SQLite(), path)
  on.exit(DBI::dbDisconnect(con), add = TRUE, after = FALSE)
  for (s in schema) DBI::dbExecute(con, s)
  DBI::dbWriteTable(con, "metadata", layout, append = TRUE)
  sql <- readLines(pac_file("proj", "pacgrid.sql"), warn = FALSE)
  sql <- sql[grepl("^INSERT", sql)]
  DBI::dbWithTransaction(con, for (s in sql) DBI::dbExecute(con, s))
  path
}

#' @rdname pac_proj_db
#' @export
pac_use_proj_db <- function(proj_db = find_proj_db()) {
  path <- pac_proj_db(proj_db = proj_db)
  cur <- Sys.getenv("PROJ_AUX_DB")
  parts <- strsplit(cur, .Platform$path.sep, fixed = TRUE)[[1]]
  if (!path %in% parts) {
    Sys.setenv(PROJ_AUX_DB = paste(c(parts[nzchar(parts)], path),
                                   collapse = .Platform$path.sep))
  }
  invisible(path)
}

find_proj_db <- function() {
  dirs <- character()
  for (env in c("PROJ_DATA", "PROJ_LIB")) {
    v <- Sys.getenv(env)
    if (nzchar(v)) dirs <- c(dirs, strsplit(v, .Platform$path.sep, fixed = TRUE)[[1]])
  }
  if (requireNamespace("gdalraster", quietly = TRUE)) {
    sp <- tryCatch(gdalraster::proj_search_paths(), error = function(e) character())
    dirs <- c(dirs, sp)
  }
  if (requireNamespace("sf", quietly = TRUE)) {
    sp <- tryCatch(sf::sf_proj_search_paths(), error = function(e) character())
    dirs <- c(dirs, sp)
  }
  dirs <- c(dirs, "/usr/share/proj", "/usr/local/share/proj",
            "/opt/homebrew/share/proj", "/opt/local/share/proj")
  cand <- file.path(dirs[nzchar(dirs)], "proj.db")
  hit <- cand[file.exists(cand)]
  if (length(hit)) hit[1L] else ""
}
