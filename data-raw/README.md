# data-raw

How the files in `inst/` were made. Run from the package root.

0. `regions-input.csv` defines the regions, one row each, with their
   grouping labels and Marine Regions MRGIDs (columns in
   `regions-input.md`). `eez_geojson.sh` extracts those EEZs from the Marine
   Regions v12 GeoPackage for step 1.

1. `fit_regions.py` (pyproj, shapely, numpy) writes
   `inst/extdata/pacgrid-regions.csv` and `inst/extdata/pacgrid-crs.csv`:
   region attributes, EEZ centroids and bounds, and the parameters of every
   PACGRID projection.
   - Per-country LAEA: centred on the EEZ centroid, computed in the basin LAEA
     (EEZs split at 180 are whole there), rounded to 0.1 degree.
   - Island-group oblique Mercator (Hotine variant B): the central line runs
     through the mean position of the group's islands along their principal
     axis, azimuth rounded to 0.5 degree and kept in (-90, 90] so that
     `gamma = alpha` gives a grid that is north-up at the centre; the scale
     factor on the line balances the scale error over the islands,
     `k0 = 1 - d^2 / (4 R^2)` with `d` the largest island offset from the line.
   - Island-group stereographic (oblique stereographic, for Fiji, whose
     islands spread about equally in every direction): centred on the mean
     position of the islands, rounded to 0.1 degree, with
     `k0 = 1 - d^2 / (8 R^2)` for `d` the largest island distance from the
     centre, which balances the scale error over the islands.
   - Grid extents: the EEZ in each projection, snapped outward to 10 km; the
     basin grid is the physical box 120 E to 70 W, 60 S to 60 N, and
     `laea_oceania` the extent of the `oceania` regions (written to
     `derived-grids.json` for step 2).

   Inputs: the Marine Regions EEZ v12 release file
   `World_EEZ_v12_20231025.gpkg` (sha256
   7c838438d4e3992d52383024bc0532472929408b659222938e330d0afd679a23), layer
   `eez_v12`, regions selected by MRGID and converted to GeoJSON with
   `ogr2ogr -sql "SELECT MRGID, GEONAME AS GeoName, ISO_TER1 AS ISO_Ter1,
   SOVEREIGN1 AS Sovereign1, POL_TYPE AS Pol_type, geom FROM eez_v12 WHERE
   MRGID IN (...)"`. The marineregions.org download needs a form and the
   build machine could not reach it, so the file came from a byte-identical
   copy in a public GitHub LFS store (same name and size; checksum as above);
   a fresh download from Marine Regions should give the same checksum.
   Island positions: Natural Earth 10 m land and minor islands (public
   domain).

2. `build_crs.py` (pyproj, PROJ `projinfo`) writes the PROJJSON files in
   `inst/crs/`, the auxiliary database rows `inst/proj/pacgrid.sql`,
   `inst/extdata/pacgrid-grids.json` and `inst/tms/PacificLAEABasin.json`.

3. `regions_geoparquet.R` (gdalraster) writes EEZ polygons from Marine Regions
   as GeoParquet in the basin LAEA. Not yet run; see the note in the script.

Marine Regions EEZ data: Flanders Marine Institute (2023). Maritime Boundaries
Geodatabase, version 12. https://www.marineregions.org/ , CC BY 4.0.
