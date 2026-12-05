"""Offer an update through a copy of Slate's settings.db, as if the check had found it.

    uv run --no-project --python 3.11 tessera/sandbox/offer-update.py <settings.db> <version> <url> <size>

The automatic check is turned off: on start it would ask GitHub, find nothing newer
than the latest release and clear the offer. "Check Update" does the same.
"""
import json
import sqlite3
import sys

path, version, url, size = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
info = {
    "versionName": version,
    "releaseURL": url,
    "downloadURL": url,
    "releaseNotes": "",
    "isPrerelease": False,
    "fileSize": size,
}
values = {
    "cached_update_info": json.dumps(info),
    "check_update_enabled": False,
    "update_check_prompted": True,
}
connection = sqlite3.connect(path)
connection.execute("PRAGMA journal_mode=DELETE")
for name, value in values.items():
    connection.execute(
        "INSERT INTO preferences (name, data) VALUES (?, ?) ON CONFLICT(name) DO UPDATE SET data = excluded.data",
        (name, json.dumps(value).encode("utf-8")),
    )
connection.commit()
for name, data in connection.execute("SELECT name, data FROM preferences ORDER BY name"):
    print(name, bytes(data).decode("utf-8")[:120])
connection.close()
