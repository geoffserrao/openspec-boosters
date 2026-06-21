---
name: "OPSX: Review Proposals"
description: Adversarial multi-agent design review of proposed OpenSpec change(s) — reviewer lenses find issues, a skeptic refutes/confirms each, a synthesizer gives a per-change verdict. Run after /opsx:propose and before /opsx:apply.
category: Review
tags: [workflow, review, artifacts, experimental]
---

Run an adversarial, multi-agent **design review** of one or more proposed OpenSpec changes —
*before* you implement them. Reviewer agents fan out across independent lenses, every finding is
independently refuted-or-confirmed by a skeptic that re-reads the source, and a lead agent
synthesizes a prioritized report. The goal: catch spec defects, cross-artifact inconsistencies,
shaky design decisions, infeasible tasks, and missing risks while they're still cheap to fix.

**Input**: Optionally a change name (e.g. `/opsx:review-proposals add-auth`). If omitted, review **all
active changes**. This reviews the planning artifacts (proposal / design / specs / tasks), not code.

**This command authorizes the Workflow tool.** Running it means launching a multi-agent workflow
(potentially dozens of agents). That is the intended behavior here.

---

**Steps**

1. **Resolve targets**
   - If a name is given, use it. Otherwise run `openspec list --json` and review every active change.
   - If there are no active changes, say so and stop (nothing to review).
   - For each target, run `openspec status --change "<name>" --json` and read its
     `artifactPaths.*.existingOutputPaths` to get the proposal / design / specs / tasks paths.

2. **Gather grounding context**
   - Read each change's artifacts.
   - Identify the real source files and the baseline specs (`openspec/specs/<capability>/spec.md`) the
     deltas touch — reviewers must ground every claim in a quote or `file:line`, not theorize.

