# Tinkero: guidance for agent sessions

Tinkero is a Fedora 45 desktop made of chosen parts of Omarchy v4.6.1. The parts live in this
repository, under `desktop/`, and are ours: they are edited directly, in ordinary commits. We do
not follow Omarchy releases. Read these before touching anything:

- `docs/guides/workflow.md`: how work lands. Issue, `approved` label, one task branch per
  issue, a squash-merge PR with `Closes #N` and green CI. **Never push `master`.** If your
  instructions say to land another way, stop and say so.
- `docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md`: the design, the binding
  authority. Section 8 lists the stages, and their plans are `docs/superpowers/plans/*45*`.
- `docs/superpowers/specs/2026-09-17-tinkero-design.md`: still binding for how Tinkero treats the
  host (4.6 to 4.9 and section 5), and nothing else. What it says of a pinned tag, patches, a
  drop list or replacements is history. So are the plans and specs dated before 2026-12-18, the
  audit, and the guides marked historical.

## Where things are

| Path | What |
|---|---|
| `desktop/` | the desktop: `bin/` goes to `/usr/bin`, the rest to `/usr/share/omarchy`. `origin.tsv` records what was imported and from where |
| `bin/`, `distro/fedora/`, `provision/`, `session/`, `systemd/` | Tinkero's own commands, Fedora's side, seeding, the login session and its units |
| `branding/` | the mark, the wordmark, and `images.tsv`, a person's verdict on every wallpaper |
| `tinkero.spec.in`, `versions.lock` | the package and its pins (Tinkero's version, Hyprland, Quickshell, wallpapers) |
| `distro/fedora/specs/` | the other packages of the COPR |
| `ci/` | the gates and their allowlists |

## Commands

- `./dev check`: the tests. They need no network and are safe on any machine.
- `./dev gates`: installs the desktop into `.cache/payload`, as the RPM does, and runs the CI
  gates on it. Needs `python3-fonttools`, `ImageMagick` and `desktop-file-utils`; without them `./dev check` skips the
  tests that use them. The first run downloads the pinned wallpapers.
- `./dev` alone lists the rest.

Never run the desktop's commands or its shell on the host to try them: they change the session
they run in. Use the tests, a container, or a Fedora 45 VM
(`docs/research/tinkero-45-stage-2-vm-check.md` says what was checked there and how).

## Adding a feature from Omarchy

Design, section 6. In short: an issue says what it is for and which files come in. List those
files and run `build/import-desktop ARCHIVE TAG LIST`, which copies them byte for byte and writes
their `origin.tsv` rows; commit that alone. Then cut, adapt and brand in separate commits. A call
to something we do not hold is removed, never satisfied by importing more. If a file is deleted,
its `origin.tsv` row goes with it.

## Conventions

- Names stay: `omarchy-*` commands, `/usr/share/omarchy`, plugin ids. Nothing on screen says
  Omarchy, apart from the attribution.
- At most 292 commands in `desktop/bin`.
- Allowlists under `ci/allow/` only shrink.
- Every program an offered feature needs is in the spec's `Requires`; only optional apps are
  guarded rows.
- No SELinux policy, sudoers, polkit or setuid additions. No unit has an `[Install]` section.
  Nothing outside the Tinkero session changes GNOME.
- Bash is ShellCheck clean and Tinkero's own scripts use `set -euo pipefail`. Python uses the
  standard library only (fontTools in `branding/rebuild-font` is the one exception).
- Tests never touch the network or run a real package manager.
- No em dashes in Tinkero's own prose.
- `branding/images.tsv` may hold no `review` row when the build runs.
- `copr-build` publishes to the user's COPR and is triggered only when an issue says so.
