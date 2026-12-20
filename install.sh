#!/bin/bash
# install.sh: install Tinkero beside GNOME on Fedora Workstation. Run it as your own user:
#
#   bash install.sh [--yes]
#
# 1. preflight (no changes)  2. the plan, confirmed  3. system stage (sudo): enable the COPR and
# install the tinkero package  4. user stage: the provisioning plan, confirmed, then tinkero-provision.
# Re-running is safe: it continues an install that stopped, and changes nothing on a finished one.
# (Design spec 4.6.)
set -euo pipefail
copr=${TINKERO_COPR:-dromero/tinkero}
# The tag this script is fetched from and the Fedora release it installs on. Both belong to the
# script and are not read from the environment; tests/test-install.sh compares them with versions.lock.
TINKERO_REF=v45.0
tinkero_fedora_env=${TINKERO_FEDORA:-}
TINKERO_FEDORA=45
# Where the preflight looks for the package. Only a check in a VM, which installs from a repository
# of its own, names another place; what is enabled and installed from stays the COPR.
repo_url=${TINKERO_REPO_URL:-https://download.copr.fedorainfracloud.org/results/$copr/fedora-$TINKERO_FEDORA-x86_64}
own_repo="copr:copr.fedorainfracloud.org:${copr//\//:}"
os_release=${TINKERO_OS_RELEASE:-/etc/os-release}
dm_unit=${TINKERO_DM_UNIT:-/etc/systemd/system/display-manager.service}
euid=${TINKERO_EUID:-$EUID}
yes=0

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; }
die() { echo "install.sh: $*" >&2; exit 1; }
say() { echo "install.sh: $*"; }
confirm() {   # QUESTION [STOP_MESSAGE]
  local a
  if (( yes )); then return 0; fi
  [[ -t 0 ]] || die "$1 needs a yes; run with --yes or from a terminal"
  read -r -p "$1 [y/N] " a || a=""
  [[ $a == [yY]* ]] || die "${2:-stopped; nothing was changed}"
}

# Everything that does something is in main, and the last line calls it: a file whose download was
# cut off anywhere does nothing.
main() {
  while (($#)); do
    case $1 in
      --yes|-y) yes=1 ;;
      -h|--help) usage; exit 0 ;;
      *) die "unknown option: $1" ;;
    esac
    shift
  done

  # 1. Preflight: nothing changes.
  if [[ -n $tinkero_fedora_env && $tinkero_fedora_env != "$TINKERO_FEDORA" ]]; then
    say "ignoring TINKERO_FEDORA=$tinkero_fedora_env from the environment; this release is pinned to Fedora $TINKERO_FEDORA"
  fi
  [[ $copr == dromero/tinkero ]] || say "using the COPR repository $copr, which TINKERO_COPR names"
  [[ $euid != 0 ]] || die "run as your own user, not as root; the system stage uses sudo"
  id=$(sed -n 's/^ID=//p' "$os_release" | tr -d '"'); ver=$(sed -n 's/^VERSION_ID=//p' "$os_release" | tr -d '"')
  [[ $id == fedora && $ver == "$TINKERO_FEDORA" ]] || die "this release of Tinkero ($TINKERO_REF) is for Fedora $TINKERO_FEDORA; this host is ${id:-unknown} ${ver:-?}"
  arch=$(uname -m)
  [[ $arch == x86_64 ]] || die "Tinkero is x86_64 only; this host is $arch"
  dm=$(basename "$(readlink "$dm_unit" 2>/dev/null || echo none)")
  [[ $dm == gdm.service ]] || die "Tinkero needs GDM as the display manager; this host has ${dm%.service}"
  if command -v getenforce >/dev/null 2>&1; then say "SELinux is $(getenforce)"; else say "SELinux: getenforce not found"; fi
  if ! installed=$(dnf repoquery --installed --queryformat '%{name} %{from_repo}\n' hyprland hyprland-no-session quickshell omedora omedora-settings 2>/dev/null); then
    die "dnf repoquery failed; cannot verify what is already installed"
  fi
  while read -r name repo; do
    [[ -z $name ]] && continue
    [[ $name != omedora* ]] || die "$name is installed; remove Omedora first (sudo dnf remove 'omedora*')"
    [[ $repo == "$own_repo" ]] || die "$name is installed from ${repo:-an unknown source}, not from $own_repo; remove it first so the pinned build can be installed"
  done <<<"$installed"
  # A repository that does not answer is an empty one to dnf unless told otherwise, so curl asks
  # first: a package that is not there yet and a missing network need different advice.
  if ! http=$(curl -fsSL --max-time 60 -o /dev/null -w '%{http_code}' "$repo_url/repodata/repomd.xml"); then
    case $http in
      404) die "the COPR repository $copr has no packages for Fedora $TINKERO_FEDORA; nothing was changed" ;;
      [45]??) die "the COPR repository $copr answered HTTP $http; nothing was changed. Try again later" ;;
      *) die "could not reach the COPR repository $copr ($repo_url); nothing was changed. Check the network and run this script again. Behind a proxy, set https_proxy for this script and proxy= in /etc/dnf/dnf.conf" ;;
    esac
  fi
  found=$(dnf repoquery --quiet --refresh --repofrompath="tinkero-check,$repo_url/" --repo=tinkero-check \
    --setopt=tinkero-check.skip_if_unavailable=0 --queryformat '%{name}\n' tinkero) ||
    die "could not read the package list of the COPR repository $copr; nothing was changed. Run this script again"
  [[ -n $found ]] || die "the COPR repository $copr has no tinkero package for Fedora $TINKERO_FEDORA; nothing was changed"
  say "preflight passed: Fedora $ver, $arch, GDM"

  # 2. The plan and the first gate.
  user=${USER:-$(id -un)}
  cat <<EOF

