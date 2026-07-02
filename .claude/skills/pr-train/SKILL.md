---
name: pr-train
description: Split a large branch, a big pull request, or a messy set of commits into a clean stack of small, dependent PRs (a "PR train" / stacked PRs). Use this skill whenever the user wants to break up a PR, split commits into multiple PRs, create a stacked-diff / PR stack / PR chain, untangle one giant branch into reviewable pieces, or asks "this PR is too big, how do I split it." Works whether the starting point is one branch with many commits, a pile of unstaged changes, or an already-open monster PR. Trigger even if the user doesn't say the exact words "PR train" — phrases like "break this branch into smaller PRs", "stack these changes", or "make this reviewable" all apply.
---

# PR Train: Splitting work into a stack of dependent PRs

A "PR train" (a.k.a. stacked PRs, stacked diffs, a PR chain) is a sequence of small branches where each one targets the previous one instead of `main`. Reviewers see small, logically-scoped diffs; the author keeps developing without waiting for each PR to merge. This skill takes one big chunk of work and turns it into such a stack.

## Core idea

```
main
 └─ pr-1  (foundation: types, deps, scaffolding)        → targets main
     └─ pr-2  (core logic, depends on pr-1)             → targets pr-1
         └─ pr-3  (UI / wiring, depends on pr-2)        → targets pr-2
             └─ pr-4  (tests / docs / cleanup)          → targets pr-3
```

Each branch contains *only* its own incremental diff. The whole train, squashed, equals the original work. When pr-1 merges to main, pr-2 is retargeted to main, and so on down the line.

## Step 0: Understand the situation before touching anything

Do NOT start creating branches until you know what you're splitting and how. Gather:

1. **Where the work lives.** Is it committed on a branch? Uncommitted in the working tree? An open PR? Run `git status` and `git log --oneline main..HEAD` (substitute the real base branch) to see.
2. **The base branch.** Confirm whether it's `main`, `master`, `develop`, etc. Don't assume — check with `git remote show origin | grep "HEAD branch"` or ask.
3. **The split plan.** How should the work be divided? Propose a plan and confirm it with the user before executing — re-slicing after branches exist is painful. See "How to choose the split" below.
4. **The tooling.** Ask or detect whether they use a stacking tool (Graphite `gt`, `git-spr`, `ghstack`, `git-machete`) or plain git + `gh`. The mechanics differ — see `references/tooling.md`. Default to **plain git + `gh`** if nothing is set up, since it works everywhere.

Always create a safety branch first so nothing is lost: `git branch backup/pre-train-$(date +%s)`.

## How to choose the split

The goal is a stack where each PR is independently understandable and ideally independently *buildable*. Good seams, roughly in dependency order:

- **Foundation first**: dependency bumps, config, new types/interfaces, scaffolding, migrations. Things later PRs import.
- **Pure logic next**: the core algorithm or business logic, with its unit tests.
- **Integration / wiring**: hooking the logic into routes, UI, CLI, etc.
- **Polish last**: docs, extra tests, cleanup, renames.

Heuristics:
- Aim for **< ~400 lines of diff per PR** as a soft target; smaller is better for review.
- Each PR should leave the tree in a **compiling / passing state** where feasible. A reviewer should be able to reason about it alone.
- Split by **layer or concern**, not by file count. "All the backend" then "all the frontend" is fine; "files A–F then G–L" is not.
- Keep **pure refactors separate from behavior changes** — mixing them is the single biggest reason PRs are hard to review.

If existing commits already map cleanly onto these seams, reuse them. If they're messy (WIP commits, "fix typo", interleaved concerns), plan to re-slice by content rather than by commit boundary.

## Two execution paths

Pick based on what Step 0 found.

### Path A — Commits already line up with the plan

When the commit history is clean and each planned PR = a contiguous run of commits, just cut branches at the boundaries.

```bash
# Say the plan is: commits A,B → pr-1 ; C,D → pr-2 ; E → pr-3
# with the base branch = main, original work on branch `feature`.

git checkout main
git checkout -b feature-pr-1
git cherry-pick A B          # or: branch already points here, reset to the commit

git checkout -b feature-pr-2 # branches off pr-1, inheriting A,B
git cherry-pick C D

git checkout -b feature-pr-3 # branches off pr-2
git cherry-pick E
```

Each branch now contains only its own new commits on top of the previous branch. Often simpler: create the branch at the right commit directly.

```bash
git branch feature-pr-1 <sha-of-B>
git branch feature-pr-2 <sha-of-D>
git branch feature-pr-3 <sha-of-E>   # = original tip
```

This works because each branch *includes* its ancestors' commits; the *PR diff* is computed against its base branch, so each PR shows only the incremental change.

