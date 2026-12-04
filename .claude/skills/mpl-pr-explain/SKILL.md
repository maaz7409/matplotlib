---
name: mpl-pr-explain
description: Explain a Matplotlib issue and the user's local fix for it from scratch, in a long, simple, richly visualized Claude Docs doc (background, bug, root causes, the fix line by line, tests, review, path to a PR). Use when the user runs /mpl-pr-explain with an issue number whose fix lives in the working tree, a parked patch, a worktree, a stash or a branch.
argument-hint: <issue number> [what to focus on or explain extra]
disable-model-invocation: true
---

# /mpl-pr-explain

Input: `$ARGUMENTS`. The first `#1234` or bare number in it is the issue. All other words are the
user's focus: give those topics extra depth and extra pictures, wherever they fall in the outline below.

The goal: a reader who knows Python but not this corner of Matplotlib reads the doc top to bottom and
understands the issue, the fix, and enough to open the PR and answer reviewers. The model is the doc
made for #18530 ("Issue #18530 from scratch", https://claude.ai/artifact/Stj7JCTPsGdqreJ3uqsYwL).
Match its tone and depth. Use **more** visuals than it has, especially in the later parts.

Repo: `/home/ubuntu/work/matplotlib`. Python: `/home/ubuntu/miniforge3/envs/mpl-dev/bin/python`
(editable install). Scratch files go in the session scratchpad, never in the repo.

## Step 1: find the fix (one command, before anything else)

```bash
.claude/skills/mpl-pr-explain/scripts/find_fix.sh <N>
```

It lists, read-only, where the fix may live: live working-tree edits (and which parked patch they
equal), `Issue-search/patches/issue-<N>.patch` (+ `-commits/`), the README's branch for the issue,
worktrees, stashes made on that branch, and branches or commits that mention `#N`.

- Nothing found: stop. Tell the user what was searched, and ask where the fix is. Don't create a doc.
- Several copies: compare them (`cmp`, or `diff` the patch bodies). Identical: name them all and use
  one. Different: ask which one to explain.

## Step 2: create the doc skeleton (right after Step 1 finds the fix)

Create the doc before any further research, following the Claude Docs server instructions: birth
`batch`, then the open line, then `guide(["topic.index"])`, `guide(["topic.diagram"])` and
`guide(["topic.uploads"])` (and `["topic.charts"]` in its own call if a part will chart 5+ numbers).

- Title: `Issue #<N> from scratch: <plain-words summary of the bug>`. If the issue title is not known
  yet, run `gh api repos/matplotlib/matplotlib/issues/<N> --jq .title` first (a one-second call).
- Byline: exactly the as-of date chip · the `me` mention.
- One pending block per part below, with intents that name the planned pictures. The background
  parts are planted generically ("Part 2: the objects involved, with a diagram of who owns what") and
  get their real headings when filled.
- Always make a **new** doc. Never edit an earlier doc for the same issue unless the user asks.

## Step 3: make the fix runnable

Real numbers come from running code. The fix must be the live working-tree edit.

- Already live (find_fix says `live edits == issue-<N>.patch`, or the diff is clearly this fix): go on.
- Another fix is live, or the tree is clean: ask the user with AskUserQuestion before touching the
  tree. Offer "make #N live (park the current fix first)" or "explain from the patch without running
  it". If they choose to make it live, follow `Issue-search/patches/README.md` exactly:
  1. Park the live fix and `cmp`-check the saved patch.
  2. `git branch -f <branch> main` if the empty issue branch is behind.
  3. Switch, then `git apply` (or `--3way`).
  - Never use stash as the only copy of anything.
- Rebuild check: `PATH=/home/ubuntu/miniforge3/envs/mpl-dev/bin:$PATH <python> -c "import matplotlib"`.
  - "Could not detect Ninja": the PATH prefix fixes it.
  - `bytecode stream ... generated with LTO version X instead of the expected Y`: stale objects
    from an older compiler. Run `PATH=…/mpl-dev/bin:$PATH ninja -t clean` in `build/cp314`, then
    import again (takes ~2 min).
- Static fallback (user declined): skip every run below, say so in the doc's opening part, and
  label numbers as from reading the code, not from running it.

## Step 4: research (fill the doc as you go, one part per call)

Gather these. Write each part as soon as its facts are in; don't hold everything until the end.

- **The issue:** `gh api repos/matplotlib/matplotlib/issues/<N>` (body, labels, dates) and
  `/comments`. Quote who said what, by GitHub handle.
