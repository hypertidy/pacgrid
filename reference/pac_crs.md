# PACGRID projections

Every PACGRID projection is a full definition (PROJJSON) under the
`PACGRID` authority. None needs an EPSG code: GDAL, PROJ and pyproj read
the definition itself, COGs keep it in their GeoTIFF keys, and
GeoParquet, Zarr and STAC carry it as PROJJSON.

## Usage

``` r
pac_crs(code, format = c("projjson", "proj", "file"))

pac_crs_list()
```

## Arguments

- code:

  a PACGRID code, with or without the `"PACGRID:"` prefix, for example
  `"LAEA_BASIN"`, `"PACGRID:OMERC_TON"`.

- format:

  one of `"projjson"`, `"proj"`, `"file"`.

## Value

`pac_crs()`: a character string. `pac_crs_list()`: a data frame with the
code, name, kind (`area` for equal-area, `shape` for conformal), region,
PROJ string, area of use in longitude and latitude (east may exceed
180), and the default grid extent in metres.

## Details

`pac_crs_list()` lists them. `pac_crs()` returns one definition, as
PROJJSON text (accepted directly by GDAL `-t_srs`, `gdalraster`,
`pyproj` and
[`sf::st_crs()`](https://r-spatial.github.io/sf/reference/st_crs.html)),
as a PROJ string (for clients such as proj4js), or as the path to its
PROJJSON file.

## Examples

``` r
pac_crs_list()[, c("code", "kind", "region")]
#>             code  kind  region
#> 1     LAEA_BASIN  area   BASIN
#> 2       LAEA_ASM  area     ASM
#> 3       LAEA_COK  area     COK
#> 4       LAEA_FJI  area     FJI
#> 5      STERE_FJI shape     FJI
#> 6       LAEA_FSM  area     FSM
#> 7       LAEA_GUM  area     GUM
#> 8       LAEA_KIR  area     KIR
#> 9   LAEA_KIR_GIL  area KIR_GIL
#> 10 OMERC_KIR_GIL shape KIR_GIL
#> 11  LAEA_KIR_PHX  area KIR_PHX
#> 12 OMERC_KIR_PHX shape KIR_PHX
#> 13  LAEA_KIR_LIN  area KIR_LIN
#> 14 OMERC_KIR_LIN shape KIR_LIN
#> 15      LAEA_MHL  area     MHL
#> 16      LAEA_MNP  area     MNP
#> 17      LAEA_NCL  area     NCL
#> 18      LAEA_NIU  area     NIU
#> 19      LAEA_NRU  area     NRU
#> 20      LAEA_PCN  area     PCN
#> 21      LAEA_PLW  area     PLW
#> 22      LAEA_PNG  area     PNG
#> 23      LAEA_PYF  area     PYF
#> 24      LAEA_SLB  area     SLB
#> 25      LAEA_TKL  area     TKL
#> 26      LAEA_TON  area     TON
#> 27     OMERC_TON shape     TON
#> 28      LAEA_TUV  area     TUV
#> 29      LAEA_VUT  area     VUT
#> 30      LAEA_WLF  area     WLF
#> 31      LAEA_WSM  area     WSM
#> 32      LAEA_NZL  area     NZL
#> 33     OMERC_NZL shape     NZL
#> 34  LAEA_USA_HAW  area USA_HAW
#> 35 OMERC_USA_HAW shape USA_HAW
#> 36  LAEA_CHL_EAS  area CHL_EAS
#> 37  LAEA_UMI_JNS  area UMI_JNS
#> 38  LAEA_UMI_PLM  area UMI_PLM
#> 39  LAEA_UMI_JRV  area UMI_JRV
#> 40  LAEA_UMI_HWB  area UMI_HWB
#> 41  LAEA_UMI_WAK  area UMI_WAK
#> 42      LAEA_NFK  area     NFK
#> 43      LAEA_CPT  area     CPT
#> 44  LAEA_ECU_GAL  area ECU_GAL
#> 45      LAEA_AUS  area     AUS
pac_crs("LAEA_BASIN", "proj")
#> [1] "+proj=laea +lat_0=-5 +lon_0=180 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs"
substr(pac_crs("PACGRID:OMERC_TON"), 1, 60)
#> [1] "{\n  \"$schema\": \"https://proj.org/schemas/v0.7/projjson.schem"
```
