# Project-Level Rules

> Moshajar's own rules, for every person and agent. They are read after `org.md`
> and `team.md` and win over the defaults there. The knowledge behind them is in
> `aidlc/spaces/default/knowledge/README.md`.

## Way of Working

- **Integration branch**: main
- **Changes reach main**: by pull request

The owner is the GitHub user `Hossara`. The owner decides.

**Session.** Start by reading these rules, the issue, its intent and the results of related work. Keep one topic per session. End by recording the result, so that the next session can go on without the chat.

**Path.** Take the lightest one that fits. AI-DLC asks for approval after every stage, so a one-line change does not go through it.

| Work | Path | Record |
| --- | --- | --- |
| A line or a text | issue, branch, pull request | the pull request |
| A small fix | issue, `/aidlc bugfix` | a short intent |
| A feature or a package | issue, `/aidlc classic` or `/aidlc feature` | a full intent and a release record |

**Links.** Every intent names its issue, and every issue links to its intent. Change the status of the issue in the session in which it changes.

**Pull request.** Say what changed, what was tested, what was not tested and how to go back.

**Models.** Sonnet 5.6 by default. Opus 5.6 for architecture, planning, KWin and OpenGL design, installs that need root, and migrations.

**Facts.** Technical facts come from the code, from KDE, Qt or distribution sources, or from the owner. Cite them.

**Ask first** about permissions, private data and anything on a user's live desktop.

## Walking Skeleton

## Testing Posture

- A test has to fail without the change. For a bug, write the test that shows it first.
- Name what was not tested. The test containers have no graphics card, so they say nothing about speed or real hardware.
- No tool measures coverage here. In place of a percentage, each acceptance criterion has a test or a check by hand that is written down.
- The commands and the checks before a release are in `aidlc/spaces/default/knowledge/aidlc-shared/testing.md`.

## Guard Policy

Mode: strict

## Deployment

- Users install from `main` and download plugins from the `plugins` release. Both are production, and there is no staging. The defaults "deploy on merge" and automatic merging into `main` do not apply here.
- After a change in `native/`, merge only when all four plugin archives with the new checksum are published. Write the commit and the checksum in the release record. If one of them cannot be read, stop.
- Changes to installs that need root, to the user's panels or settings, or to the move from the old name ship alone. Each needs a backup, a rehearsal in a test session, a way back and a check afterwards.
- A risky new feature gets a setting in `moshajar.conf` that is off by default.
- When `main` breaks an install or a desktop, write an incident report.
- How to publish and go back: `aidlc/spaces/default/knowledge/operations/runbooks/publish.md`.

## Code Style

- New files start with the two SPDX lines that the others have.
- Python uses only the standard library. Scripts pass `shellcheck -x`.
- `scripts/` is copied to users. Tools for developers go into `dev/`.

## Tech Stack

## Decided

The decisions, with date and person, are in `aidlc/spaces/default/knowledge/aidlc-shared/decisions.md`. A new decision replaces the old line there.

## Scope Overrides

## Forbidden

- NEVER merge to `main`, publish or change a release, or run a deploy without the owner's explicit approval. Only the owner's own message counts, not one from another agent. Archives that the Plugins workflow adds by itself are the one exception.
- NEVER put names, email addresses, host names or other private details into files, commits, issues or web requests. `Hossara` is the only name for the owner. This repository is public.
- NEVER commit secrets, backups, dumps or `.env` files. If one is already in git, say so without printing it.
- NEVER push the audit trail, raw requests, answers or the owner's notes. `dev/private-history` keeps them outside the repository.
- NEVER edit `native/effect/kwin-6.*` by hand. `native/effect/port.py` writes them.
- NEVER put a pattern on the desktop glass, or artwork of others into the repository.

## Mandated

- ALWAYS keep `main` installable.
- ALWAYS keep the user's pinned apps, panels, settings and wallpaper in an install or update, unless the user asks for the change.
- ALWAYS undo in `uninstall.sh` what the installer changes. New files in the user's home belong in `OWNED` in `scripts/common.sh`.
- ALWAYS let users download ready-made plugins. Compiling is only the fallback.
- ALWAYS check that text on glass is easy to read, in light and dark and on every screen.
- ALWAYS set Persian text in a plain font, from right to left.
- ALWAYS keep one valid version of a document and link it from the index. Move old ones to `aidlc/spaces/default/knowledge/archive/`.
- ALWAYS list contradictions between documents, or between a document and the code, for the owner. Do not choose silently.
- ALWAYS write technical documents in English. Persian ones end in `.fa.md`.

## Corrections
