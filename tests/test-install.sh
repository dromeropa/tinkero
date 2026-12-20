#!/bin/bash
# install.sh against stub dnf, curl, sudo, getenforce, uname and tinkero-provision, with a fixture
# os-release and display-manager link. No package manager runs; nothing is fetched.
source "$(dirname "$0")/lib.sh"
d=$(mktmp); mkdir -p "$d/bin"; export LOG=$d/log
I=$ROOT/install.sh
cat > "$d/bin/dnf" <<'S'
#!/bin/bash
echo "dnf $*" >> "$LOG"
case "$*" in
  "repoquery --installed"*) [[ ${DNF_FAIL:-0} == 1 ]] && exit 3; cat "${REPOQUERY:-/dev/null}" ;;
  repoquery*) [[ ${COPR_QUERY_FAIL:-0} == 1 ]] && exit 1; printf '%s' "${COPR_HAS-tinkero}" ;;
  "copr enable"*) exit "${COPR_ENABLE_RC:-0}" ;;
  "repolist --enabled"*) echo "repo id                                        repo name"
    [[ ${COPR_DECLINED:-0} == 1 ]] || echo "${OWN_REPO:-copr:copr.fedorainfracloud.org:dromero:tinkero} Copr repo for tinkero"
    echo "fedora                                         Fedora 45 - x86_64" ;;
  install*) exit "${DNF_INSTALL_RC:-0}" ;;
