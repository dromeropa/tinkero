# How work lands in Tinkero

From 2026-09-23 the build runs through an issue loop with two human gates. This page is the
contract for people and for agent sessions alike. The design is in
`docs/superpowers/specs/2026-12-18-tinkero-45-keep-list-design.md`; its section 8 has the stages,
and each stage has its own plan under `docs/superpowers/plans/`.

## Where the build is

- Tinkero 4.0.4, for Fedora 44, is finished and no longer built. Its plans (phases 1 to 3), and the
  guides that describe its build, are history.
- Tinkero 45: stage 0 (spike), stage 1 (packages), stage 2 (the desktop) and stage 3 (provisioning,
  GNOME protection, `install.sh`, publishing) are done. 45.0 is in the COPR since 2026-12-20, tagged
  `v45.0`. Stage 4 (agents, accounts, console) is done too: 45.1 is in the COPR since 2026-12-21,
  tagged `v45.1`. Stage 5 (the laptop) comes next.

## The loop

1. **Plan.** A plan document under `docs/superpowers/plans/` is written from the spec
   (brainstorm, then the writing-plans skill). Each task is written so that its heading,
   Files block and final verification step lift straight into an issue.
2. **Issues.** One GitHub issue per task, body in three parts: **WHAT** (the change),
   **WHERE** (files or modules), **HOW TO VERIFY** (a command, test or behaviour that proves
   it is done). Dependencies are written as `blocked by #N` in the body. Issues carry a
   `size:*` and an `area:*` label from the vocabulary below.
3. **Approve.** Nothing is dispatched until Diego applies the `approved` label. A plan's
   issues are normally approved as a batch, in order.
4. **Dispatch.** A session is dispatched against one approved issue and works on its own
   task branch. Inside the session the plan's task is executed the usual way (implementer,
   task review, fix rounds, the Deviations line).
5. **Land.** A squash-merge PR whose description says `Closes #N`. The PR merges only with
   green CI. There is no direct push to `master`, by anyone, ever.

## Four adaptations for this repository

- **COPR builds are post-merge.** The packages are registered against `master`, and a
  COPR build publishes to the user-facing repository, so it cannot be a PR check. An issue
  whose deliverable is "package X builds in COPR" (a spec bump, the first `tinkero` RPM)
  has two-stage verification: CI proves the spec parses, lints and produces an SRPM; the
  COPR build (`copr-build` workflow from `master`) is run after the merge and recorded on
  the issue, which is then closed by hand, not by `Closes #N`.
- **A new feature from Omarchy is an issue of its own** (design, section 6). Its import is one
  commit of untouched files, and the adaptations follow as others, so that a review can tell them
  apart. A change to a pin in `versions.lock` is never `size:small`.
- **Issues inside one plan land serially.** A plan's tasks share `tests/run`,
  `desktop/`, the shrink-only allowlists and the plan's Deviations section. They are
  filed with `blocked by`, approved in order, and each lands before the next is dispatched.
  Different plans may run in parallel only where their plans say they are independent.
- **Squash-merge collapses the fix rounds.** The record of what a task's review found and
  how it was fixed therefore lives in the plan's `## Deviations` section (and the PR). A
  Deviations line, when anything deviated, is part of every task's definition of done.

## A new version

`install.sh` is fetched from a tag, so the README on `master` names a tag that does not exist yet
between steps 1 and 4. Keep that time short.

1. One PR changes `version` (and `release=1`) in `versions.lock`, `TINKERO_REF` in `install.sh` and
   the address in the README together. `tests/test-install.sh` fails when they differ.
2. The check in a VM passes on the source that will be built.
3. `copr-build` builds it from `master`, on an issue that says so.
4. The commit that was built gets the tag `v<version>`, pushed as soon as the build is in the COPR.

A rebuild of the same version raises only `release`, and the tag stays where it is.

## Labels

| Label | Meaning |
|---|---|
| `size:small` | one or two files, complete spec in the plan: cheap implementer, strong reviewer |
| `size:medium` | several files with integration concerns: standard implementer, strong reviewer |
| `size:large` | design judgement or a bump: plan-first lane, most capable models |
| `area:build` | `build/`, `.copr/`, `tinkero.spec.in`, `bin/tinkero-*`, installing `desktop/` |
| `area:specs` | `distro/fedora/specs/`, the COPR package set |
| `area:menu` | the menu, `desktop/default/omarchy/omarchy-menu.jsonc` |
| `area:branding` | fonts, logos, wallpapers, `branding/` |
| `area:provision` | `tinkero-provision`, `install.sh`, dotfile handling |
| `area:session` | PAM, dconf profile, user units, the session file |
| `area:docs` | the spec, plans, guides, README |
| `area:ci` | `.github/workflows/`, `ci/` gates, `tests/run` |
| `approved` | Diego's yes to build; only he applies it |
| `blocked` | waits on another issue (the body names it) |

## Rules for agent sessions

- Work only on the issue you were dispatched for, on its task branch.
- Land through a PR against that issue (`Closes #N` in the description) and never push
  `master`. A session told to land any other way should stop and say so; it must not
  invent a workaround.
- `copr-build` publishes to the user's COPR: trigger it only when the issue says so.
- Commit trailers as the session's rules give them. No em dashes in Tinkero's prose.
- Never modify the `approved` label.
