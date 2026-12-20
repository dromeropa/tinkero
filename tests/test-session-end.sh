#!/bin/bash
# bin/tinkero-session-end against a stub systemctl and a fixture /proc (issue #30). The stub
# reads its world from files under $W and logs every call to $LOG; no real systemd is touched.
source "$(dirname "$0")/lib.sh"
d=$(mktmp); mkdir -p "$d/bin" "$d/proc"; export LOG=$d/log W=$d/world TINKERO_PROC=$d/proc
T=$ROOT/bin/tinkero-session-end
mkdir -p "$W"
cat > "$d/bin/systemctl" <<'S'
#!/bin/bash
echo "systemctl $*" >> "$LOG"
[[ $1 == --user ]] && shift
case $1 in
  is-active) [[ -f $W/active ]] ;;
  show-environment) cat "$W/env" 2>/dev/null || true ;;
  unset-environment) exit 0 ;;
  list-units) case "$*" in *wayland-wm-env@*) [[ "$*" == *--state=activating,active* ]] && cat "$W/env-unit" 2>/dev/null || true ;; *) cat "$W/units" 2>/dev/null || true ;; esac ;;
  show) u=${*: -1}
    case $3 in
      MainPID) cat "$W/pid.$u" 2>/dev/null || echo 0 ;;
      Transient) if [[ -f $W/transient.$u ]]; then echo yes; else echo no; fi ;;
    esac ;;
  stop|restart) u=${*: -1}; [[ -f $W/fail.$u ]] && exit 1; exit 0 ;;