3. **Launch the review workflow** (Workflow tool). Scale to the request: a few finders for one small
   change; a larger panel + cross-change lens for several changes or a "thorough" ask. Use this shape:

   ```js
   export const meta = {
     name: 'opsx-review-proposals',
     description: 'Adversarial design review of proposed OpenSpec changes',
     phases: [{ title: 'Review' }, { title: 'Verify' }, { title: 'Synthesize' }],
   }
   // CTX: repo facts + per-change artifact paths + baseline specs + key code paths.
   // Reviewers MUST read real files and cite quotes/file:line. A padded finding is worse than none.
   const LENSES = [
     { key: 'spec-quality',  focus: 'OpenSpec delta correctness & testability: SHALL/MUST normativity; every requirement has >=1 four-hash WHEN/THEN scenario; MODIFIED requirements copy FULL text and headers match the baseline spec; ADDED do not duplicate; scenarios are concrete/testable.' },
     { key: 'consistency',   focus: 'Cross-artifact alignment WITHIN a change: proposal <-> design <-> specs <-> tasks agree; every spec requirement has a task; every task maps to a requirement/decision; names consistent; non-goals not silently violated.' },
     { key: 'architecture',  focus: 'Design soundness vs the REAL code: hidden coupling, idempotency, failure isolation, migration safety, performance, security, the load-bearing decisions. Is each decision actually implementable as written?' },
     { key: 'tasks',         focus: 'Implementation feasibility & completeness of tasks.md: dependency ordering, missing steps (tests/migration/wiring/backfill), sizing, and landmines the tasks gloss over.' },
     { key: 'risks-gaps',    focus: 'Completeness critic / risk: what is missing or unstated? Backward-compat, ops, observability, security, data-loss, and claims asserted but not substantiated. What whole concern is absent?' },
   ]
   const FINDINGS = { type:'object', additionalProperties:false, properties:{ findings:{ type:'array', items:{ type:'object', additionalProperties:false, properties:{
     title:{type:'string'}, change:{type:'string'}, lens:{type:'string'}, artifact:{type:'string'}, location:{type:'string'},
     severity:{type:'string', enum:['blocker','major','minor','nit']}, claim:{type:'string'}, evidence:{type:'string'}, suggestion:{type:'string'} },
     required:['title','change','severity','claim','suggestion'] } } }, required:['findings'] }
   const VERDICT = { type:'object', additionalProperties:false, properties:{ isReal:{type:'boolean'},
     severity:{type:'string', enum:['blocker','major','minor','nit','invalid']}, confidence:{type:'number'}, reasoning:{type:'string'}, refinedSuggestion:{type:'string'} },
     required:['isReal','severity','reasoning'] }
   const REPORT = { type:'object', additionalProperties:false, properties:{ overall:{type:'string'},
     perChangeVerdicts:{type:'array', items:{type:'string'}}, blockers:{type:'array', items:{type:'string'}},
     majors:{type:'array', items:{type:'string'}}, quickWins:{type:'array', items:{type:'string'}},
     crossChange:{type:'array', items:{type:'string'}}, missedClasses:{type:'array', items:{type:'string'}},
     topRecommendations:{type:'array', items:{type:'string'}} }, required:['overall','perChangeVerdicts','topRecommendations'] }

   phase('Review')
   // finders = LENSES x CHANGES + one cross-change consistency finder.
   const found = await parallel([ ...finderTasks.map(t => () =>
       agent(`${CTX}\nCHANGE: ${t.change}\nLENS: ${t.lens.key} — ${t.lens.focus}\nReview ONLY this change through ONLY this lens; return your MOST MATERIAL findings (<=6, no padding), each grounded in a quote/file:line.`,
         { label:`review:${t.change}:${t.lens.key}`, phase:'Review', schema:FINDINGS })),
     () => agent(`${CTX}\nLENS: cross-change consistency — check shared surfaces, apply-order/dependency claims, and that delta specs do not conflict. change="cross-change".`,
         { label:'review:cross-change', phase:'Review', schema:FINDINGS }) ])
   // Barrier: dedupe across ALL findings before the expensive verify pass.
   const unique = dedupe(found.filter(Boolean).flatMap(r => r.findings))

   phase('Verify')
   const verified = await parallel(unique.map(f => () =>
     agent(`${CTX}\nYou are an adversarial SKEPTIC. REFUTE this finding by re-reading the files; default isReal=false if evidence is weak, it's taste, or the proposal already handles it. If real, set the TRUE severity.\n${JSON.stringify(f)}`,
       { label:`verify:${f.change}`, phase:'Verify', schema:VERDICT }).then(v => ({ finding:f, verdict:v })).catch(() => null)))
   const confirmed = verified.filter(Boolean).filter(x => x.verdict?.isReal && x.verdict.severity !== 'invalid')

   phase('Synthesize')
   const report = await agent(`${CTX}\nLead reviewer: dedupe & group the SKEPTIC-CONFIRMED findings, weight by severity, give a per-change verdict (sound enough to implement? what must change first?), then a completeness-critic pass on classes of issue the lenses under-examined.\n${JSON.stringify(confirmed)}`,
     { label:'synthesize', phase:'Synthesize', schema:REPORT, effort:'high' })
   return { counts:{ raw:found.length, unique:unique.length, confirmed:confirmed.length }, confirmed, report }
   ```

4. **Present the result**
   - Lead with the counts (raised → unique → skeptic-confirmed) so the user sees the adversarial filter.
   - Severity-grouped findings (blockers → majors → minors/nits), each citing the artifact + `file:line`.
   - A clear **per-change verdict**: sound enough to implement, or fix X first.
   - Note what the lenses may have under-examined (the completeness critic).
   - Consider a compact severity-by-change visual when several changes/findings are involved.

5. **Offer to act** — these are edits to planning artifacts (proposal / design / specs / tasks), no code.
   Offer to apply the fixes; let the user choose. Do not auto-edit.

**Guardrails**
- Read-only to the codebase; only edit artifacts if the user accepts a fix.
- Every finding must cite a real quote or `file:line` — refuse padding; a skeptic kills weak ones.
- Scale agent count to the work (one small change → a few finders; "thorough" / many changes → full panel).
- Don't restate findings the skeptic refuted; report only confirmed issues (+ the count refuted).
