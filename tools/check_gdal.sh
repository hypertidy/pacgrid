#!/usr/bin/env bash
# Seam and projection checks with the GDAL and PROJ command line tools only.
#
#   tools/check_gdal.sh [workdir]
#
# Builds a synthetic -180..180 global grid whose value is the longitude of
# each cell centre, then checks that:
#   1. one warp onto the lon/lat basin grid (lon_wrap=180) reads both halves;
#   2. the same warp onto PACGRID:LAEA_BASIN works by name (auxiliary
#      database) and by PROJJSON file, with no seam at 180;
#   3. COGs in code-less PACGRID projections keep their full definition;
#   4. a COG can be tiled on the PacificLAEABasin tile matrix set.
# Exits non-zero on the first failure.
set -euo pipefail

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "ok   $*"; }

PKG="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${1:-$(mktemp -d)}"
mkdir -p "$WORK"
cd "$WORK"

PROJ_DB=""
for d in $(projinfo --searchpaths); do
  if [ -f "$d/proj.db" ]; then PROJ_DB="$d/proj.db"; break; fi
done
[ -n "$PROJ_DB" ] || fail "no proj.db on the PROJ search path"
python3 -I "$PKG/inst/python/pacgrid_proj_db.py" "$WORK/pacgrid.db" --proj-db "$PROJ_DB" > /dev/null
export PROJ_AUX_DB="$WORK/pacgrid.db"

# 1 degree global grid, value = longitude of the cell centre
{
  echo "ncols 360"; echo "nrows 180"; echo "xllcorner -180"; echo "yllcorner -90"
  echo "cellsize 1"; echo "NODATA_value -9999"
  awk 'BEGIN { for (r = 0; r < 180; r++) { line = "";
    for (c = 0; c < 360; c++) line = line sprintf("%.1f ", -179.5 + c); print line } }'
} > lon.asc
gdal_translate -q -a_srs EPSG:4326 -ot Float32 lon.asc lon.tif

val() { gdallocationinfo -valonly -geoloc "$1" "$2" "$3" | head -1; }
near() { awk -v a="$1" -v b="$2" -v t="$3" 'BEGIN { d = a - b; if (d < 0) d = -d; exit !(d <= t) }'; }

# 1. lon/lat basin grid, 120 E to 290 E
gdalwarp -q -overwrite -t_srs "+proj=longlat +datum=WGS84 +lon_wrap=180 +type=crs" \
  -te 120 -60 290 60 -tr 0.5 0.5 -r near lon.tif basin_ll.tif
v_w=$(val basin_ll.tif 175.25 -5.25); v_e=$(val basin_ll.tif 185.25 -5.25)
near "$v_w" 175.5 0.01 || fail "lon_wrap grid west of 180: got $v_w"
near "$v_e" -174.5 0.01 || fail "lon_wrap grid east of 180: got $v_e"
pass "lon/lat basin grid reads both halves (175.25 -> $v_w, 185.25 -> $v_e)"

# 2. basin LAEA, by name and by PROJJSON file
gdalwarp -q -overwrite -t_srs PACGRID:LAEA_BASIN -te -1000000 -1000000 1000000 1000000 \
  -tr 10000 10000 -r near lon.tif laea_name.tif
gdalwarp -q -overwrite -t_srs "$(cat "$PKG/inst/crs/PACGRID_LAEA_BASIN.json")" \
  -te -1000000 -1000000 1000000 1000000 -tr 10000 10000 -r near lon.tif laea_file.tif
v_w=$(val laea_name.tif -55000 5000); v_e=$(val laea_name.tif 55000 5000)
near "$v_w" 179.5 0.01 || fail "LAEA west of 180: got $v_w"
near "$v_e" -179.5 0.01 || fail "LAEA east of 180: got $v_e"
nd=$(gdalinfo -stats laea_name.tif | grep -c "STATISTICS_VALID_PERCENT=100" || true)
[ "$nd" -ge 1 ] || fail "LAEA basin warp has empty cells"
cmp -s <(gdalinfo -checksum laea_name.tif | grep Checksum) \
       <(gdalinfo -checksum laea_file.tif | grep Checksum) || fail "name and file give different warps"
pass "PACGRID:LAEA_BASIN by name and by file, whole across 180 ($v_w | $v_e)"

# 3. COGs in code-less projections keep the definition
for code in LAEA_FJI STERE_FJI OMERC_TON OMERC_KIR_GIL OMERC_KIR_LIN; do
  gdalwarp -q -overwrite -of COG -t_srs "PACGRID:$code" -tr 10000 10000 \
    -te -300000 -300000 300000 300000 lon.tif "$code.tif"
  want=$(projinfo -q -o PROJ "PACGRID:$code" | sed 's/ +type=crs//')
  got=$(gdalsrsinfo -o proj4 "$code.tif" | grep -v '^\s*$' | tr -d "'" | sed 's/^ *//; s/ *$//')
  [ "$(echo "$got" | tr ' ' '\n' | sort | tr '\n' ' ')" = \
    "$(echo "$want" | tr ' ' '\n' | sort | tr '\n' ' ')" ] || \
    fail "$code COG round trip: wanted '$want' got '$got'"
  pass "$code COG keeps its definition: $got"
done

# 4. COG tiled on the PacificLAEABasin tile matrix set. GDAL 3.10 and later
# read the CRS as PROJJSON under crs.wkt, as the OGC TMS 2.0 encoding has it;
# older GDAL wants a plain string there, so give those one.
TMS="$PKG/inst/tms/PacificLAEABasin.json"
GV=$(gdal-config --version 2>/dev/null || gdalinfo --version | sed 's/GDAL \([0-9.]*\).*/\1/')
if [ "$(printf '%s\n3.10.0\n' "$GV" | sort -V | head -1)" != "3.10.0" ]; then
  python3 -I -c "import json,sys; t=json.load(open(sys.argv[1])); t['crs']=json.dumps(t['crs']['wkt']); json.dump(t, open('tms_gdal_old.json','w'))" "$TMS"
  TMS=tms_gdal_old.json
fi
gdal_translate -q -of COG -co TILING_SCHEME="$TMS" \
  -co ZOOM_LEVEL=7 laea_name.tif tms.tif
read -r ox ps oy <<< "$(gdalinfo -json tms.tif | python3 -I -c "import json,sys; g=json.load(sys.stdin)['geoTransform']; print(g[0], g[1], g[3])")"
near "$ps" 1024 0.001 || fail "TMS zoom 7 pixel size: got $ps"
# tile corners at zoom 7 fall on multiples of 256 * 1024 m from -2^24
awk -v x="$ox" -v y="$oy" 'BEGIN { t = 262144; h = 16777216;
  rx = (x + h) / t; ry = (h - y) / t; exit !(rx == int(rx) && ry == int(ry)) }' || \
  fail "TMS tile origin not aligned: $ox $oy"
pass "COG on PacificLAEABasin zoom 7: pixel size $ps m, origin ($ox, $oy) on the tile grid"

echo "all GDAL checks passed in $WORK"
