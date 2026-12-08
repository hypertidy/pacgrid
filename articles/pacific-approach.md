# Mapping the Pacific

The Pacific holds thousands of islands, from New Guinea to Easter Island
and from Hawaii to Norfolk Island, spread over about a third of the
Earth’s surface. Most of that surface is ocean, the islands are small,
and the 180 degree meridian runs through the middle of it. This article
sets out the approach the pacgrid articles take to mapping it, and the
reasons for it. The other articles work through each kind of data in
detail.

The approach is three rules:

1.  **Read data in the coordinate reference system (CRS) it is stored
    in.** Every source carries its CRS. Fiji’s survey data may come in
    UTM 60 S, Digital Earth Pacific in EPSG:3832, GEBCO in longitude and
    latitude from -180 to 180, OISST from 0 to 360. Each of these is
    correct as it is, so leave it alone.
2.  **Project once, onto a projection centred on the question.** Pick a
    projection for the basin, a country or an island group, and choose
    equal-area or conformal depending on whether you need areas or
    shapes. Then send every source straight to it, with GDAL’s vector
    transform
    ([`gdalraster::g_transform()`](https://firelab.github.io/gdalraster/reference/g_transform.html))
    for vectors and a GDAL warp for rasters.
3.  **Never shift longitudes.** A projection centred in the Pacific puts
    its own edge on the far side of the Earth, so nothing in the Pacific
    crosses a seam, and nothing needs rewriting to 0..360 or rotating
    first.

``` r

library(pacgrid)
library(gdalraster)
library(wk)
library(ximage)
```

## Which Pacific

The Pacific has no single boundary, so pacgrid keeps the ocean and the
regions in it apart. The basin grids are physical: `lonlat_basin` and
`laea_basin` cover the ocean from 120 E to 70 W and from 60 S to 60 N,
with no judgement about who is in. Regions are a labelled list. Each row
of
[`pac_regions()`](https://hypertidy.github.io/pacgrid/reference/pac_regions.md)
says whether it is a Digital Earth Pacific (DEP) country or territory,
whether it is in Oceania, its subregion, and whether it is an island or
a continental region. “Pacific” means whichever set you filter to.

``` r

r <- pac_regions()            # Oceania, the default
all <- pac_regions("all")     # every row
dep <- pac_regions("dep")     # the DEP countries and territories
c(oceania = sum(r$parent == ""), all = sum(all$parent == ""), dep = sum(dep$parent == ""))
#> oceania     all     dep 
#>      30      34      22
setdiff(all$name, r$name)     # rows outside the default set
#> [1] "Norfolk Island"    "Clipperton Island" "Galapagos Islands"
#> [4] "Australia"
table(r$subregion[r$parent == ""])
#> 
#>  Melanesia Micronesia  Polynesia 
#>          5         12         13
```

The default set is Oceania in the cultural sense: Melanesia, Micronesia
and Polynesia, with Hawaii, Easter Island and New Zealand at the corners
of Polynesia. Norfolk Island, Clipperton, the Galapagos and Australia
have rows too, with labels that keep them out of the default.

``` r

top <- r[r$parent == "", ]
range(top$west); range(top$east)
#> [1] 129.5 246.8
#> [1] 137.0 258.4
sum(top$area_km2) / 1e6   # million km2 of EEZ
#> [1] 37.14757
```

Longitudes past 180 are written as 180 to 360 here, so `east` can be
larger than 180. From Palau in the west to Easter Island in the east,
Oceania spans 129 degrees of longitude, about 14,000 km along the
equator. Its EEZs alone cover 37 million km2, nearly five times the land
area of Australia.

## Three scales, three kinds of projection

pacgrid names a projection for each scale of question, all under a
`PACGRID` authority:

``` r

crs <- pac_crs_list()
table(kind = crs$kind, scale = ifelse(crs$region == "BASIN", "basin",
  ifelse(grepl("^(OMERC|STERE)_", crs$code), "island group", "country")))
#>        scale
#> kind    basin country island group
#>   area      1      37            0
#>   shape     0       0            7
```

- **Basin.** `PACGRID:LAEA_BASIN` is a Lambert azimuthal equal-area
  projection centred at 5 S, 180. Use it for maps of the whole region
  and for areas and densities summed across countries.
- **Country or territory.** `PACGRID:LAEA_<region>` is an equal-area
  projection centred on each EEZ. Use it to measure areas of land, reef,
  habitat or sea within one EEZ.
- **Island group.** `PACGRID:STERE_FJI`, `PACGRID:OMERC_TON`, the three
  Kiribati groups and `PACGRID:OMERC_USA_HAW` are conformal projections
  fitted to the islands. They keep shapes and local distances closest to
  true, so use them for detailed maps, distances and image analysis. The
  [island group
  article](https://hypertidy.github.io/pacgrid/articles/island-projections.md)
  explains how they were chosen.

Each region’s area and shape projections are columns of the regions
table:

``` r

r[r$region %in% c("FJI", "TON", "KIR_LIN", "USA_HAW", "NZL"),
  c("region", "name", "crs_area", "crs_shape")]
#>     region                   name             crs_area             crs_shape
#> 3      FJI                   Fiji     PACGRID:LAEA_FJI     PACGRID:STERE_FJI
#> 9  KIR_LIN Kiribati, Line Islands PACGRID:LAEA_KIR_LIN PACGRID:OMERC_KIR_LIN
#> 21     TON                  Tonga     PACGRID:LAEA_TON     PACGRID:OMERC_TON
#> 26     NZL            New Zealand     PACGRID:LAEA_NZL     PACGRID:OMERC_NZL
#> 27 USA_HAW                 Hawaii PACGRID:LAEA_USA_HAW PACGRID:OMERC_USA_HAW
```

## One map of the whole region

The map below is drawn on the `laea_oceania` grid: the basin projection,
cropped to the default region set. It uses Natural Earth land and minor
islands, the DEP copy of the Marine Regions EEZs (which covers the DEP
members), and a marker for every region in `pac_regions("all")`. Each
source is read as it is stored, in longitude and latitude from -180 to
180, and then projected once.

Vector sources are read with gdalraster’s `GDALVector`, and their
geometry comes back as well-known binary (WKB) that wk and gdalraster’s
`g_*()` functions work on directly. Natural Earth stores land in
-180..180, so a spatial filter in longitude and latitude is a polygon in
two parts, one on each side of 180. That is the only point in this
workflow where 180 shows up. The other articles show how to avoid it
altogether for most sources.

``` r

ne <- function(layer) {
  sprintf("/vsicurl/https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_%s.geojson", layer)
}
filter <- "MULTIPOLYGON (((120 -55, 180 -55, 180 45, 120 45, 120 -55)),
                         ((-180 -55, -70 -55, -70 45, -180 45, -180 -55)))"
read_geom <- function(dsn, filter = NULL) {
  lyr <- new(GDALVector, dsn)
  on.exit(lyr$close())
  if (!is.null(filter)) lyr$setSpatialFilter(filter)
  lyr$fetch(-1)$geom
}
land <- c(read_geom(ne("land"), filter), read_geom(ne("minor_islands"), filter))
length(land)
#> [1] 1242
```

``` r

basin <- pac_crs("LAEA_BASIN")
g <- pac_grid("laea_oceania")
frame <- bbox_to_wkt(g$extent)
clip <- function(x) {
  x <- g_intersection(x, rep(frame, length(x)))
  x[!g_is_empty(x)]
}

land_b <- clip(g_make_valid(g_transform(land, "OGC:CRS84", basin)))

lyr <- new(GDALVector, "/vsicurl/https://dep-public-staging.s3.us-west-2.amazonaws.com/aoi/country_boundary_eez.gpkg")
eez <- lyr$fetch(-1)
lyr$close()
eez_b <- g_transform(eez$geom, "OGC:CRS84", basin)
## EEZs that Marine Regions splits at 180 are whole again once projected
union_by <- function(x, by) {
  lapply(split(x, by), function(x) g_unary_union(unclass(as_wkb(wk_collection(wkb(x)))))[[1]])
}
eez_b <- union_by(eez_b, eez$MRGID)

everyone <- all[all$parent == "", ]
pts <- transform_xy(cbind(everyone$lon, everyone$lat), "OGC:CRS84", basin)
type <- ifelse(everyone$dep, 1, ifelse(everyone$oceania, 2, 3))

graticule <- function(lon = seq(120, 280, by = 20), lat = seq(-60, 40, by = 20)) {
  m <- c(lapply(lon, function(x) cbind(x, seq(min(lat), max(lat), by = 0.5))),
         lapply(lat, function(y) cbind(seq(min(lon), max(lon), by = 0.5), y)))
  id <- rep(seq_along(m), vapply(m, nrow, 0L))
  m <- do.call(rbind, m)
  wk_linestring(xy(m[, 1], m[, 2]), feature_id = id)
}
grat <- clip(g_transform(unclass(as_wkb(graticule())), "OGC:CRS84", basin))

par(mar = rep(0, 4), bty = "n", xaxt = "n", yaxt = "n")
plot(wkt(frame), col = "aliceblue", border = NA)
plot(wkb(grat), col = "grey80", add = TRUE)
plot(wkb(eez_b), border = "steelblue", add = TRUE)
plot(wkb(land_b), col = "grey25", border = NA, add = TRUE)
points(pts, pch = c(3, 4, 1)[type], col = "firebrick")
text(pts, labels = everyone$region, pos = 4, cex = 0.6)
legend("bottomright", c("DEP member", "other Oceania", "outside the default set"),
       pch = c(3, 4, 1), col = "firebrick", bty = "n", cex = 0.8)
```

![](pacific-approach_files/figure-html/basin-map-1.png)

Longitudes in `top` run past 180 (Hawaii is at 193.9).
[`transform_xy()`](https://firelab.github.io/gdalraster/reference/transform_xy.html)
accepts them as they are, and so does PROJ in general: a longitude of
200 is the same meridian as -160.

The graticule lines are drawn every 20 degrees, from 120 E to 80 W and
from 60 S to 40 N. No line breaks at 180. The vertical line through Fiji
and Tuvalu is gone too. In the source file, Marine Regions splits those
EEZs at 180, and a union of the projected pieces joins them again.

## How far one projection stretches

A single projection cannot be true everywhere over a third of the globe.
[`pac_distortion()`](https://hypertidy.github.io/pacgrid/reference/pac_distortion.md)
gives the local scale factors of any projection at given places, so you
can check what a projection does to your own data before you commit to
it. Here it runs at the centroid of every region in `pac_regions("all")`
for three choices: the basin projection, the region’s own equal-area
projection, and EPSG:3832 (the Mercator projection that DEP stores its
products in).

``` r

d <- do.call(rbind, lapply(seq_len(nrow(everyone)), function(i) {
  f <- function(crs) pac_distortion(everyone$lon[i], everyone$lat[i], crs)
  b <- f("LAEA_BASIN"); o <- f(everyone$crs_area[i]); m <- f("EPSG:3832")
  data.frame(region = everyone$region[i], lat = everyone$lat[i],
             basin_area = b$area, basin_angle = b$angle,
             own_area = o$area, own_angle = o$angle,
             merc_area = m$area, merc_angle = m$angle)
}))
d[-(1:2)] <- round(d[-(1:2)], 2)
head(d[order(-d$basin_angle), ], 12)
#>     region   lat basin_area basin_angle own_area own_angle merc_area merc_angle
#> 33 ECU_GAL  -0.1          1       38.00        1         0      1.00          0
#> 25 CHL_EAS -26.8          1       24.23        1         0      1.25          0
#> 32     CPT  10.3          1       24.13        1         0      1.03          0
#> 12     PCN -24.6          1       13.21        1         0      1.21          0
#> 13     PLW   6.4          1       10.43        1         0      1.01          0
#> 34     AUS -26.8          1        9.00        1         0      1.25          0
#> 8      MNP  18.2          1        7.46        1         0      1.11          0
#> 5      GUM  12.9          1        7.11        1         0      1.05          0
#> 15     PYF -18.6          1        6.25        1         0      1.11          0
#> 23     NZL -41.9          1        6.13        1         0      1.80          0
#> 24 USA_HAW  23.9          1        4.49        1         0      1.20          0
#> 4      FSM   6.8          1        4.44        1         0      1.01          0
```

The columns answer two questions: how much does the projection change an
area (`*_area`, where 1 is true), and how much does it bend a right
angle (`*_angle`, in degrees)?

- The basin projection gets every area right everywhere, by
  construction. Its shapes are within 2 degrees of true across the
  central Pacific. The error grows with distance from 5 S, 180: 6 to 13
  degrees at New Zealand, Guam, Palau and Pitcairn, and 24 to 38 degrees
  at Easter Island, Clipperton and the Galapagos, which are 7,000 to
  10,000 km from the centre. That is fine for a basin overview and for
  totals. For a map of Easter Island, use the Easter Island projection.
- Each region’s own projection is equal-area too, and at its centre it
  shows no angular error at all.
- EPSG:3832 keeps angles at every point (it is conformal), and pays for
  it in area: it enlarges areas by a factor that depends only on
  latitude, from 1.00 at the equator to 1.8 at the centre of New
  Zealand’s EEZ. That is why pacgrid uses it as the grid for joining DEP
  products, and projects to an equal-area grid before summing areas.
  [`pac_mercator_area_scale()`](https://hypertidy.github.io/pacgrid/reference/pac_mercator_area_scale.md)
  gives the same factor directly:

``` r

round(pac_mercator_area_scale(c(0, -10, -20, -29.1, -41.9)), 3)
#> [1] 1.000 1.031 1.132 1.308 1.800
```

## Adding a region

Japan’s Ogasawara (Bonin) Islands, the Philippines and the coasts of the
Americas all border the same ocean and are not in the table. Leaving
them out is a choice about labels, not about method: a projection for
any other island group needs only its centre.

``` r

bonin <- "+proj=laea +lat_0=27.1 +lon_0=142.2 +datum=WGS84 +units=m +no_defs"
pac_distortion(c(142.2, 141.3), c(27.1, 24.8), bonin)[, c("lon", "lat", "area", "angle")]
#>     lon  lat area      angle
#> 1 142.2 27.1    1 0.00000000
#> 2 141.3 24.8    1 0.02183298
```

In the package source, a new region is one row in
`data-raw/regions-input.csv` and a rebuild. That gives it an equal-area
projection and grid, and a conformal one if asked for.

## The other articles

- [Working across
  180](https://hypertidy.github.io/pacgrid/articles/across-180.md):
  vectors, rasters, bounding boxes and ggplot2 axis labels.
- [Choosing a projection for an island
  group](https://hypertidy.github.io/pacgrid/articles/island-projections.md):
  equal-area or conformal, compact groups and long chains.
- [Land](https://hypertidy.github.io/pacgrid/articles/land.md):
  coastlines, elevation and small islands.
- [Bathymetry](https://hypertidy.github.io/pacgrid/articles/bathymetry.md):
  GEBCO on basin and country grids.
- [Ocean and
  atmosphere](https://hypertidy.github.io/pacgrid/articles/ocean-atmosphere.md):
  gridded products stored in 0..360 and -180..180.
- [Digital Earth
  Pacific](https://hypertidy.github.io/pacgrid/articles/digital-earth-pacific.md):
  the EPSG:3832 tiles and how to put them on other grids.
- [Areas, pixels and
  hexagons](https://hypertidy.github.io/pacgrid/articles/areas.md):
  measuring and summarising.

## Data

- Natural Earth 10 m land and minor islands, public domain,
  <https://www.naturalearthdata.com/>.
- EEZs: Flanders Marine Institute (2023), Maritime Boundaries
  Geodatabase version 12, <https://www.marineregions.org/>, CC BY 4.0,
  as staged by Digital Earth Pacific in `s3://dep-public-staging/aoi/`.
  [`pac_eez_dsn()`](https://hypertidy.github.io/pacgrid/reference/pac_eez_dsn.md)
  gives a request for the same polygons from the Marine Regions web
  feature service.
