# shellcheck shell=bash
# Sourced by the omarchy-pkg-* commands (installed at /usr/share/tinkero/pkg.sh).
# The name map, /usr/share/tinkero/pkgmap.tsv, has one row per Arch package name
# that anything in the payload passes to a package wrapper:
#   arch-name <TAB> kind <TAB> target      kind is dnf, flatpak or none
TINKERO_PKGMAP=${TINKERO_PKGMAP:-/usr/share/tinkero/pkgmap.tsv}

# pkg_map ARCH-NAME: print "kind<TAB>target"; return 1 when the name has no row.
pkg_map() {
  local line
  line=$(awk -F'\t' -v n="$1" '$1 == n { print $2 "\t" $3; exit }' "$TINKERO_PKGMAP")
  [[ -n $line ]] || return 1
  printf '%s\n' "$line"
}

# pkg_installed ARCH-NAME: 0 when the mapped package is installed.
pkg_installed() {
  local kind target
  IFS=$'\t' read -r kind target < <(pkg_map "$1") || return 1
  case $kind in
    dnf)     rpm -q "$target" &>/dev/null ;;
    flatpak) flatpak info "$target" &>/dev/null ;;
    *)       return 1 ;;
  esac
}

# pkg_unmapped_notice ARCH-NAME: explain what to do by hand.
pkg_unmapped_notice() {
  cat >&2 <<EOF
Tinkero: no Fedora package is mapped for '$1'.
Install it by hand: look for it with 'dnf search $1' or 'flatpak search $1'.
EOF
}

# elevate_reason CMD...: what the password dialog says the command is for, one line; return 1 when
# there is nothing to say. The sentence is fixed and the packages follow it as a list. A name with
# anything in it that no package name has could write into the sentence, so then there is none.
elevate_reason() {
  local LC_ALL=C what name names=
  case "${1:-} ${2:-} ${3:-}" in
    "dnf install -y") what="Packages to install" ;;
    "dnf remove -y")  what="Packages to remove" ;;
    *) return 1 ;;
  esac
  shift 3
  for name in "$@"; do
    [[ $name =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] || return 1
    names+="${names:+, }$name"
  done
  [[ -n $names ]] || return 1
  printf '%s: %s\n' "$what" "$names"
}

# elevate CMD...: run as root. pkexec inside a graphical session (the shell's polkit
# dialog answers it, which an agent's terminal cannot); sudo over SSH or on a console.
elevate() {
  # TINKERO_EUID is a test seam (the suite runs as root in CI). A string comparison, not
  # arithmetic, so an odd value in the environment cannot be evaluated as an expression.
  # pkexec runs the command in / with a scrubbed environment: pass everything as arguments.
  local reason
  if [[ ${TINKERO_EUID:-$EUID} == 0 ]]; then "$@"
  elif [[ -n ${WAYLAND_DISPLAY:-} || -n ${DISPLAY:-} ]]; then
    # The shell shows the reason above the command, once, and only for this command line. Where no
    # shell runs (GNOME), or it does not answer within a second, the dialog comes without a reason.
    if reason=$(elevate_reason "$@"); then
      OMARCHY_SHELL_IPC_TIMEOUT=1s omarchy-shell -q omarchy.polkit expect "$*" "$reason" &>/dev/null || true
    fi
    pkexec "$@"
  else sudo "$@"
  fi
}
