# Choosing a projection for an island group

Every flat map changes something. A projection can keep areas true
(equal-area) or keep angles and local shapes true (conformal), but not
both. Its errors grow with distance from where it is centred. For a
group of islands, the choice comes down to three questions: is the map
for areas or for shapes, where are the islands, and how are they
arranged? This article answers them for Fiji, Tonga, Kiribati and Hawaii
with numbers, and then fits a projection for a group that pacgrid does
not list.

``` r

library(pacgrid)
library(gdalraster)
library(wk)
```

## Equal-area or conformal

[`pac_distortion()`](https://hypertidy.github.io/pacgrid/reference/pac_distortion.md)
gives a projection’s local scale at any point. Here it is at Nuku’alofa,
Tonga, for Tonga’s equal-area projection and for its conformal one:

``` r

p <- c(-175.2, -21.1)
rbind(LAEA_TON  = pac_distortion(p[1], p[2], "LAEA_TON"),
      OMERC_TON = pac_distortion(p[1], p[2], "OMERC_TON"))[, -(1:2)]
#>                   h         k      area scale_max scale_min        angle
#> LAEA_TON  0.9999632 1.0000368 1.0000000 1.0000478 0.9999522 5.473000e-03
#> OMERC_TON 0.9998014 0.9998014 0.9996029 0.9998014 0.9998014 8.539432e-07
```

In the equal-area projection, the scale along the meridian (`h`) and
along the parallel (`k`) differ by the same small amount in opposite
directions, so area (`area`) is exactly 1 and a right angle bends by a
fraction of a degree (`angle`). In the conformal projection, `h` equals
`k`, so there is no angular error, and the scale is within a few parts
in ten thousand of 1.

Which matters depends on the job:

- **Areas** (land cover, reef or mangrove extent, population density,
  any sum of pixels): use an equal-area projection. Its error is zero
  for areas everywhere, and it never needs a correction.
- **Shapes, distances and directions** (detailed maps, distances between
  islands, buffers, image texture and object detection): use a conformal
  projection fitted to the islands. Each point has a single scale, and
  that scale stays very close to 1 where the islands are.

Every pacgrid region has both, in the `crs_area` and `crs_shape` columns
of
[`pac_regions()`](https://hypertidy.github.io/pacgrid/reference/pac_regions.md).
For most regions `crs_shape` is the equal-area projection too, because a
compact group is small enough that the difference is negligible. These
groups get a conformal projection of their own:

``` r

r <- pac_regions()
grp <- r[r$crs_shape != r$crs_area, c("region", "name", "crs_area", "crs_shape")]
grp
#>     region                      name             crs_area             crs_shape
#> 3      FJI                      Fiji     PACGRID:LAEA_FJI     PACGRID:STERE_FJI
#> 7  KIR_GIL Kiribati, Gilbert Islands PACGRID:LAEA_KIR_GIL PACGRID:OMERC_KIR_GIL
#> 8  KIR_PHX Kiribati, Phoenix Islands PACGRID:LAEA_KIR_PHX PACGRID:OMERC_KIR_PHX
#> 9  KIR_LIN    Kiribati, Line Islands PACGRID:LAEA_KIR_LIN PACGRID:OMERC_KIR_LIN
#> 21     TON                     Tonga     PACGRID:LAEA_TON     PACGRID:OMERC_TON
#> 26     NZL               New Zealand     PACGRID:LAEA_NZL     PACGRID:OMERC_NZL
#> 27 USA_HAW                    Hawaii PACGRID:LAEA_USA_HAW PACGRID:OMERC_USA_HAW
```

## Where the islands are

To measure a projection over a group, take the points that matter, which
here are the islands. Natural Earth’s land and minor islands, read with
gdalraster’s `GDALVector` and a spatial filter in two parts either side
of 180, give one point per island:

``` r

ne <- function(layer) {
  sprintf("/vsicurl/https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_%s.geojson", layer)
}
filter <- "MULTIPOLYGON (((160 -55, 180 -55, 180 35, 160 35, 160 -55)),
                         ((-180 -55, -135 -55, -135 35, -180 35, -180 -55)))"
read_geom <- function(dsn, filter) {
  lyr <- new(GDALVector, dsn)
  on.exit(lyr$close())
  lyr$setSpatialFilter(filter)
  lyr$fetch(-1)$geom
}
land <- c(read_geom(ne("land"), filter), read_geom(ne("minor_islands"), filter))
basin <- pac_crs("LAEA_BASIN")
## union everything in the basin projection, then split into single polygons
geom <- g_unary_union(unclass(as_wkb(wk_collection(wkb(g_make_valid(
  g_transform(land, "OGC:CRS84", basin)))))))
geom <- unclass(as_wkb(wk_flatten(wkb(geom))))
cen <- g_centroid(geom)
xy <- transform_xy(cen, basin, "OGC:CRS84")
isl <- data.frame(area_km2 = g_area(geom) / 1e6,
                  lon = xy[, 1] %% 360,   # 0..360, so a group across 180 keeps one range
                  lat = xy[, 2], x = cen[, 1], y = cen[, 2])
isl$geom <- geom
nrow(isl)
#> [1] 6849
```

The islands of a group are those inside its EEZ. The Digital Earth
Pacific copy of the Marine Regions EEZs covers the DEP members. EEZs
exclude land, so fill their holes first. Hawaii and New Zealand are not
DEP members, so their islands are taken here from boxes: Hawaii between
18 N and 29 N and between 178 W and 154 W, New Zealand’s North, South
and Stewart Islands between 48 S and 34 S and between 166 E and 179 E
(`pac_eez_dsn(c("USA_HAW", "NZL"))` gives a request for their EEZs from
Marine Regions).

``` r

lyr <- new(GDALVector, "/vsicurl/https://dep-public-staging.s3.us-west-2.amazonaws.com/aoi/country_boundary_eez.gpkg")
lyr$setAttributeFilter("Pol_type = '200NM'")
eez <- lyr$fetch(-1)
lyr$close()
eez$geom <- g_transform(eez$geom, "OGC:CRS84", basin)
## keep only the outer ring of each polygon
fill <- function(x) {
  co <- wk_coords(wk_flatten(wkb(x)))
  outer <- co$ring_id == ave(co$ring_id, co$feature_id, FUN = min)
  filled <- wk_polygon(xy(co$x[outer], co$y[outer]), feature_id = co$feature_id[outer])
  g_unary_union(unclass(as_wkb(wk_collection(filled))))
}
pts <- unclass(as_wkb(xy(isl$x, isl$y)))
members <- lapply(setNames(nm = grp$region), function(g) {
  if (g == "USA_HAW") return(isl[isl$lat > 18 & isl$lat < 29 & isl$lon > 182 & isl$lon < 206, ])
  if (g == "NZL") return(isl[isl$lat > -48 & isl$lat < -34 & isl$lon > 166 & isl$lon < 179, ])
  ids <- strsplit(r$mrgid[r$region == g], ";")[[1]]
  area <- fill(eez$geom[eez$MRGID %in% ids])
  isl[g_within(pts, rep(area, length(pts))), ]
})
sapply(members, nrow)
#>     FJI KIR_GIL KIR_PHX KIR_LIN     TON     NZL USA_HAW 
#>      42      27       7       9      15      29      41
```

## How each choice does over the islands

For each group, this is the largest departure of the scale from 1, in
percent, at any of its islands. It is shown for four projections:
EPSG:3832 (the Digital Earth Pacific storage grid), the basin equal-area
projection, the group’s own equal-area projection, and its conformal
projection. For the equal-area projections it is the larger of the two
departures (`scale_max` and `scale_min`).

``` r

worst <- function(m, crs) {
  d <- pac_distortion(m$lon, m$lat, crs)
  round(100 * max(abs(d$scale_max - 1), abs(d$scale_min - 1)), 2)
}
tab <- do.call(rbind, lapply(names(members), function(g) {
  m <- members[[g]]
  data.frame(group = g, islands = nrow(m),
             span_km = round(max(dist(cbind(m$x, m$y))) / 1e3),
             epsg3832 = worst(m, "EPSG:3832"),
             basin_laea = worst(m, "LAEA_BASIN"),
             own_laea = worst(m, grp$crs_area[grp$region == g]),
             conformal = worst(m, grp$crs_shape[grp$region == g]))
}))
tab
#>     group islands span_km epsg3832 basin_laea own_laea conformal
#> 1     FJI      42    1043     7.57       1.18     0.11      0.14
#> 2 KIR_GIL      27     831     0.15       0.48     0.07      0.11
#> 3 KIR_PHX       7     419     0.33       0.31     0.02      0.01
#> 4 KIR_LIN       9    2052     2.01       3.51     0.39      0.03
#> 5     TON      15     762     8.06       1.21     0.08      0.03
#> 6     NZL      29    1426    46.98       7.72     0.25      0.09
#> 7 USA_HAW      41    2510    13.39       4.76     0.47      0.01
```

Read across a row. EPSG:3832 is conformal, but its scale is true only on
the equator, so at Fiji, Tonga and Hawaii (16 to 28 degrees from the
equator) every distance is 8 to 13 percent too long. The basin
projection is equal-area and centred at 5 S, 180. It does well near its
centre and less well at Hawaii and the Line Islands, where the error is
3 to 5 percent. A projection centred on the group brings the error down
to half a percent or less, which is smaller than the error in most
island outlines at these scales.

New Zealand’s main islands reach 47 S, where EPSG:3832 makes distances
half as long again as they are, and even the basin projection is off by
nearly 8 percent. New Zealand’s outlying islands, from the Kermadecs to
Campbell Island, are better served by its equal-area projection than by
the oblique Mercator, which is fitted to the main islands.

The fitted conformal projections do best where the islands lie along a
line (Tonga, the Line Islands, Hawaii, New Zealand), because an oblique
Mercator is true along a whole line, not only at a point. For the
compact Fiji group and the Gilberts, the equal-area projection’s larger
scale is slightly closer to 1. Its two scales still differ, though, so
shapes bend slightly, while the conformal projection keeps one scale at
each point.

## Compact groups and long chains

A conformal projection is true at a point (stereographic) or along a
line (oblique Mercator, transverse Mercator), and its error grows with
distance from that point or line. So the shape of the group decides the
projection:

- **Compact groups** spread about equally in every direction, like Fiji.
  Use an oblique stereographic centred on the islands. pacgrid’s
  `STERE_FJI` is centred on the mean position of Fiji’s islands.
- **Chains** are much longer than they are wide, like Tonga, the
  Gilbert, Phoenix and Line Islands, Hawaii, and New Zealand. Use an
  oblique Mercator whose central line runs along the chain. The fit is
  the azimuth of the islands’ principal axis, with the scale on the line
  set a little under 1 so that the error is balanced over the islands.

``` r

draw <- function(g, title) {
  gr <- pac_grid(g)
  m <- members[[toupper(sub("^(omerc|stere)_", "", g))]]
  geom <- g_transform(m$geom, basin, gr$wkt)
  plot(wkt(bbox_to_wkt(gr$extent)), border = "grey70")
  title(title)
  plot(wkb(geom), col = "grey20", border = "grey20", add = TRUE)
  ## a dot per island, so that small atolls are visible
  points(g_centroid(geom), pch = 20, cex = 0.4, col = "firebrick")
}
op <- par(mfrow = c(1, 2), mar = c(2.5, 3, 2, 1), cex.axis = 0.7)
draw("omerc_ton", "Tonga, PACGRID:OMERC_TON")
draw("omerc_usa_haw", "Hawaii, PACGRID:OMERC_USA_HAW")
```

![](island-projections_files/figure-html/chains-1.png)

``` r

par(op)
```

Both maps are north-up at their centre, and their axes are in metres.
Each grid’s extent is the group’s EEZ in that projection, and the chain
runs diagonally because the projection’s line follows the islands.

## Kiribati: one country, three groups

Kiribati’s three island groups are thousands of kilometres apart. One
equal-area projection serves the whole country (`LAEA_KIR`), and each
group has a conformal projection for detailed work:

``` r

kir <- r[r$parent == "KIR" | r$region == "KIR", c("region", "lon", "lat", "crs_area", "crs_shape")]
kir
#>    region   lon  lat             crs_area             crs_shape
#> 6     KIR 191.7 -2.9     PACGRID:LAEA_KIR      PACGRID:LAEA_KIR
#> 7 KIR_GIL 173.9 -0.3 PACGRID:LAEA_KIR_GIL PACGRID:OMERC_KIR_GIL
#> 8 KIR_PHX 187.5 -3.7 PACGRID:LAEA_KIR_PHX PACGRID:OMERC_KIR_PHX
#> 9 KIR_LIN 205.1 -3.8 PACGRID:LAEA_KIR_LIN PACGRID:OMERC_KIR_LIN
round(sapply(c("KIR_GIL", "KIR_PHX", "KIR_LIN"), function(g)
  worst(members[[g]], "LAEA_KIR")), 2)   # the country projection at each group
#> KIR_GIL KIR_PHX KIR_LIN 
#>    1.91    0.16    1.44
```

On the country projection the outer groups have scale errors of up to 2
percent. That is fine for areas, because the projection is equal-area,
but it is too large for distances or detailed maps. Use each group’s own
projection for those.

## A projection for a group pacgrid does not list

The Marquesas Islands are one group within French Polynesia, which has a
single equal-area projection for its whole EEZ. To fit a stereographic
for the Marquesas, take the islands, put their centre at their mean
position (in an equal-area projection, so that the mean is a fair one),
and set the scale factor at the centre so that the error is balanced
between the centre and the farthest island: `k0 = 1 - d^2 / (8 R^2)` for
the largest distance `d` from the centre.

``` r

mq <- isl[isl$lon > 219 & isl$lon < 222 & isl$lat > -11 & isl$lat < -7.5, ]
nrow(mq)
#> [1] 7
pyf <- pac_crs("LAEA_PYF")
cen <- g_centroid(g_transform(mq$geom, basin, pyf))
mid <- transform_xy(matrix(colMeans(cen), 1), pyf, "OGC:CRS84")
d <- max(sqrt(rowSums(sweep(cen, 2, colMeans(cen))^2)))
R <- 6371008.8
k0 <- 1 - d^2 / (8 * R^2)
marq <- sprintf("+proj=stere +lat_0=%.2f +lon_0=%.2f +k=%.7f +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs",
                mid[2], mid[1], k0)
marq
#> [1] "+proj=stere +lat_0=-9.33 +lon_0=-139.62 +k=0.9998878 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs"
ll <- transform_xy(cen, pyf, "OGC:CRS84")
m <- data.frame(lon = ll[, 1], lat = ll[, 2])
c(islands = nrow(m), radius_km = round(d / 1e3),
  pyf_laea = worst(m, "LAEA_PYF"), marquesas_stere = worst(m, marq))
#>         islands       radius_km        pyf_laea marquesas_stere 
#>            7.00          191.00            0.46            0.01
```

A PROJ string like this is a complete definition. It can be written into
a GeoTIFF, GeoParquet or STAC record as WKT or PROJJSON
(`gdalraster::srs_to_wkt(marq)`), and any GDAL, PROJ or pyproj reader
will understand it without a registered code.

## How the pacgrid projections were fitted

`data-raw/fit_regions.py` in the package source holds the fitting code
for every PACGRID projection: centres from EEZ centroids taken in the
basin projection, oblique Mercator azimuths from the islands’ principal
axis, and scale factors balanced over the islands. `data-raw/README.md`
lists the inputs.
