#!/usr/bin/env bash
# Extract the EEZs named in data-raw/regions-input.csv from the Marine Regions
# EEZ v12 GeoPackage (World_EEZ_v12_20231025.gpkg, layer eez_v12) into the
# GeoJSON that fit_regions.py reads.
#
#   data-raw/eez_geojson.sh World_EEZ_v12_20231025.gpkg eez.geojson
set -euo pipefail
GPKG="$1"; OUT="$2"
IDS=$(python3 -I -c "
import csv
ids = set()
for r in csv.DictReader(open('data-raw/regions-input.csv')):
    ids.update(int(i) for i in r['mrgid'].split(';'))
print(','.join(str(i) for i in sorted(ids)))")
rm -f "$OUT"
ogr2ogr -f GeoJSON "$OUT" "$GPKG" -lco RFC7946=NO -dialect SQLite -sql \
  "SELECT MRGID, GEONAME AS GeoName, ISO_TER1 AS ISO_Ter1, SOVEREIGN1 AS Sovereign1,
          POL_TYPE AS Pol_type, geom FROM eez_v12 WHERE MRGID IN ($IDS)"