esac
S
# CURL_CODE is the HTTP status; 000 is no connection at all
cat > "$d/bin/curl" <<'S'
#!/bin/bash
echo "curl ${*: -1}" >> "$LOG"
code=${CURL_CODE:-200}; printf '%s' "$code"
case $code in 000) exit 6 ;; [45]*) exit 22 ;; esac
S
cat > "$d/bin/sudo" <<'S'
#!/bin/bash
echo "sudo $*" >> "$LOG"; exec "$@"
S
cat > "$d/bin/tinkero-provision" <<'S'
#!/bin/bash
echo "tinkero-provision $*" >> "$LOG"
[[ $1 == --plan ]] && { printf 'seed\t.config/hypr/hyprland.lua\n'; exit 0; }
exit "${PROVISION_RC:-0}"
S
cat > "$d/bin/tinkero-pam-sync" <<'S'
#!/bin/bash
echo "tinkero-pam-sync $*" >> "$LOG"
exit "${PAM_SYNC_RC:-0}"
S
printf '#!/bin/bash\necho Enforcing\n' > "$d/bin/getenforce"
# shellcheck disable=SC2016  # the stub reads ARCH at run time
printf '#!/bin/bash\necho "${ARCH:-x86_64}"\n' > "$d/bin/uname"
chmod +x "$d/bin"/*
printf 'ID=fedora\nVERSION_ID=45\n' > "$d/os-release"
for v in 44 46; do printf 'ID=fedora\nVERSION_ID=%s\n' "$v" > "$d/os-release-$v"; done
ln -s /usr/lib/systemd/system/gdm.service "$d/dm-gdm"
ln -s /usr/lib/systemd/system/sddm.service "$d/dm-sddm"
: > "$d/none"
export PATH=$d/bin:$PATH TINKERO_OS_RELEASE=$d/os-release TINKERO_DM_UNIT=$d/dm-gdm TINKERO_EUID=1000 REPOQUERY=$d/none USER=tinkerotest
unset TINKERO_FEDORA TINKERO_COPR TINKERO_REPO_URL
run() { : > "$LOG"; out=$(bash "$I" "$@" 2>&1 </dev/null) && rc=0 || rc=$?; }

unchanged() { assert_eq "$(grep -cE '^(sudo|tinkero-)' "$LOG")" 0 "$1: nothing was changed"; }

# the script's Fedora release and its tag are the lock's; both are plain pins (issue #20)
assert_eq "$(sed -n 's/^TINKERO_FEDORA=\([0-9]*\)$/\1/p' "$I")" "$(sed -n 's/^fedora=//p' "$ROOT/versions.lock")" "install.sh carries the lock's fedora release"
assert_eq "$(sed -n 's/^TINKERO_REF=//p' "$I")" "v$(sed -n 's/^version=//p' "$ROOT/versions.lock")" "install.sh names the tag of the lock's version"

assert_contains "$(cat "$ROOT/README.md")" "https://raw.githubusercontent.com/dromeropa/tinkero/$(sed -n 's/^TINKERO_REF=//p' "$I")/install.sh" "the README fetches the script from its own tag"

# the happy path
run --yes
assert_eq "$rc" 0 "install: exit 0"
assert_eq "$(paste -sd'|' "$LOG")" "dnf repoquery --installed --queryformat %{name} %{from_repo}\n hyprland hyprland-no-session quickshell omedora omedora-settings|curl https://download.copr.fedorainfracloud.org/results/dromero/tinkero/fedora-45-x86_64/repodata/repomd.xml|dnf repoquery --quiet --refresh --repofrompath=tinkero-check,https://download.copr.fedorainfracloud.org/results/dromero/tinkero/fedora-45-x86_64/ --repo=tinkero-check --setopt=tinkero-check.skip_if_unavailable=0 --queryformat %{name}\n tinkero|sudo dnf copr enable -y dromero/tinkero|dnf copr enable -y dromero/tinkero|dnf repolist --enabled --quiet|sudo dnf install -y tinkero|dnf install -y tinkero|sudo tinkero-pam-sync|tinkero-pam-sync |sudo tinkero-pam-sync --tally tinkerotest|tinkero-pam-sync --tally tinkerotest|tinkero-provision --plan|tinkero-provision --yes" "install: preflight queries, copr enable, install, pam-sync, tally, plan, provision, in that order"
assert_contains "$out" "SELinux is Enforcing" "install: reports SELinux"
assert_contains "$out" "Log out and choose Tinkero" "install: says what comes next"
assert_contains "$out" $'seed\t.config/hypr/hyprland.lua' "install: shows the provisioning plan"
plan=$(sed -n '/^Plan:/,/^$/p' <<<"$out")
assert_contains "$plan" "dnf copr enable dromero/tinkero" "plan: names the repository"
assert_contains "$plan" "    dnf install tinkero" "plan: names the package"
assert_contains "$plan" $'    tinkero-pam-sync\n' "plan: names the lock screen's PAM file step"
assert_contains "$plan" "tinkero-pam-sync --tally tinkerotest" "plan: names the faillock tally step and its user"
assert_contains "$plan" "    tinkero-provision" "plan: names the provisioning"
assert_contains "$plan" "/usr/share/xdg-terminal-exec/gnome-xdg-terminals.list" "plan: names the one file that GNOME reads too"
# A terminal is 80 columns wide when it opens; only the link may be longer.
assert_eq "$(grep -v 'https://' <<<"$plan" | awk 'length > 80')" "" "plan: fits a terminal"
link=$(grep -oE 'https://github.com/[^ ]+' <<<"$plan")
assert_eq "$link" "https://github.com/dromeropa/tinkero/blob/v$(sed -n 's/^version=//p' "$ROOT/versions.lock")/README.md#what-tinkero-shares-with-gnome" "plan: links to what is shared with GNOME, at the script's own tag"
if grep -qx '## What Tinkero shares with GNOME' "$ROOT/README.md"; then ok "plan: the README has that section"; else not_ok "plan: the README has that section"; fi
run --yes; assert_eq "$rc" 0 "install: re-running is fine (both stages are no-ops on a current machine)"

# an install that stops halfway says where it stands, and a second run finishes it
COPR_ENABLE_RC=1 run --yes
assert_eq "$rc" 1 "halfway: the repository cannot be enabled"
assert_contains "$out" "dromero/tinkero could not be enabled; nothing was installed" "halfway: and says so"
assert_eq "$(grep -c '^dnf install' "$LOG")" 0 "halfway: nothing is installed then"
# answering no to dnf's own question enables nothing, and dnf calls that a success
COPR_DECLINED=1 run --yes
assert_eq "$rc" 1 "halfway: a no to dnf's question about the repository stops"
assert_contains "$out" "the repository dromero/tinkero was not enabled; nothing was installed" "halfway: and says so"
assert_eq "$(grep -c '^dnf install' "$LOG")" 0 "halfway: nothing is installed then either"
DNF_INSTALL_RC=1 run --yes
assert_eq "$rc" 1 "halfway: dnf install fails"
assert_contains "$out" "The repository dromero/tinkero is enabled" "halfway: says that the repository is enabled"
assert_contains "$out" "Run this script again to continue" "halfway: says that a second run continues"
assert_contains "$out" "sudo dnf copr remove dromero/tinkero" "halfway: says how to undo it"
assert_eq "$(grep -c '^tinkero-' "$LOG")" 0 "halfway: nothing of the package runs then"
run --yes; assert_eq "$rc" 0 "halfway: the second run goes through"
assert_contains "$(tail -n1 "$LOG")" "tinkero-provision --yes" "halfway: to the end"
PAM_SYNC_RC=1 run --yes
assert_eq "$rc" 1 "halfway: the lock screen cannot be set up"
assert_contains "$out" "the lock screen is not set up" "halfway: and says so"
PROVISION_RC=1 run --yes
assert_eq "$rc" 1 "halfway: provisioning stops"
assert_contains "$out" "Tinkero is installed, but setting up your user did not finish" "halfway: says that the package is there"
assert_contains "$out" "Run this script again" "halfway: and that a second run continues"
printf 'hyprland-no-session copr:copr.fedorainfracloud.org:dromero:tinkero\nquickshell copr:copr.fedorainfracloud.org:dromero:tinkero\n' > "$d/installed"
REPOQUERY=$d/installed run --yes
assert_eq "$rc" 0 "halfway: with the package installed, a second run finishes the provisioning"
assert_contains "$(tail -n1 "$LOG")" "tinkero-provision --yes" "halfway: which is its last step"

# the gates
run
assert_eq "$rc" 1 "gate: no terminal and no --yes stops"
assert_contains "$out" "run with --yes or from a terminal" "gate: and says how to proceed"
assert_eq "$(grep -c '^sudo' "$LOG")" 0 "gate: nothing was changed"

# preflight
for v in 44 46; do
  TINKERO_OS_RELEASE=$d/os-release-$v run --yes
  assert_eq "$rc" 1 "preflight: Fedora $v stops"; assert_contains "$out" "for Fedora 45" "preflight: Fedora $v: names the expected release"
  unchanged "preflight: Fedora $v"
done
CURL_CODE=404 run --yes
assert_eq "$rc" 1 "preflight: a COPR without this Fedora stops"
assert_contains "$out" "dromero/tinkero has no packages for Fedora 45" "preflight: and says so"
unchanged "preflight: a COPR without this Fedora"
COPR_HAS="" run --yes
assert_eq "$rc" 1 "preflight: a COPR with other packages but not tinkero stops"
assert_contains "$out" "dromero/tinkero has no tinkero package for Fedora 45" "preflight: and says so"
unchanged "preflight: a COPR without tinkero"
CURL_CODE=000 run --yes
assert_eq "$rc" 1 "preflight: no network stops"
assert_contains "$out" "could not reach" "preflight: no network is told from a missing package"
assert_contains "$out" "network" "preflight: and the network is named"
assert_contains "$out" "proxy" "preflight: and a proxy"
unchanged "preflight: no network"
CURL_CODE=503 run --yes
assert_eq "$rc" 1 "preflight: a COPR in trouble stops"
assert_contains "$out" "HTTP 503" "preflight: and gives its answer, which is neither of the two"
unchanged "preflight: a COPR in trouble"
COPR_QUERY_FAIL=1 run --yes
assert_eq "$rc" 1 "preflight: an unreadable package list stops"
assert_contains "$out" "could not read the package list" "preflight: and says so"
unchanged "preflight: an unreadable package list"
TINKERO_REPO_URL=file:///srv/rpms run --yes
assert_contains "$(cat "$LOG")" "curl file:///srv/rpms/repodata/repomd.xml" "preflight: a check in a VM can name another package list"
TINKERO_FEDORA=99 run --yes
assert_eq "$rc" 0 "preflight: a stray TINKERO_FEDORA in the environment does not override the pin"
assert_contains "$out" "ignoring TINKERO_FEDORA=99" "preflight: says it ignored the stray env var"
if grep -q TINKERO_COPR <<<"$out"; then not_ok "preflight: the usual COPR is not announced"; else ok "preflight: the usual COPR is not announced"; fi
TINKERO_COPR=me/fork OWN_REPO=copr:copr.fedorainfracloud.org:me:fork run --yes
assert_eq "$rc" 0 "preflight: another COPR can be named"
assert_contains "$out" "using the COPR repository me/fork, which TINKERO_COPR names" "preflight: and that is announced"
DNF_FAIL=1 run --yes
assert_eq "$rc" 1 "preflight: dnf itself failing stops, not treated as a pass"
assert_contains "$out" "dnf repoquery failed" "preflight: names the dnf failure"
assert_eq "$(grep -c '^sudo' "$LOG")" 0 "preflight: a dnf failure changes nothing"
ARCH=aarch64 run --yes
assert_eq "$rc" 1 "preflight: not x86_64 stops"
assert_contains "$out" "x86_64" "preflight: names the architecture"
TINKERO_DM_UNIT=$d/dm-sddm run --yes
assert_eq "$rc" 1 "preflight: another display manager stops"; assert_contains "$out" "GDM" "preflight: names GDM"
printf 'hyprland copr:copr.fedorainfracloud.org:agaspar:omedora-4\n' > "$d/foreign"
REPOQUERY=$d/foreign run --yes
assert_eq "$rc" 1 "preflight: hyprland from another repository stops"; assert_contains "$out" "agaspar:omedora-4" "preflight: names the repository"
assert_eq "$(grep -c '^sudo' "$LOG")" 0 "preflight: a repository failure changes nothing"
printf 'hyprland-no-session copr:copr.fedorainfracloud.org:agaspar:omedora-4\n' > "$d/foreign"
REPOQUERY=$d/foreign run --yes
assert_eq "$rc" 1 "preflight: so does hyprland-no-session, the package Tinkero requires"; assert_contains "$out" "hyprland-no-session is installed from" "preflight: names the package"
printf 'hyprland\n' > "$d/local"
REPOQUERY=$d/local run --yes
assert_eq "$rc" 1 "preflight: a locally built package with no repo stops"; assert_contains "$out" "an unknown source" "preflight: names it an unknown source"
printf 'omedora copr:copr.fedorainfracloud.org:agaspar:omedora-4\n' > "$d/omedora"
REPOQUERY=$d/omedora run --yes
assert_eq "$rc" 1 "preflight: omedora installed stops"
assert_contains "$out" "remove Omedora first" "preflight: says to remove Omedora"
printf 'hyprland%s copr:copr.fedorainfracloud.org:dromero:tinkero\n' "" -no-session > "$d/own"
REPOQUERY=$d/own run --yes
assert_eq "$rc" 0 "preflight: our own COPR's hyprland is fine"
TINKERO_EUID=0 run --yes
assert_eq "$rc" 1 "preflight: root stops"
assert_contains "$out" "not as root" "preflight: says not as root"
assert_eq "$(grep -c '^sudo' "$LOG")" 0 "preflight: a failed preflight changes nothing"

# a download cut off anywhere does nothing: every line end, and every byte of the last lines
cut() { head -c "$1" "$I" > "$d/cut.sh"; : > "$LOG"; bash "$d/cut.sh" --yes >/dev/null 2>&1 </dev/null; [[ ! -s $LOG ]] || { not_ok "cut at byte $1: nothing runs" "$(head -n1 "$LOG")"; bad=1; }; }
size=$(wc -c < "$I"); bad=0; n=0
while IFS= read -r line; do n=$((n + $(printf '%s\n' "$line" | wc -c))); (( n < size )) && cut "$n"; done < "$I"
for ((n = size - 40; n < size - 1; n++)); do cut "$n"; done
assert_eq "$bad" 0 "a script cut off at any line, or within its last 40 bytes, runs nothing"
: > "$LOG"; cp "$I" "$d/cut.sh"; bash "$d/cut.sh" --yes >/dev/null 2>&1 </dev/null; assert_eq "$(grep -c '^tinkero-provision --yes' "$LOG")" 1 "and the whole script does run that way"
assert_contains "$(cat "$ROOT/README.md")" "/install.sh && bash install.sh" "the README runs it only after a complete download"
rm -rf "$d"; finish
