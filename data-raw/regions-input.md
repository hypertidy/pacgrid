# regions-input.csv

The one place regions are defined. Add a row, rerun `fit_regions.py` and
`build_crs.py`, and the region gets its equal-area projection and grid (and a
conformal one if `conformal` is set).

| Column | Meaning |
|---|---|
| region | code; ISO 3166 alpha-3, with a suffix for parts of a country (`KIR_GIL`, `USA_HAW`) |
| name | display name, ASCII |
| iso3 | ISO 3166 alpha-3 of the country or territory (`CPT` is the reserved code for Clipperton) |
| parent | region code of the whole, for parts listed alongside it (the Kiribati groups) |
| dep | a Digital Earth Pacific country or territory (dep-tools `COUNTRIES_AND_CODES`) |
| oceania | in Oceania in the cultural sense, Melanesia, Micronesia and Polynesia: the default set of `pac_regions()` |
| subregion | Melanesia, Micronesia or Polynesia, following UN M49 for countries and territories, and the Polynesian Triangle for Hawaii, Easter Island and New Zealand (which M49 groups with the USA, Chile and "Australia and New Zealand") |
| kind | `island` or `continental` |
| conformal | `omerc` (oblique Mercator along a chain), `stere` (oblique stereographic for a compact group), or empty (the LAEA serves) |
| fit | for a conformal projection: `islands` fits to every island equally (atoll groups), `area` to the coastlines of the largest islands, up to 98 percent of the land (New Zealand: North, South and Stewart Islands) |
| mrgid | Marine Regions EEZ v12 MRGIDs, `;`-separated |

Rows with `oceania = FALSE` are the grey cases kept with labels rather than
left out: Norfolk Island (M49 "Australia and New Zealand"), Clipperton and the
Galapagos (eastern Pacific, outside the three cultural regions), and
Australia (continental). Japan and the Americas have no rows yet; adding one
is a line here.
