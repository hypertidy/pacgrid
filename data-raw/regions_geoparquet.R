# Build inst/extdata/pacgrid-regions.parquet from Marine Regions directly.
#
# NOT YET RUN: the Marine Regions services were not reachable from the
# machine that wrote this script. Check the layer and field names against
# https://geo.vliz.be/geoserver/MarineRegions/wfs?request=GetCapabilities
# before relying on it.
#
# Writes the EEZ polygons for every pacgrid region, in PACGRID:LAEA_BASIN
# where polygons that Marine Regions splits at 180 are whole, as GeoParquet
# with the full PROJJSON in its geo metadata.

library(pacgrid)
stopifnot(requireNamespace("gdalraster"))

r <- pac_regions()
out <- "inst/extdata/pacgrid-regions.parquet"
tmp <- tempfile(fileext = ".gpkg")

dsn <- pac_eez_dsn(r$region[r$parent == ""], layer = "eez")
crs <- pac_crs("LAEA_BASIN")

# lon/lat polygons split at 180 are reunited by projecting into the basin LAEA
# and dissolving by MRGID
gdalraster::ogr2ogr(dsn, tmp, cl_arg = c("-t_srs", crs, "-nln", "eez",
                                         "-makevalid", "-nlt", "MULTIPOLYGON"))
gdalraster::ogr2ogr(tmp, out, cl_arg = c(
  "-f", "Parquet", "-dialect", "SQLite", "-nln", "pacgrid_regions",
  "-sql", "SELECT mrgid, ST_Union(geom) AS geom FROM eez GROUP BY mrgid",
  "-lco", "COMPRESSION=ZSTD", "-lco", "GEOMETRY_ENCODING=WKB"))

# region attributes join on mrgid: pac_regions() holds them, one region may
# have several MRGIDs (Kiribati)