- **Competing or related PRs:** `gh api "repos/matplotlib/matplotlib/issues/<N>/timeline?per_page=100" --paginate`,
  filtered to `cross-referenced` events with `.source.issue.pull_request`. For each open PR, read its
  diff (`gh pr diff`) to say whether it really fixes the same thing.
- **The code:** the whole patch, every function each hunk touches, and the base-class or helper
  methods those call or override. Quote real code with `file:line`.
- **The PR template:** `.github/PULL_REQUEST_TEMPLATE.md`, read fresh each time.

## Step 5: experiments (every number in the doc comes from here)

Run with `scripts/ab_run.sh`. It runs the same command with the fix, then with the fix's non-test
source edits reverted, and restores the fix on exit, checking it byte-for-byte:

```bash
SNAP_DIR=<scratch>/snap .claude/skills/mpl-pr-explain/scripts/ab_run.sh <scratch>/repro.py
SNAP_DIR=<scratch>/snap .claude/skills/mpl-pr-explain/scripts/ab_run.sh -m pytest -q -p no:cacheprovider <test file> -k <name>
```

Collect at least:

1. **The issue's reproduction**, with and without the fix.
2. **An internals table:** the same question asked of every object or step involved, at each relevant
   moment (e.g. before draw / after draw), with and without the fix. This table is what lets the
   reader see each root cause separately.
3. **The new tests**, with the fix (pass) and without it (fail). Keep the exact failing assert text.
4. **Neighbouring test files** (same module, plus layout or base-class tests if the fix touches
   shared behaviour). Give pass/skip counts.
5. **Edge cases:** every value of each enum-like parameter, before and after the first draw, a dpi or
   size change, hidden parts, empty strings, NaN/inf, degenerate input (zero-length, empty arrays),
   and any interaction the fix might change (layout, `bbox_inches='tight'`, savefig, picking).
   Record the result for each, and flag anything infinite, negative or surprising.
6. **Regression check:** output that should not change (layout positions, image sizes) is identical
   with and without the fix.

Lint with whatever the env has. ruff isn't installed in `mpl-dev`, so say so if it can't run.

## Step 6: review the fix

Write findings in four kinds:
- **fix before PR:** wrong comments or docs, real bugs.
- **optional:** polish or robustness.
- **out of scope / known limitation:** say whether it is a regression.
- **note:** release-note need, stub/stubtest, related PRs.

Each finding gets the evidence (a number you measured), plain words, and a suggested change.
Release notes go in `doc/release/` or `doc/api/next_api_changes/` only for features or API and
behaviour changes. Say which applies.

## Step 7: the doc's outline

Each part starts with its point in one sentence. Plain words, short sentences, every term explained
the first time it appears and again in the glossary. Real numbers only (from Step 5), with units.
The issue's own example is the running example through the whole doc.

0. **The whole story in one paragraph** + how to read the doc (which parts are background, which are
   the bug and fix), the commit it was verified on, and where the fix lives.
1. **The feature from zero**: what the plotted thing or feature is, with the data behind it (a table)
   and minimal code. *Picture: a rendered example plot, annotated.*
2. **The objects involved**: the user-facing call and its arguments (a table), the objects it creates
   and which object owns which. *Pictures: an anatomy render (e.g. every value of a key parameter side
   by side) + an ownership-tree widget.*
3. **The Matplotlib machinery involved**: only what this bug needs, e.g. artists and `draw()`,
   laziness, transforms and coordinate systems, units, autoscaling, the event loop, backends.
   *Pictures: a widget per mechanism (flow, or tree), plus a worked numeric example table.*
4. **More background as needed**: e.g. bounding boxes, `Bbox.null()` vs the zero box, `union`; what
   downstream users (layout, xarray, …) do with the API. *Picture: a rendered, labelled example.*
5. **The bug, step by step**: the report and its history (who said what, when), the reproduction with
   each line explained, the internals table without the fix, and what each row reveals, then the same
   table with the fix. *Pictures: a before/after render + a "who answers what" widget.*
6. **Why it happens**: one subsection per root cause, each with the real code quoted and explained,
   and which table row it causes. *Pictures: a before-vs-after call-flow widget + a timeline or
   sequence widget of WHEN things are computed (create → measure → draw) before and after.*
7. **The fix, piece by piece**: every hunk shown with `+`/`-` lines, then a numbered walkthrough of
   each line in plain words. Also: why this approach and not the obvious alternative (with evidence),
   and why behaviour that must not change doesn't. *Pictures: a "code moved / added" widget showing
   the functions before and after + a data-flow widget of the new code path (inputs → transforms →
   result).*
