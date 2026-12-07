# Pacific regions

The Pacific has no single boundary, so regions are a labelled list
rather than a line: each row carries grouping columns, and "Pacific" is
whatever set you filter to. The default set is Oceania in the cultural
sense, Melanesia, Micronesia and Polynesia, which takes in Hawaii,
Easter Island and New Zealand as the corners of Polynesia. Other rows
are kept with labels that leave them out of the default: Norfolk Island,
Clipperton, the Galapagos and Australia. The basin grids
(`lonlat_basin`, `laea_basin`) cover the physical ocean and make no
membership judgement at all.

## Usage

``` r
pac_regions(set = c("oceania", "dep", "all"))
```

## Arguments

- set:

  which regions: `"oceania"` (the default), `"dep"` (Digital Earth
  Pacific countries and territories), or `"all"`.

## Value

A data frame.

## Details

Regions are defined in one table, `data-raw/regions-input.csv`; adding a
region is one row there and a rebuild.

Columns: `region`, `name`, `iso3`, `parent` (the whole, for the Kiribati
island groups), `dep` (a Digital Earth Pacific country or territory),
`oceania` (in the default set), `subregion` (Melanesia, Micronesia,
Polynesia, or empty), `kind` (`island` or `continental`), `sovereign`,
`mrgid` (Marine Regions EEZ v12, semicolon-separated where a region has
several parts), `lon` and `lat` (the EEZ centroid, computed in the basin
equal-area projection so that EEZs split at 180 come out right;
longitude in 0..360), the EEZ bounds `west`, `south`, `east`, `north`
(longitudes in 0..360, so east may exceed 180), `area_km2` (geodesic, of
the EEZ), and the region's PACGRID projections for area (`crs_area`) and
for shape and distance (`crs_shape`).

## Examples

``` r
r <- pac_regions()
table(r$subregion)
#> 
#>  Melanesia Micronesia  Polynesia 
#>          5         15         13 
setdiff(pac_regions("all")$region, r$region)
#> [1] "NFK"     "CPT"     "ECU_GAL" "AUS"    
r[r$region %in% c("FJI", "TON", "USA_HAW"), c("region", "lon", "lat", "crs_shape")]
#>     region   lon   lat             crs_shape
#> 3      FJI 177.7 -17.9     PACGRID:STERE_FJI
#> 21     TON 185.2 -20.2     PACGRID:OMERC_TON
#> 27 USA_HAW 193.9  23.9 PACGRID:OMERC_USA_HAW
```
