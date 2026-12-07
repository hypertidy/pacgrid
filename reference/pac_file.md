# Path to a file shipped with pacgrid

Path to a file shipped with pacgrid

## Usage

``` r
pac_file(...)
```

## Arguments

- ...:

  path components below the installed package root, for example `"crs"`,
  `"extdata"`, `"proj"`, `"tms"`.

## Value

A file path; an error if it does not exist.

## Examples

``` r
pac_file("tms", "PacificLAEABasin.json")
#> [1] "/home/runner/work/_temp/Library/pacgrid/tms/PacificLAEABasin.json"
```
