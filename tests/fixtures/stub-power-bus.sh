#!/bin/bash
# A stub busctl: the power profile service that tuned-ppd and power-profiles-daemon offer, with the
# active profile in the file $POWER. No such file: no service answers.
[[ -z ${LOG:-} ]] || echo "busctl $*" >> "$LOG"
case "$*" in *OnBattery*) echo "b false" ;; *PowerProfiles*) [[ -e $POWER ]] || { echo "Failed to get property: no such name" >&2; exit 1; }
  case "$*" in *set-property*) echo "${*: -1}" > "$POWER" ;; *ActiveProfile*) printf '{"type":"s","data":"%s"}\n' "$(cat "$POWER")" ;; *) echo '{"type":"aa{sv}","data":[{"Profile":{"type":"s","data":"power-saver"}},{"Profile":{"type":"s","data":"balanced"}},{"Profile":{"type":"s","data":"performance"}}]}' ;; esac ;; esac
