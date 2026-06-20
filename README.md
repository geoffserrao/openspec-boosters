# openspec-boosters

A **booster pack** for [OpenSpec](https://openspec.dev) on [Claude Code](https://claude.com/claude-code):
extra `opsx:` slash commands that layer *on top of* OpenSpec, in a repo I actually control. OpenSpec stays
a separate dependency (its skills + base commands come from its CLI) — this repo only carries my additions,
so there's no upstream to track and nothing to keep in sync.

## The boosters

| Command | What it does |
|---|---|
| **`/opsx:review-proposals [change]`** | Adversarial multi-agent **design review** of proposed change(s) *before* implementing: independent reviewer lenses fan out, every finding is refuted-or-confirmed by a skeptic that re-reads the source, then a lead agent synthesizes a prioritized per-change report. No arg → reviews all active changes. |
| **`/opsx:review-apply [change]`** | Adversarial multi-agent **code review** of an implemented change *before* archiving: completeness (tasks truly done), correctness (bugs/edge cases), and **spec conformance** (each requirement/scenario implemented *and* tested). Outputs a requirement → implemented?/tested? matrix and a `ready-to-archive` / `needs-work` verdict. Runs the project's typecheck + tests first. |

Both drive Claude Code's Workflow tool (the multi-agent fan-out), ground every finding in `file:line`, and
stay read-only until you accept a fix. They slot into the OpenSpec loop as quality gates:

```
explore → propose → [review-proposals] → apply → [review-apply] → sync → archive
```

## Setup

1. Install OpenSpec itself (the CLI provides the base `opsx:` commands + skills):
   ```sh
   # however you install it — e.g. brew install openspec — then in a project:
   openspec init --tools claude
   ```
2. Install these boosters globally (symlinks into `~/.claude`, so they ride alongside OpenSpec in every
   project and edits here propagate):
   ```sh
   ./install.sh            # ./install.sh --uninstall to remove
   ```

Prefer per-project? Just copy `commands/opsx/*.md` into a project's `.claude/commands/opsx/`.

## Adding more boosters

Drop new command files in `commands/opsx/` (keep the `opsx:` namespace), or custom skills in `skills/<name>/`
(each with a `SKILL.md`). Commit, and they're live everywhere on the next session — `install.sh` picks up
anything in those folders.

## License

MIT (see `LICENSE`). OpenSpec is a separate project with its own license.
