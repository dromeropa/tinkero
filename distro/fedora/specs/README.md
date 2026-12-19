# The Tinkero package set

RPM specs for what Fedora lacks and Tinkero needs (design spec, section 4.1), built in
the COPR `dromero/tinkero` for `fedora-45-x86_64`.

## Provenance

Forked on 2026-09-22 from Omedora's packaging, `AndrewGaspar/omedora` branch `omedora-4`,
commit `9672f96fd49addfcc953a7c4ac3b7c9a5b45bca5`, directory `omedora/packaging/copr/`
(MIT licensed; see `../../../LICENSE` for Tinkero's own MIT terms). Changes at the fork:
`omedora-nerd-fonts` became `tinkero-nerd-fonts`; `uwsm` no longer recommends `wofi` or
`whiptail`; `srpm.sh` lost Omedora's self-source mode; `quickshell` later gained
`quickshell-pam-acct-mgmt.patch` (issue #46). Their comments still say "omedora" where they
describe history.

The Fedora 45 set (2026-12-19) moved Hyprland to 0.57.2 and Quickshell to commit `2b4501a`,
added `omasnap` and `omarchy-screensaver`, and dropped `tensaku` (replaced by omasnap), `ttfx`
(the screensaver has its library built in) and `voxtype` (its own project publishes an RPM). Each
spec's changelog has the details.

## Layout

- `<name>.spec` and `<name>.spec.sources`: the spec and the sha256 pins of its remote
  sources (`sha256sum -c` format). `tests/test-specs.sh` checks that every remote source
  has a pin and that the file is well-formed.
- `srpm.sh`: what COPR runs (through `.copr/Makefile`) in its networked SRPM step:
  fetch the sources with `spectool`, verify them against the pins, vendor Rust crates
  (`*-vendor.tar.zst`) or Zig packages (`*-zig-cache.tar.zst`), then `rpmbuild -bs`.
- `build-order.txt`: the order `build/tinkero-copr` submits builds in. The Hyprland stack
  has deep intra-stack BuildRequires; each `-devel` must be published before the next
  package builds.
- `macros.hyprland`, `herdr-libvt-only.patch`, `quickshell-pam-acct-mgmt.patch`,
  `omarchy-screensaver-logo.txt`: local sources four specs need. The last is a copy of
  `branding/logo.txt`, because `srpm.sh` takes local sources from this folder alone; the tests
  fail when the two differ.

## Where builds go

`build/tinkero-copr` sends every build to `fedora-45-x86_64` and registers every package with
Fedora 44 denied, so the 4.0.4 packages there are never rebuilt. The chroot has to exist in the
project first. `--chroot` replaces the project's whole list, so name both; leaving 44 out would
disable it:

    copr-cli modify dromero/tinkero --chroot fedora-44-x86_64 --chroot fedora-45-x86_64

## Bumping a package

1. Change `Version:` (and any pinned commit macro) in the spec; add a changelog entry.
2. Download the new source tarball(s) with `spectool -g -R <spec>` into a scratch
   directory, compute `sha256sum`, and replace the lines in `<name>.spec.sources`.
   A crate that `Cargo.lock` takes from git needs its own source entry in `%prep`, with the
   tag it names (`omarchy-screensaver.spec`, for ttfx).
3. `./dev check` (the static checks) and push: CI lints the spec and builds one SRPM.
4. Build on COPR: the `copr-build` workflow, or `build/tinkero-copr build <name>` locally
   with a token in `~/.config/copr`. Dependents of a bumped library need rebuilding too.
