#!/bin/bash
# build/tinkero-copr against a stub copr-cli that logs its argv and fails "add" for
# packages already registered.
source "$(dirname "$0")/lib.sh"
d=$(mktmp); mkdir -p "$d/bin"; export LOG=$d/log
cat > "$d/bin/copr-cli" <<'S'
#!/bin/bash
echo "copr-cli $*" >> "$LOG"
# fail all commands if FAIL_ALL is set
[[ ${FAIL_ALL:-} == 1 ]] && { echo "auth failed" >&2; exit 1; }
# add-package-scm fails for a package listed in $EXISTING, edit succeeds for it
if [[ $1 == add-package-scm ]]; then
  for a in "$@"; do [[ $a == --name ]] && next=1 && continue; [[ ${next:-} == 1 ]] && { name=$a; break; }; done
  grep -qx "$name" "$EXISTING" 2>/dev/null && exit 1
fi
exit 0
S
chmod +x "$d/bin/copr-cli"; export PATH=$d/bin:$PATH EXISTING=$d/existing; : > "$EXISTING"
T=$ROOT/build/tinkero-copr
assert_eq "$("$T" order | head -n1)" tinkero-nerd-fonts "order: first package"
assert_eq "$("$T" order | wc -l)" 23 "order: all 23"
"$T" build tinkero >/dev/null 2>&1; assert_eq "$?" 1 "the desktop package cannot be built until it is back in the order"
assert_eq "$("$T" order hyprutils glaze | paste -sd' ')" "glaze hyprutils" "order: subset keeps canonical order"
"$T" build nope >/dev/null 2>&1; assert_eq "$?" 1 "unknown package is an error"
: > "$LOG"; TINKERO_COPR_PROJECT=me/proj "$T" register glaze >/dev/null
assert_contains "$(cat "$LOG")" "add-package-scm me/proj --name glaze --clone-url https://github.com/dromeropa/tinkero.git --commit master --subdir distro/fedora/specs --spec glaze.spec --type git --method make_srpm --timeout 18000 --webhook-rebuild off --chroot-denylist fedora-44-*" "register: add with the SCM settings, Fedora 44 denied"
echo glaze > "$EXISTING"; : > "$LOG"; out=$("$T" register glaze)
assert_contains "$(cat "$LOG")" "edit-package-scm dromero/tinkero --name glaze" "register: falls back to edit when the package exists"
assert_contains "$(grep edit-package-scm "$LOG")" "--chroot-denylist fedora-44-*" "register: the edit denies Fedora 44 too"
assert_contains "$out" "updated:    glaze" "and says so"
: > "$LOG"; TINKERO_COPR_COMMIT=task/x "$T" build glaze hyprutils >/dev/null
assert_eq "$(grep -c build-package "$LOG")" 2 "build: one build-package call per package"
assert_eq "$(grep build-package "$LOG" | head -n1)" "copr-cli build-package dromero/tinkero --name glaze --chroot fedora-45-x86_64" "build: in order, waiting (no --nowait), for Fedora 45 only"
assert_eq "$(grep build-package "$LOG" | grep -vc -- '--chroot fedora-45-x86_64$')" 0 "build: no call leaves the chroot out, which would reach Fedora 44"
: > "$LOG"; TINKERO_COPR_CHROOT=fedora-46-x86_64 "$T" build glaze >/dev/null
assert_contains "$(cat "$LOG")" "--name glaze --chroot fedora-46-x86_64" "build: the chroot can be named"
for bad in fedora-44-x86_64 fedora-45 rawhide "" "fedora-45-x86_64 --background"; do
  : > "$LOG"; out=$(TINKERO_COPR_CHROOT=$bad "$T" all glaze 2>&1); rc=$?
  assert_eq "$rc" 1 "chroot '$bad' is refused"; assert_contains "$out" "TINKERO_COPR_CHROOT" "chroot '$bad': the message names the setting"
  assert_eq "$(wc -l < "$LOG")" 0 "chroot '$bad': nothing is called"
done
: > "$LOG"; out=$(TINKERO_COPR_DRY_RUN=1 "$T" build glaze 2>&1)
assert_eq "$(wc -l < "$LOG")" 0 "dry run calls nothing"; assert_contains "$out" "copr-cli build-package dromero/tinkero --name glaze --chroot fedora-45-x86_64" "dry run prints the command"
out=$(TINKERO_COPR_DRY_RUN=1 "$T" register glaze 2>&1)
assert_contains "$out" "copr-cli add-package-scm dromero/tinkero --name glaze" "dry run: register prints the add command"
assert_contains "$out" "registered: glaze (dry run)" "dry run: register says it is a dry run"
# the desktop package is built from the root, not from distro/fedora/specs; it is out of the
# real order for now, so a fixture order carries it
fx=$d/root; mkdir -p "$fx/distro/fedora/specs"; : > "$fx/tinkero.spec.in"; : > "$fx/distro/fedora/specs/glaze.spec"
printf 'glaze\ntinkero\n' > "$fx/distro/fedora/specs/build-order.txt"
: > "$LOG"; TINKERO_ROOT=$fx "$T" register tinkero >/dev/null
assert_contains "$(cat "$LOG")" "add-package-scm dromero/tinkero --name tinkero --clone-url https://github.com/dromeropa/tinkero.git --commit master --spec tinkero.spec --type git --method make_srpm" "register tinkero: no --subdir, --spec tinkero.spec"
if grep -qF -- '--subdir' "$LOG"; then
  not_ok "register tinkero: must not have --subdir"
else
  ok "register tinkero: no --subdir"
fi
: > "$LOG"; TINKERO_ROOT=$fx "$T" build tinkero >/dev/null
assert_contains "$(cat "$LOG")" "copr-cli build-package dromero/tinkero --name tinkero" "build tinkero: one build-package for tinkero"
assert_eq "$(TINKERO_COPR_DRY_RUN=1 "$T" all 2>&1 | grep -c '^copr-cli ')" 46 "dry run: all prints 23 register and 23 build commands"
out=$(FAIL_ALL=1 "$T" register glaze 2>&1); rc=$?
assert_eq "$rc" 1 "register: both calls failing is an error"
assert_contains "$out" "add-package-scm said: auth failed" "register: shows add's own error when both calls fail"
"$T" >/dev/null 2>&1; assert_eq "$?" 2 "no command prints usage and exits 2"
rm -rf "$d"; finish
