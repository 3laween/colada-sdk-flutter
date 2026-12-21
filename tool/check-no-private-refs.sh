#!/usr/bin/env bash
#
# check-no-private-refs.sh
#
# CI gate: fails if a committed file contains a word that must not appear in this
# public repo. The words are kept only as SHA-256 fingerprints, so this script
# does not reveal them. Each file is split into words (letters, digits, "_" and
# "-"), lowercased, fingerprinted and compared.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

git ls-files --cached --others --exclude-standard -z \
  | python3 -c '
import hashlib, re, sys
blocked = set("""
bed1a155ffe82a43b086240cd1ce09cafc0556010350239a71a4f813b4cca85a
ff533ded704f5afa903df631875585fb6cf06b4a9759678110ba53eb8718f1d6
980c945f48aedb4b033e7f57bffa986d19c388985204521a89c9868dc2ad4720
63be96a992ffff9afb4088cd0016f7061e76eef7f2a715875834f61e8bb0346b
ba04c1b8901bf4d0a96d0ad4abfe00d36df7aa01bd7e21fa563172b0f3700a9f
472da54f439a907c3f73b67cf3e0bb335d2a144f109efbebacc2b86e2abc4c64
1744c00e2f034389c805b987681bf047895b258d9936c775b6d0d1628ac0cba2
7862f0c59ed5d6f66a6fd1b7594b05a2261c8f1325212c13d55807374e32299c
""".split())
hits = []
for path in sys.stdin.read().split("\0"):
    if not path:
        continue
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        continue
    if b"\0" in data[:8000]:
        continue
    text = data.decode("utf-8", "ignore")
    for n, line in enumerate(text.splitlines(), 1):
        for word in re.findall(r"[A-Za-z0-9_-]+", line):
            if hashlib.sha256(word.lower().encode()).hexdigest() in blocked:
                hits.append(f"{path}:{n}")
                break
if hits:
    print("❌ check-no-private-refs: forbidden reference(s) found:")
    print("\n".join(hits))
    sys.exit(1)
print("✅ check-no-private-refs: clean (no internal references found).")
'
