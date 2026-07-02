# Tooling variants for PR trains

Read this when the user has (or wants) a dedicated stacking tool. The SKILL.md
covers plain git + `gh`, which always works. These tools automate branch
creation, retargeting, and restacking on top of that.

## Detecting what's in use
- Graphite: `gt --version`, presence of `.graphite_*` or `gt` in shell history.
- ghstack: `ghstack --version`, `.ghstackrc`.
- git-spr: `git spr --version`.
- git-machete: `git machete --version`, a `.git/machete` file.
If none are present and the user hasn't asked for one, stay on plain git + `gh`.

## Graphite (`gt`) — most common
Branch-per-commit model; each commit can be its own PR.

```bash
gt create -m "pr-1: foundation"   # creates branch + commit on top of current
gt create -m "pr-2: core logic"   # stacks on pr-1 automatically
gt create -m "pr-3: wiring"
gt submit --stack                 # pushes all + opens/updates PRs with correct bases
```
To split existing uncommitted work, stage slices with `git add -p` between
`gt create` calls, exactly like Path B in SKILL.md but letting `gt` own the
branching and submission. Restack after edits: `gt restack`. Sync after a merge:
`gt sync` (auto-retargets and removes merged branches).

## ghstack (PyTorch-style, Phabricator-like)
Operates on a *single* branch's commit history; each commit becomes one PR.

```bash
# Arrange the branch so each commit = one intended PR (use interactive rebase):
git rebase -i main
ghstack                            # creates/updates one PR per commit, stacked
```
Editing a lower commit then re-running `ghstack` updates the whole stack. Commit
messages drive PR titles/bodies, so write them well.

## git-spr
Similar to ghstack — one PR per commit on one branch.
```bash
git spr update                     # syncs the whole stack of commits to PRs
```

## git-machete
Tracks the branch tree explicitly; great for managing/retargeting an existing
hand-built stack rather than creating it.
```bash
git machete discover               # infer the stack from existing branches
git machete traverse               # walk the stack, rebasing/pushing each rung
git machete status                 # visualize the tree and out-of-sync rungs
```
Use this when branches already exist (e.g., the plain-git path above) and the
user wants ongoing restack/retarget automation.

## Choosing
- Want one-PR-per-commit and clean history discipline → ghstack or git-spr.
- Want flexible branch-per-PR with strong UI/CLI ergonomics → Graphite.
- Already have hand-made branches, just want to manage them → git-machete.
- No tool / can't install one / unsure → plain git + `gh` from SKILL.md.