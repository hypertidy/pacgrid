"""Build the PACGRID PROJ auxiliary database against a given proj.db.

PROJ only accepts an auxiliary database whose layout version matches its
own proj.db, so the database is built where it is used: the schema is
copied (without the EPSG consistency triggers) from the reader's proj.db
and the pacgrid rows in pacgrid.sql are inserted.

Standard library only. With pyproj installed the proj.db defaults to
pyproj's own copy.

  python3 pacgrid_proj_db.py OUT.db [--sql pacgrid.sql] [--proj-db proj.db]

then set PROJ_AUX_DB=OUT.db before PROJ is first used, and names such as
PACGRID:LAEA_BASIN resolve in PROJ, GDAL and pyproj.
"""

import argparse
import os
import sqlite3


def default_proj_db():
    try:
        import pyproj
        return os.path.join(pyproj.datadir.get_data_dir(), "proj.db")
    except Exception:
        pass
    for env in ("PROJ_DATA", "PROJ_LIB"):
        if os.environ.get(env):
            return os.path.join(os.environ[env].split(os.pathsep)[0], "proj.db")
    return "/usr/share/proj/proj.db"


def build(out, sql, proj_db):
    src = sqlite3.connect(f"file:{proj_db}?mode=ro", uri=True)
    # tables, then views, then the triggers that fill tables behind the
    # views; the consistency triggers (those that RAISE) are left out
    schema = [r[0] for r in src.execute(
        "SELECT sql FROM sqlite_master WHERE type IN ('table', 'view', 'trigger') "
        "AND name NOT LIKE 'sqlite_%' AND sql IS NOT NULL "
        "AND NOT (type = 'trigger' AND sql LIKE '%RAISE(%') "
        "ORDER BY CASE type WHEN 'table' THEN 0 WHEN 'view' THEN 1 ELSE 2 END")]
    layout = list(src.execute(
        "SELECT key, value FROM metadata WHERE key LIKE 'DATABASE.LAYOUT.VERSION.%'"))
    src.close()
    if os.path.exists(out):
        os.remove(out)
    con = sqlite3.connect(out)
    for stmt in schema:
        con.execute(stmt)
    con.executemany("INSERT INTO metadata VALUES (?, ?)", layout)
    with open(sql) as fh:
        con.executescript(fh.read())
    con.commit()
    con.close()
    return out


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--sql", default=os.path.join(here, "..", "proj", "pacgrid.sql"))
    ap.add_argument("--proj-db", default=default_proj_db())
    a = ap.parse_args()
    print(build(a.out, a.sql, a.proj_db))


if __name__ == "__main__":
    main()
