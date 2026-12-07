# A PROJ auxiliary database for PACGRID names

With this database on `PROJ_AUX_DB`, names such as `PACGRID:LAEA_BASIN`
resolve anywhere PROJ does: GDAL `-t_srs`, `gdalsrsinfo`, `projinfo`,
gdalraster, sf, terra and pyproj.

## Usage

``` r
pac_proj_db(
  proj_db = find_proj_db(),
  path = file.path(tools::R_user_dir("pacgrid", "cache"), "pacgrid.db"),
  overwrite = FALSE
)

pac_use_proj_db(proj_db = find_proj_db())
```

## Arguments

- proj_db:

  path to the `proj.db` of the PROJ that will read the database. The
  default looks in `PROJ_DATA` and `PROJ_LIB`, then asks gdalraster or
  sf for their PROJ search paths, then tries common install locations.

- path:

  where to write the database.

- overwrite:

  rebuild even if `path` exists.

## Value

The path to the database, invisibly for `pac_use_proj_db()`.

## Details

PROJ accepts an auxiliary database only if its layout version matches
the PROJ that reads it, so the database is built here against your own
`proj.db` rather than shipped. The rows come from the package's
`proj/pacgrid.sql`. Python users can do the same with
`inst/python/pacgrid_proj_db.py` (standard library only).

`pac_use_proj_db()` builds the database if needed and adds it to
`PROJ_AUX_DB`. PROJ reads that variable when a context first opens its
database, so call it before the first CRS operation of the session (or
set `PROJ_AUX_DB` in `.Renviron`).

## Examples

``` r
if (requireNamespace("RSQLite", quietly = TRUE) &&
    nzchar(pacgrid:::find_proj_db())) {
  db <- pac_proj_db(path = tempfile(fileext = ".db"))
  file.exists(db)
}
#> [1] TRUE
```