esac
S
# shellcheck disable=SC2016  # the stubs read their variables when they run
for c in omarchy-theme-set-glass omarchy-powerprofiles-set; do printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n[[ ! -f $W/fail.%s ]]\n' $c $c > "$d/bin/$c"; done
chmod +x "$d/bin"/*; export PATH=$d/bin:$PATH XDG_RUNTIME_DIR=$d/run

# svc NAME PID ENV...: a running service whose main process has the given environment
svc() {
  local name=$1 pid=$2; shift 2
  printf '%s loaded active running x\n' "$name" >> "$W/units"
  echo "$pid" > "$W/pid.$name"
  if [[ $pid != 0 ]]; then mkdir -p "$TINKERO_PROC/$pid"; printf '%s\0' "$@" > "$TINKERO_PROC/$pid/environ"; fi
}
# touched NAME: how many stop or restart calls the stub logged for NAME
touched() { grep -cF -e "stop $1" -e "restart $1" "$LOG"; }
reset() { rm -rf "$W" "$TINKERO_PROC" "$LOG"; mkdir -p "$W" "$TINKERO_PROC"; : > "$LOG"; }

# 1. A live session: nothing is stopped, restarted or unset, whatever the services carry.
reset; : > "$W/active"; echo DCONF_PROFILE=tinkero > "$W/env"
svc dconf.service 101 HOME=/h DCONF_PROFILE=tinkero
out=$("$T" 2>&1); rc=$?
assert_eq "$rc" 0 "live session: exits 0"
assert_contains "$out" "graphical session is active" "live session: says why it does nothing"
assert_eq "$(grep -c ' stop \| restart \| unset-environment ' "$LOG")" 0 "live session: nothing stopped, restarted or unset"
mkdir -p "$d/run" "$d/share"; ln -s "$d/share" "$d/run/tinkero"; : > "$d/share/glass.css"; "$T" >/dev/null 2>&1
assert_eq "$(grep -c '^omarchy-' "$LOG")" 0 "live session: the glassy look and the power profile stay"
assert_symlink "$d/run/tinkero" "$d/share" "live session: so does the folder that only a session has"
rm "$W/active"; "$T" >/dev/null 2>&1
assert_eq "$(grep '^omarchy-' "$LOG" | paste -sd'|')" "omarchy-theme-set-glass --clear-gtk|omarchy-powerprofiles-set restore" "ended: the glassy look leaves gtk.css and the power profile goes back"
assert_no_path "$d/run/tinkero" "ended: the folder that only a session has is gone, lingering or not"
assert_file "$d/share/glass.css" "ended: what it pointed at is not"
: > "$W/fail.omarchy-theme-set-glass"; : > "$W/fail.omarchy-powerprofiles-set"; svc last.service 109 DCONF_PROFILE=tinkero; out=$("$T" 2>&1); rc=$?
assert_eq "$rc:$(touched last.service)" "0:1" "ended: a failure there is no reason to leave the rest"
assert_contains "$out" "could not take the glassy look out of gtk.css" "ended: but it is said"

# shellcheck disable=SC2016  # the stub reads $W when it runs
late() { printf '#!/bin/bash\necho "%s" > "$W/%s"\n' "$2" "$1" > "$d/bin/omarchy-powerprofiles-set"; }
# 1b. Somebody logs in again while this runs: what the new session just made is not taken away.
cp "$d/bin/omarchy-powerprofiles-set" "$d/ppset"
reset; ln -sfn "$d/share" "$d/run/tinkero"; late active x; svc late.service 110 DCONF_PROFILE=tinkero; out=$("$T" 2>&1); rc=$?
assert_symlink "$d/run/tinkero" "$d/share" "new session meanwhile: its folder stays"
assert_eq "$rc:$(touched late.service)" "0:0" "new session meanwhile: its services too"
# Its environment is made before the compositor is ready, and the folder with it.
for st in "activating start" "active exited"; do
  reset; ln -sfn "$d/share" "$d/run/tinkero"; late env-unit "wayland-wm-env@hyprland.desktop.service loaded $st x"; svc late.service 110 DCONF_PROFILE=tinkero; out=$("$T" 2>&1); rc=$?
  assert_symlink "$d/run/tinkero" "$d/share" "new session still starting (${st% *}): its folder stays"
  assert_eq "$rc:$(touched late.service)" "0:0" "new session still starting (${st% *}): its services too"
done
cp "$d/ppset" "$d/bin/omarchy-powerprofiles-set"
reset; echo "wayland-wm-env@hyprland.desktop.service loaded active exited x" > "$W/env-unit"; echo DCONF_PROFILE=tinkero > "$W/env"; "$T" >/dev/null 2>&1
assert_eq "$(grep -c 'unset-environment\|^omarchy-' "$LOG")" 0 "new session already there: its environment stays"
rm -f "$d/run/tinkero"

# 2. Ended session: only exact DCONF_PROFILE=tinkero main processes are touched: D-Bus's
# transient units are stopped (they cannot be restarted), every other one restarted so a user's
# own long-running service is not left down.
reset
svc dconf.service 101 HOME=/h DCONF_PROFILE=tinkero
svc pipewire-pulse.service 102 DCONF_PROFILE=tinkero LANG=C
svc 'dbus-:1.2-org.gnome.Identity@0.service' 103 DCONF_PROFILE=tinkero; : > "$W/transient.dbus-:1.2-org.gnome.Identity@0.service"
svc own-profile.service 104 DCONF_PROFILE=user
svc near-miss.service 105 DCONF_PROFILE=tinkero2 XDCONF_PROFILE=tinkero
svc clean.service 106 HOME=/h
svc no-main-pid.service 0
svc vanished.service 107; rm -rf "$TINKERO_PROC/107"
out=$("$T" 2>&1); rc=$?
assert_eq "$rc" 0 "ended: exits 0"
for u in dconf.service pipewire-pulse.service; do
  assert_contains "$(cat "$LOG")" "systemctl --user restart $u" "ended: restarts $u"
  assert_eq "$(grep -cF "systemctl --user stop $u" "$LOG")" 0 "ended: does not stop $u"
done
u='dbus-:1.2-org.gnome.Identity@0.service'
assert_contains "$(cat "$LOG")" "systemctl --user stop $u" "ended: stops the transient $u"
assert_eq "$(grep -cF "systemctl --user restart $u" "$LOG")" 0 "ended: does not restart the transient $u"
for u in own-profile.service near-miss.service clean.service no-main-pid.service vanished.service; do
  assert_eq "$(touched "$u")" 0 "ended: leaves $u alone"
done
assert_contains "$out" "restarting dconf.service" "ended: names each service it restarts"
assert_contains "$out" "stopping dbus-:1.2-org.gnome.Identity@0.service" "ended: names each service it stops"
assert_eq "$(grep -c 'unset-environment' "$LOG")" 0 "ended: manager already clean, nothing unset"

# 3. The manager still has DCONF_PROFILE=tinkero: unset first, before any restart.
reset; printf 'HOME=/h\nDCONF_PROFILE=tinkero\n' > "$W/env"
svc dconf.service 101 DCONF_PROFILE=tinkero
"$T" >/dev/null 2>&1
assert_contains "$(cat "$LOG")" "systemctl --user unset-environment DCONF_PROFILE" "leftover: unsets the manager's copy"
first_unset=$(grep -n 'unset-environment' "$LOG" | head -1 | cut -d: -f1)
first_restart=$(grep -n ' restart ' "$LOG" | head -1 | cut -d: -f1)
if (( ${first_unset:-0} > 0 && ${first_unset:-0} < ${first_restart:-0} )); then ok "leftover: unset comes before the restarts"; else not_ok "leftover: unset comes before the restarts" "$(cat "$LOG")"; fi

# 4. A user's own DCONF_PROFILE in the manager is not ours to remove.
reset; echo DCONF_PROFILE=custom > "$W/env"
"$T" >/dev/null 2>&1
assert_eq "$(grep -c 'unset-environment' "$LOG")" 0 "own profile: manager env left alone"

# 4b. So with the session's folder in XDG_DATA_DIRS: a later GNOME login would list Tinkero's launchers.
for v in /usr/share/tinkero/session:/usr/share /a:/usr/share/tinkero/session "\$'/a b:/usr/share/tinkero/session:/usr/share'"; do
  reset; printf 'HOME=/h\nXDG_DATA_DIRS=%s\n' "$v" > "$W/env"; "$T" >/dev/null 2>&1
  assert_eq "$(grep 'unset-environment' "$LOG")" "systemctl --user unset-environment XDG_DATA_DIRS" "leftover: unsets XDG_DATA_DIRS=$v"
done
for v in /a:/usr/share /usr/share/tinkero/session2:/usr/share /x/usr/share/tinkero/session; do
  reset; printf 'XDG_DATA_DIRS=%s\nMY_DIRS=/usr/share/tinkero/session\n' "$v" > "$W/env"; "$T" >/dev/null 2>&1
  assert_eq "$(grep -c 'unset-environment' "$LOG")" 0 "own folders: XDG_DATA_DIRS=$v is left alone"
done

# 5. The user bus and the sweep itself are never touched; a failed restart does not end the sweep.
reset
svc dbus-broker.service 201 DCONF_PROFILE=tinkero
svc dbus.service 202 DCONF_PROFILE=tinkero
svc tinkero-session-end.service 203 DCONF_PROFILE=tinkero
svc a-fails.service 204 DCONF_PROFILE=tinkero; : > "$W/fail.a-fails.service"
svc b-after.service 205 DCONF_PROFILE=tinkero
out=$("$T" 2>&1); rc=$?
assert_eq "$rc" 0 "safety: exits 0 even when a restart fails"
for u in dbus-broker.service dbus.service tinkero-session-end.service; do
  assert_eq "$(touched "$u")" 0 "safety: never stops or restarts $u"
done
assert_contains "$out" "could not restart a-fails.service" "safety: a failed restart is reported"
assert_contains "$(cat "$LOG")" "restart b-after.service" "safety: the sweep goes on after a failed restart"

# 6. The units: session-end only, after uwsm's env cleanup, nothing enabled.
u=$ROOT/systemd/tinkero-session-end.service; di=$ROOT/systemd/wayland-session-shutdown.target.d/tinkero.conf
assert_file "$u" "the sweep unit exists"
assert_file "$di" "the shutdown-target drop-in exists"
assert_eq "$(grep -cx 'Type=oneshot' "$u")" 1 "unit: a plain oneshot"
assert_eq "$(grep -c '^RemainAfterExit=' "$u")" 0 "unit: does not remain active, so it runs at every session end"
assert_eq "$(grep -cx 'After=wayland-session-shutdown.target' "$u")" 1 "unit: ordered after the shutdown target"
# else exit.target would have to cancel its job, which uwsm queues as irreversible: the user manager
# then refuses to exit, and every shutdown from Tinkero waits a minute. app.slice, where a unit is
# put by default, passes its own stop on, so the unit sits in the root slice, as GNOME's do.
assert_eq "$(grep -cx 'DefaultDependencies=no' "$u")|$(grep -c '^Conflicts=' "$u")|$(grep -cx 'Slice=-.slice' "$u")" "1|0|1" "unit: a shutdown does not have to stop it"
assert_eq "$(grep -cx 'ExecStart=/usr/bin/tinkero-session-end' "$u")" 1 "unit: runs the command"
assert_eq "$(grep -c '\[Install\]' "$u" "$di" | awk -F: '{s+=$2} END {print s}')" 0 "no [Install] in either file"
assert_eq "$(grep -cx 'Wants=tinkero-session-end.service' "$di")" 1 "drop-in: the shutdown target wants the sweep"
rm -rf "$d"; finish
