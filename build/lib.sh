# shellcheck shell=bash
# Shared helpers for build/ and ci/ scripts. Source, do not execute.

# lock_get KEY [FILE]: print the value of KEY from versions.lock.
# The lock is parsed, never sourced, so nothing in it can execute.
lock_get() {
  local key=$1 file=${2:-${TINKERO_LOCK:-versions.lock}} line
  if ! line=$(grep -E "^${key}=" "$file" | tail -n1) || [[ -z $line ]]; then
    echo "lock: no key '$key' in $file" >&2
    return 1
  fi
  printf '%s\n' "${line#*=}"
}

# wallpapers_held LOCK ROOT: where build/fetch-wallpapers holds the archive that LOCK pins.
wallpapers_held() {
  local commit
  commit=$(lock_get wallpapers_commit "$1") || return 1
  [[ $commit =~ ^[0-9a-f]{40}$ ]] || die "wallpapers_commit must be a full commit id: $commit"
  echo "${TINKERO_CACHE:-$2/.cache}/omarchy-themes-backgrounds-$commit.tar.gz"
}
# wallpapers_verified FILE LOCK: FILE is the wallpapers' archive that LOCK pins.
wallpapers_verified() {
  local want
  want=$(lock_get wallpapers_sha256 "$2") || return 1
  [[ $(sha256sum < "$1" | cut -d' ' -f1) == "$want" ]]
}

die() { echo "error: $*" >&2; exit 1; }