8. **How the tests prove it**: the test code, each line read slowly, a table of assert → plain words →
   which mistake it catches, the failing output without the fix, and the run command. *Pictures: a
   rendered geometry figure of what the test checks + a test-matrix widget (case × with/without fix,
   pass/fail coloured).*
9. **Review**: verdict first. What was checked (a list), then each finding as its own subsection.
   *Pictures: an edge-case results grid widget (input → result, status-coloured), and a render of any
   limitation or finding that is visual.*
10. **From here to a PR**: current state (branch, uncommitted files, backups), a `- [ ]` checklist,
    exact commands (commit, push to `origin`, `gh pr create -R matplotlib/matplotlib --web`), and the
    template part by part.
    - **The template says the PR summary must be "in your own words (no AI please)".** Give the
      points to cover, never ready-made summary text.
    - **AI Disclosure is required.** Tell the user to state their AI use honestly.
    - A quality-check table: box, mark, why.
    - What happens after: CI jobs, reviews, rebases, cleanup of patch, `keep/` branch and README
      table after merge.
    - *Picture: a roadmap widget from now to merge with its gates (CI green, approvals).*
11. **Glossary**: one table of every term, sorted A–Z.

Aim for 14 or more pictures in all: at least one per part from Part 1 on, and two or more per part
from Part 5 on. Extra focus topics from `$ARGUMENTS` get their own subsection and picture.

## Pictures: how to make them well

**Rendered Matplotlib figures** (PNG, made by running the fix):
- Agg backend, dpi 100–120, about 8–10 × 3.5–4.6 inches.
- Colours mean the same thing everywhere: red = the bug / old result, green = the fix / new result,
  blue = a part or helper. Label the marks with the real values (pixel corners, sizes).
- Use non-degenerate data. For example, an all-zero quiver blows up the arrow scale; hide a helper
  artist with `set_visible(False)` instead of feeding it zeros.
- Leave room for captions (`fig.subplots_adjust(bottom=…)`). Then **look at every PNG with Read
  before uploading** and fix any cut-off text, overlapping labels or misleading geometry.
- Keep the generating script in scratch, so a figure can be fixed and re-rendered.

**Widgets** (Claude Docs diagrams):
- Follow `topic.diagram` exactly: one module, tokens for colours, a literal `data-claude-text-id` on
  every typed label, a named `<g data-claude-anchor>` per box, and box widths counted against the
  text.
- Create it in one `batch` with the prose `replace` that embeds it. The widget's `parent` is the
  **tab file id** (`lids.f` from the birth ack), not the body id.
- **Screenshot every widget** after publishing (`read` … `{"kind":"screenshot"}`), and fix overlaps,
  cut words or loose parts with `draft-edit` + `publish`.
- The title states the finding ("Before, the key never asks its arrow and label; after, it unions
  their boxes"), not the topic.

## Claude Docs mechanics that bit last time

- **Order:** prose and widgets per part while the user watches. **Uploads only after no pending block
  is left.** Then:
  1. `upload_asset` all PNGs to the doc's slug in one call.
  2. `create` one blob per asset; a single `batch` of `create blob` members works.
  3. One `update` that inserts `![alt](blob/<id>)` plus a one-to-two-sentence caption paragraph
     after the right block ids (taken from the fill acks).
  4. Fix any "see the picture at the end" wording to "below".
- **`find` targets** match the letters as the doc reads them. Quote without markdown markers (no
  backticks or `**`), or you get `find_none`; the error's `near` shows the right text.
- **`"as":"text"` replacements inherit the formatting of the run they replace.** Replacing inside a
  code-formatted run makes the new words code too. To change mixed formatting, replace the whole
  block: `{"kind":"blocks","ids":[<id>]}` with `ifHash` + `ifRev` from the last ack, `"as":"markdown"`.
- **Ids are always in full form** (`<session>.<n>`), copied from acks.

## Finish

- The working tree ends exactly as Step 3 left it. `ab_run.sh` prints "fix restored, identical to
  snapshot"; if it ever warns, stop and repair before anything else. Never commit, push, or open the
  PR yourself (the user's standing rule: fixes stay uncommitted until they ask).
- If Step 3 changed state (parked a fix, switched branch, cleaned the build), say so in the chat.
- Chat: one line with the doc's title as a link and what they can do (read, edit inline, comment),
  plus at most one line on anything new and important, such as a finding that must be fixed before
  the PR.