### Path B — Need to re-slice the content (most common with real-world messy branches)

When commits are tangled, rebuild the stack from a clean base by staging the right hunks into each branch. The reliable, tool-agnostic way is **interactive staging** rather than trying to untangle history.

```bash
git checkout main
git checkout -b feature-pr-1

# Bring in ALL the final changes from the original branch as unstaged edits,
# without committing them, so you can portion them out:
git checkout feature -- .        # working tree now matches the full feature
git reset                        # unstage everything; edits remain in working tree

# Now stage only what belongs in pr-1, using patch mode for sub-file control:
git add -p path/to/foundation/...   # 'y'/'n'/'s'(split)/'e'(edit hunk) per hunk
git add path/to/whole/new/files
git commit -m "pr-1: foundation"

git checkout -b feature-pr-2      # carries pr-1's commit
git add -p ...                   # stage the next concern from remaining working-tree edits
git commit -m "pr-2: core logic"

git checkout -b feature-pr-3
git add -A
git commit -m "pr-3: wiring + tests"
```

Key facts that make this safe:
- After `git checkout feature -- .` the working tree holds the *complete* end state. Each subsequent branch commits a slice; whatever you don't stage stays as pending edits and rides along to the next branch.
- Use `git add -p` and choose `e` to hand-edit a hunk when a single hunk mixes concerns.
- After the last branch, run `git diff feature` — it should be **empty**, proving the stack reconstructs the original exactly. If it's not empty, you dropped something; stage it into the appropriate branch.

For migrating an *already-open* PR's branch, treat its branch as `feature` above.

## Verifying each rung

Before opening PRs, sanity-check the stack with the bundled script. It confirms each rung descends from the previous one, prints the incremental diffstat reviewers will see, and verifies the top of the stack reconstructs the original branch exactly:

```bash
# scripts/verify_stack.sh <base> <branch1> ... <branchN> [--orig <original-branch>]
bash scripts/verify_stack.sh main feature-pr-1 feature-pr-2 feature-pr-3 --orig feature
```

It exits non-zero (and says which rung) if any branch isn't a proper descendant of its parent or if changes were dropped/added during the split, so don't open PRs until it passes. Pass the path relative to wherever the skill is installed.

If you ever need to check by hand instead, the script just wraps these:

```bash
# Each PR's true diff (what reviewers see) = branch vs its parent:
git diff main..feature-pr-1
git diff feature-pr-1..feature-pr-2
git diff feature-pr-2..feature-pr-3

# The union must equal the original:
git diff feature..feature-pr-3   # MUST be empty
```

If a PR is meant to build/pass on its own, check it out and run the build/tests there. Note any rung that can't stand alone so the PR description can say "depends on #<n>".

## Pushing and opening the PRs

Push all branches, then open each PR against its parent (not main):

```bash
git push -u origin feature-pr-1 feature-pr-2 feature-pr-3

gh pr create --base main            --head feature-pr-1 --title "..." --body "..."
gh pr create --base feature-pr-1    --head feature-pr-2 --title "..." --body "..."
gh pr create --base feature-pr-2    --head feature-pr-3 --title "..." --body "..."
```

Every PR body should include a **stack map** so reviewers understand the chain. Use this template:

```markdown
**Part N of M of the <feature> stack.**

| # | PR | Status |
|---|----|--------|
| 1 | #101 foundation | ⬅ you are here |
| 2 | #102 core logic | |
| 3 | #103 wiring + tests | |

⚠️ Review/merge in order. This PR targets `feature-pr-(N-1)`, so the diff above is incremental.

## What this PR does
<scope of just this rung>
```

## Maintaining the train as it merges or changes

- **Bottom merges**: after pr-1 merges into main, retarget pr-2 to main (`gh pr edit <pr-2> --base main`) and rebase it: `git checkout feature-pr-2 && git rebase --onto main feature-pr-1`. Repeat down the stack. GitHub auto-retargets the immediate child on merge but does **not** rebase history, so still rebase to drop the now-merged commits.
- **Review feedback on a lower rung**: commit the fix on that branch, then propagate upward with `git rebase --onto`. Conflicts are normal; resolve from the bottom up.
- **Don't force-push someone else's review mid-flight** without warning; coordinate.

If the user has a stacking tool, prefer its built-in restack/submit commands — they automate all of the above. See `references/tooling.md`.

## Communicating the result

After building the stack, give the user: the list of branches created, the PR-to-base mapping, the verification result (the "diff is empty" check), and a one-line summary of what's in each rung. If anything couldn't be cleanly separated (e.g., a file genuinely needed by two rungs), call it out explicitly rather than hiding it.