#!/bin/bash

image_dirs=${1:-}
cache_dir=${XDG_CACHE_HOME:-$HOME/.cache}/omarchy/image-selector
index_file="$cache_dir/index.tsv"

mkdir -p "$cache_dir"

# Resolve signatures, index lookups, and thumbnail hashes in one pass instead
# of forking stat/awk/md5sum per file, and only compute legacy content hashes
# when cache_dir actually holds unmatched .jpg thumbnails.
{
  while IFS= read -r dir; do
    [[ -n $dir && -d $dir ]] || continue
    find -L "$dir" -maxdepth 1 -type f \
      \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.webp' \) \
      -print0 2>/dev/null
  done <<<"$image_dirs" | sort -z
} | python3 -c '
import hashlib
import os
import sys

cache_dir, index_file = sys.argv[1:3]

indexed = {}
try:
  with open(index_file, "r", encoding="utf-8", errors="surrogateescape") as f:
    for line in f:
      parts = line.rstrip("\n").split("\t")
      if len(parts) >= 3 and parts[2]:
        indexed.setdefault((parts[0], parts[1]), parts[2])
except OSError:
  pass

cached_jpgs = set()
try:
  with os.scandir(cache_dir) as it:
    for entry in it:
      if entry.is_file() and entry.name.endswith(".jpg"):
        cached_jpgs.add(entry.name)
except OSError:
  pass

raw_paths = sys.stdin.buffer.read().split(b"\0")
entries = []
matched_jpgs = set()

for raw in raw_paths:
  if not raw:
    continue
  image = os.fsdecode(raw)
  try:
    st = os.stat(image)
  except OSError:
    continue
  sig = f"{st.st_size}:{int(st.st_mtime)}"
  h = indexed.get((image, sig))
  if not h:
    h = hashlib.md5(f"{image}\t{sig}".encode("utf-8", "surrogateescape")).hexdigest()
  jpg_name = f"{h}.jpg"
  if jpg_name in cached_jpgs:
    matched_jpgs.add(jpg_name)
  entries.append((image, os.path.join(cache_dir, jpg_name), jpg_name))

has_legacy_candidates = bool(cached_jpgs - matched_jpgs)
out = sys.stdout.buffer

for image, thumbnail, jpg_name in entries:
  if jpg_name in cached_jpgs:
    chosen = thumbnail
  else:
    chosen = image
    if has_legacy_candidates:
      try:
        with open(image, "rb") as f:
          legacy_name = hashlib.file_digest(f, "md5").hexdigest() + ".jpg"
        if legacy_name in cached_jpgs:
          chosen = os.path.join(cache_dir, legacy_name)
      except OSError:
        pass
  out.write(os.fsencode(image) + b"\t" + os.fsencode(chosen) + b"\n")
' "$cache_dir" "$index_file"
