# Named Pacific grids

A grid is a CRS, an extent and a resolution. The definitions live in
`extdata/pacgrid-grids.json`, which Python and web code read directly.

## Usage

``` r
pac_grid(name, res = NULL, extent = NULL)

pac_grids()
```

## Arguments

- name:

  grid name, see `pac_grids()`.

- res:

  resolution in CRS units, length 1 or 2; the default is the grid's own.
  The extent keeps its top-left corner and grows to a whole number of
  cells.

- extent:

  optional `c(xmin, ymin, xmax, ymax)` in grid CRS units to replace the
  default extent; it is snapped outward to the grid's cells, relative to
  the default extent's top-left corner.

## Value

`pac_grids()`: a data frame of grid names, CRS and kind. `pac_grid()`: a
list with `name`, `crs` (an identifier such as `"PACGRID:LAEA_FJI"` or
`"EPSG:3832"`), `wkt` (a CRS definition any GDAL accepts without the
PACGRID database: PROJJSON text, or a PROJ string for the lon/lat grid),
`extent`, `resolution` and `dimension` (columns, rows).

## Details

- `dep_3832`: the Digital Earth Pacific join grid, EPSG:3832 with the
  dep-tools 96 km tiling (see
  [`pac_tiles()`](https://hypertidy.github.io/pacgrid/reference/pac_tiles.md)).

- `lonlat_basin`: the physical Pacific in longitude and latitude, 120 E
  to 290 E (70 W; longitudes past 180, `+lon_wrap=180`), 60 S to 60 N.

- `laea_basin`: the same ocean on the Lambert azimuthal equal-area
  centred at 5 S, 180.

- `laea_oceania`: the default region set (Melanesia, Micronesia,
  Polynesia; see
  [`pac_regions()`](https://hypertidy.github.io/pacgrid/reference/pac_regions.md))
  on the same projection.

- `laea_<region>`: equal-area per country or territory, centred on its
  EEZ, extent covering the EEZ.

- `omerc_<region>`: oblique Mercator along an island chain's axis
  (Tonga, Hawaii, New Zealand, and the Gilbert, Phoenix and Line groups
  of Kiribati).

- `stere_fji`: oblique stereographic centred on Fiji, whose islands
  spread about equally in every direction.

## Examples

``` r
pac_grids()
#>             name                                                         crs
#> 1       dep_3832                                                   EPSG:3832
#> 2   lonlat_basin +proj=longlat +datum=WGS84 +lon_wrap=180 +no_defs +type=crs
#> 3     laea_basin                                          PACGRID:LAEA_BASIN
#> 4   laea_oceania                                          PACGRID:LAEA_BASIN
#> 5       laea_asm                                            PACGRID:LAEA_ASM
#> 6       laea_cok                                            PACGRID:LAEA_COK
#> 7       laea_fji                                            PACGRID:LAEA_FJI
#> 8      stere_fji                                           PACGRID:STERE_FJI
#> 9       laea_fsm                                            PACGRID:LAEA_FSM
#> 10      laea_gum                                            PACGRID:LAEA_GUM
#> 11      laea_kir                                            PACGRID:LAEA_KIR
#> 12  laea_kir_gil                                        PACGRID:LAEA_KIR_GIL
#> 13 omerc_kir_gil                                       PACGRID:OMERC_KIR_GIL
#> 14  laea_kir_phx                                        PACGRID:LAEA_KIR_PHX
#> 15 omerc_kir_phx                                       PACGRID:OMERC_KIR_PHX
#> 16  laea_kir_lin                                        PACGRID:LAEA_KIR_LIN
#> 17 omerc_kir_lin                                       PACGRID:OMERC_KIR_LIN
#> 18      laea_mhl                                            PACGRID:LAEA_MHL
#> 19      laea_mnp                                            PACGRID:LAEA_MNP
#> 20      laea_ncl                                            PACGRID:LAEA_NCL
#> 21      laea_niu                                            PACGRID:LAEA_NIU
#> 22      laea_nru                                            PACGRID:LAEA_NRU
#> 23      laea_pcn                                            PACGRID:LAEA_PCN
#> 24      laea_plw                                            PACGRID:LAEA_PLW
#> 25      laea_png                                            PACGRID:LAEA_PNG
#> 26      laea_pyf                                            PACGRID:LAEA_PYF
#> 27      laea_slb                                            PACGRID:LAEA_SLB
#> 28      laea_tkl                                            PACGRID:LAEA_TKL
#> 29      laea_ton                                            PACGRID:LAEA_TON
#> 30     omerc_ton                                           PACGRID:OMERC_TON
#> 31      laea_tuv                                            PACGRID:LAEA_TUV
#> 32      laea_vut                                            PACGRID:LAEA_VUT
#> 33      laea_wlf                                            PACGRID:LAEA_WLF
#> 34      laea_wsm                                            PACGRID:LAEA_WSM
#> 35      laea_nzl                                            PACGRID:LAEA_NZL
#> 36     omerc_nzl                                           PACGRID:OMERC_NZL
#> 37  laea_usa_haw                                        PACGRID:LAEA_USA_HAW
#> 38 omerc_usa_haw                                       PACGRID:OMERC_USA_HAW
#> 39  laea_chl_eas                                        PACGRID:LAEA_CHL_EAS
#> 40  laea_umi_jns                                        PACGRID:LAEA_UMI_JNS
#> 41  laea_umi_plm                                        PACGRID:LAEA_UMI_PLM
#> 42  laea_umi_jrv                                        PACGRID:LAEA_UMI_JRV
#> 43  laea_umi_hwb                                        PACGRID:LAEA_UMI_HWB
#> 44  laea_umi_wak                                        PACGRID:LAEA_UMI_WAK
#> 45      laea_nfk                                            PACGRID:LAEA_NFK
#> 46      laea_cpt                                            PACGRID:LAEA_CPT
#> 47  laea_ecu_gal                                        PACGRID:LAEA_ECU_GAL
#> 48      laea_aus                                            PACGRID:LAEA_AUS
#>           kind  region
#> 1         join   BASIN
#> 2  interchange   BASIN
#> 3         area   BASIN
#> 4         area OCEANIA
#> 5         area     ASM
#> 6         area     COK
#> 7         area     FJI
#> 8        shape     FJI
#> 9         area     FSM
#> 10        area     GUM
#> 11        area     KIR
#> 12        area KIR_GIL
#> 13       shape KIR_GIL
#> 14        area KIR_PHX
#> 15       shape KIR_PHX
#> 16        area KIR_LIN
#> 17       shape KIR_LIN
#> 18        area     MHL
#> 19        area     MNP
#> 20        area     NCL
#> 21        area     NIU
#> 22        area     NRU
#> 23        area     PCN
#> 24        area     PLW
#> 25        area     PNG
#> 26        area     PYF
#> 27        area     SLB
#> 28        area     TKL
#> 29        area     TON
#> 30       shape     TON
#> 31        area     TUV
#> 32        area     VUT
#> 33        area     WLF
#> 34        area     WSM
#> 35        area     NZL
#> 36       shape     NZL
#> 37        area USA_HAW
#> 38       shape USA_HAW
#> 39        area CHL_EAS
#> 40        area UMI_JNS
#> 41        area UMI_PLM
#> 42        area UMI_JRV
#> 43        area UMI_HWB
#> 44        area UMI_WAK
#> 45        area     NFK
#> 46        area     CPT
#> 47        area ECU_GAL
#> 48        area     AUS
g <- pac_grid("laea_fji", res = 500)
g$dimension
#> [1] 2340 3400
pac_grid("lonlat_basin")$extent
#> [1] 120 -60 290  60
```
