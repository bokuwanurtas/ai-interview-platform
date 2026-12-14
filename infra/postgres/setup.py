"""Download the pinned PostgreSQL 18 extension for Linux amd64."""
import hashlib
from pathlib import Path
from urllib.request import urlopen

url = ("https://apt-archive.postgresql.org/pub/repos/apt/pool/main/p/pgvector/"
       "postgresql-18-pgvector_0.8.3-1.pgdg13%2B1_amd64.deb")
digest = "0d2f573c2c33e03b32010d9ca89cf3a8c84d2e990f530ac3560cdb54f032788e"
target = Path(__file__).with_name("vector.deb")
if not target.exists() or hashlib.sha256(target.read_bytes()).hexdigest() != digest:
    with urlopen(url, timeout=60) as src:
        payload = src.read()
    if hashlib.sha256(payload).hexdigest() != digest:
        raise ValueError("Unexpected pgvector package digest")
    target.write_bytes(payload)
print("Verified", target.name)
