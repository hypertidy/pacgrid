# data-raw

How the files in `inst/` were made. Run from the package root.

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
   - Grid extents: the EEZ in each projection, snapped outward to 10 km.

   Inputs used for 0.0.1: Marine Regions EEZ v12 polygons (including land
   masses) for the DEP countries, read from the copy Digital Earth Pacific
   stages at `s3://dep-public-staging/aoi/country_boundary_eez.gpkg` because
   the Marine Regions services were not reachable from the build machine;
   island positions from Natural Earth 10 m land and minor islands (public
   domain). Rerunning against Marine Regions directly should give the same
   rounded numbers; any change shows up as a diff in the two CSV files.

2. `build_crs.py` (pyproj, PROJ `projinfo`) writes the PROJJSON files in
   `inst/crs/`, the auxiliary database rows `inst/proj/pacgrid.sql`,
   `inst/extdata/pacgrid-grids.json` and `inst/tms/PacificLAEABasin.json`.

3. `regions_geoparquet.R` (gdalraster) writes EEZ polygons from Marine Regions
   as GeoParquet in the basin LAEA. Not yet run; see the note in the script.

Marine Regions EEZ data: Flanders Marine Institute (2023). Maritime Boundaries
Geodatabase, version 12. https://www.marineregions.org/ , CC BY 4.0.