Plan:
  system stage (sudo):  dnf copr enable $copr   (the repository with Tinkero's packages)
                        dnf install tinkero      (the desktop, with the Hyprland and Quickshell it needs)
                        tinkero-pam-sync         (writes the lock screen's PAM file for this host)
                        tinkero-pam-sync --tally $user
                                                 (a tmpfiles.d entry, so that the lock screen can count
                                                 your wrong passwords)
  user stage (you):     tinkero-provision        (your settings; its own plan is shown and confirmed first)
                        One file of the package is read by GNOME too:
                        /usr/share/xdg-terminal-exec/gnome-xdg-terminals.list keeps GNOME's own terminal
                        its default, because foot is installed along
  Nothing else changes in the system: no other repository, no versionlock, no Flathub.
  GNOME stays as it is. The two desktops share your home folder, and some programs' settings with it:
  https://github.com/dromeropa/tinkero/blob/$TINKERO_REF/README.md#what-tinkero-shares-with-gnome

EOF
  confirm "Continue with the system stage?"

  # 3. System stage.
  y=()
  if (( yes )); then y=(-y); fi
  sudo dnf copr enable "${y[@]}" "$copr" ||
    die "the repository $copr could not be enabled; nothing was installed. Run this script again to continue"
  # dnf asks a question of its own here, and answering no is a success to it.
  enabled=$(dnf repolist --enabled --quiet) || die "dnf cannot list its repositories; nothing was installed. Run this script again to continue"
  awk -v id="$own_repo" '$1 == id { found = 1 } END { exit !found }' <<<"$enabled" ||
    die "the repository $copr was not enabled; nothing was installed. Run this script again when you want to continue"
  sudo dnf install "${y[@]}" tinkero ||
    die "dnf did not install tinkero; what it said is above. The repository $copr is enabled. Run this script again to continue, or undo it with: sudo dnf copr remove $copr"
  # %posttrans already ran this once, but a re-run of install.sh is otherwise unable to repair a
  # variant an authselect change made stale in between (design spec 4.8, plan 2F design D8).
  no_lock="Tinkero is installed, but the lock screen is not set up; what went wrong is above. Run this script again to continue"
  sudo tinkero-pam-sync || die "$no_lock"
  # The lock screen authenticates as the unprivileged user, but /run/faillock is root-owned and
  # cleared at boot, so it cannot create its own pam_faillock tally file; a tmpfiles.d entry seeds
  # it every boot so the lockout actually records (issue #29). %posttrans cannot do this because it
  # does not know which user the desktop is for, so install.sh does it here for the installing user.
  sudo tinkero-pam-sync --tally "$user" || die "$no_lock"
  say "system stage done"

  # 4. The provisioning plan, the second gate, the user stage. The plan lists every file that
  # would be created (nothing you have is overwritten) and the one existing file it touches,
  # ~/.bashrc, so answering here answers tinkero-provision's own consent question too.
  echo; echo "Provisioning plan (per file; nothing you already have is overwritten):"
  not_set_up="Tinkero is installed, but setting up your user did not finish; what went wrong is above. Run this script again, or only tinkero-provision, to continue"
  tinkero-provision --plan || die "$not_set_up"
  echo
  confirm "Create the files above and append the guarded line to ~/.bashrc?" "stopped; the tinkero package is installed. Run tinkero-provision when you are ready; choosing Tinkero at the login screen creates these files too, without the line in ~/.bashrc"
  tinkero-provision --yes || die "$not_set_up"
  say "done. Log out and choose Tinkero at the GDM login screen."
}
{ main "$@"; exit; }
