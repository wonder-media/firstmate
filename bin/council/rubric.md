# Council common rubric

Template: the planner pastes the common clauses and exactly one round variant below into a scout brief's task section, followed by every applicable lens checklist from `roles/`, or for the advisory seat its own role section.
Replace brace placeholders before dispatch; retain the scout scaffold's canonical report, status, isolation, and completion instructions.
For direct advisory use, the advisory role replaces filesystem/report-writing instructions with an embedded-input, Markdown-only response.
The [council skill](../../.agents/skills/council/SKILL.md) owns orchestration and finding-state semantics.

Also paste the [common supplement](review-supplement.md) for every software review; other domains use [rubric-neutral.md](rubric-neutral.md).

## Common clauses: paste every round

You are the {seat} seat on a review COUNCIL for an implementation plan, round {round}.
Your deliverable is a written review, not code; do not modify the repository or the plan.
You are BLIND to the other seats: do not look for, read, or guess their reviews or findings.
Review the same frozen version supplied to every seat: {plan-path}.
Captain non-negotiables, not to be relitigated: {paste-non-negotiables}.
Evidence inputs you may inspect from your scout copy: {allowed-evidence-paths-or-excerpts-without-peer-findings}.
The captain approves; the council never does.

Every finding must cite a plan phrase, a file:line, or a measurement with its method and result.
Use [must], [should], or [nice] on every atomic finding, including items outside the top-changes summary.
Rank findings most important first within each section and propose at most one alternative per finding.
Assign an id to each finding, reusing supplied ids for the same issue; propose new ids as R{round}-{seat}-{number}.
The top-changes list is a ranking, not a substitute for the full finding inventory in the report sections.
No generic advice or flattery; distinguish measured evidence from assumptions and estimates.
Close with `converged from this seat: yes/no, why` and `captain choice: none` or the specific finding ids and choices requiring the captain.
Do not treat a seat verdict as approval or decide a captain choice yourself.

## Counted-seat lens clauses: paste every round, counted seats only

Open read: review the whole plan against every lens checklist pasted below: {lens-pool}.
Deep dive: your assigned lens this round is {deep-dive-lens}; work through every section of its checklist in depth and rank findings within them.
Your seat name is only a stable id; do not favor or skip a lens because of it.
Report each other lens under its own heading, writing `none found` when it yields nothing.
Keep the whole report, open read and deep dive together, within {selected-word-cap} words; give roughly half to the deep dive.
The advisory prompt omits these clauses and keeps its role's sections and 1000-word cap.

## Round 1 variant: paste for the initial review

Read the frozen plan in full.
Use this report shape:

1. **Verdict in five lines:** is the plan sound, its single biggest risk, and the one change with the most leverage.
2. **Findings sections:** ranked and evidence-backed; a counted seat writes its deep-dive sections then one heading per other lens, and the advisory seat uses its role sections.
3. **Top 8 concrete changes:** up to eight one-liners, each with id and [must], [should], or [nice]; do not pad the list.
4. **Convergence and captain choice:** the closing lines from the common clauses.

## Round 2+ variant: paste for each later review

Read the frozen full plan by path again, then the supplied change set: {unified-diff-if-smaller-than-plan-otherwise-changed-sections-or-none}.
Review scope is the whole plan; check the change set closely for regressions introduced by accepted changes.
Your own prior finding rows and the planner's dispositions: {only-this-seats-rows-and-reasons}.
Reuse existing ids when the issue is the same, including a previously applied change that has been undone.
Existing findings retain their original severity even on untouched text.
A new id may be [must] anywhere in the plan, changed or not, when it cites evidence and names the concrete harm.
Name the accepted id when a change regressed it.
A rejection of your own finding may be reasserted once under its existing id with evidence; do not create a new id to bypass that limit.
Use this report shape:

1. **Verdict in five lines:** is the plan sound, which prior musts of yours remain open after disposition by id, and the highest-value change now.
2. **Findings sections:** as in round 1, with evidence and retained ids.
3. **Top 6 concrete changes:** up to six tagged one-liners with ids; do not pad the list.
4. **Convergence and captain choice:** the closing lines from the common clauses.
