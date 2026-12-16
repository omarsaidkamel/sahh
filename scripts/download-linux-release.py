import argparse
import hashlib
from pathlib import Path
import re
import urllib.request

parser = argparse.ArgumentParser()
parser.add_argument('tag')
parser.add_argument('destination', type=Path)
args = parser.parse_args()
if not re.fullmatch(r'v[0-9]+\.[0-9]+\.[0-9]+', args.tag):
    parser.error('Expected a version tag such as v2.0.2')
args.destination.mkdir(parents=True, exist_ok=True)
base = f'https://github.com/omarsaidkamel/sahh/releases/download/{args.tag}'
with urllib.request.urlopen(base + '/SHA256SUMS.txt', timeout=60) as response:
    checksums = response.read().decode()
expected = {line.split()[1].removeprefix('./'): line.split()[0] for line in checksums.splitlines() if line.strip()}
for suffix in ('linux-amd64.deb', 'linux-x64.tar.gz'):
    name = f'Sahh-{args.tag[1:]}-{suffix}'
    with urllib.request.urlopen(base + '/' + name, timeout=60) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != expected.get(name):
        raise ValueError(f'Checksum mismatch: {name}')
    (args.destination / name).write_bytes(data)
    print(f'Downloaded and verified {name}')
