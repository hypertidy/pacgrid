# Area scale of a Mercator projection

On a Mercator projection (such as EPSG:3832) a small area on the ground
appears `pac_mercator_area_scale(lat)` times larger on the map, whatever
the longitude: the square of the point scale factor
`sqrt(1 - e^2 sin^2(lat)) / cos(lat)` on the WGS 84 ellipsoid. Areas
summed from Mercator pixels are too large by this factor; an equal-area
grid such as `laea_basin` has a factor of exactly 1 everywhere.

## Usage

``` r
pac_mercator_area_scale(lat)
```

## Arguments

- lat:

  latitude in degrees.

## Value

The area scale factor (1 at the equator).

## Examples

``` r
# southern edge of the DEP tile grid, Fiji, Tonga, Pitcairn, the equator
round(pac_mercator_area_scale(c(-28, -17.9, -20.2, -24.6, 0)), 3)
#> [1] 1.281 1.104 1.134 1.208 1.000
```
