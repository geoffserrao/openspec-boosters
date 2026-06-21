---
name: "OPSX: Review Apply"
description: Adversarial multi-agent code review of an implemented OpenSpec change — completeness, correctness, and spec conformance, with a requirement→implemented?/tested? matrix and a ready-to-archive/needs-work verdict. Run after /opsx:apply and before /opsx:sync or /opsx:archive.
category: Review
tags: [workflow, review, code, experimental]
---

Run an adversarial, multi-agent **code review** of an implemented OpenSpec change — after `/opsx:apply`,
before `/opsx:archive`. Unlike a generic diff review, this is anchored to the change's own contract:
it verifies the implementation is **complete** (every task truly done), **correct** (no bugs / missed
edge cases), and **conformant** (it actually does what the delta specs say, with tests that exercise
each scenario). Output includes a **requirement → implemented? tested?** conformance matrix.

**Input**: Optionally a change name (e.g. `/opsx:review-apply add-auth`). If omitted, use the change
currently being implemented / most recently applied. The change may be active or just-archived.

**This command authorizes the Workflow tool** — it launches a multi-agent review workflow by design.

---

**Steps**

1. **Resolve the change + its contract**
   - Resolve the name (arg, or infer from context, or `openspec list --json`). If it's already archived,
     find it under the planning home's `changes/archive/<date>-<name>/`.
   - Read its **specs** (delta requirements + scenarios), **tasks**, **design**, and **proposal**. The
     delta specs are the conformance contract; the tasks are the completeness contract.

2. **Establish the implementation surface + a green baseline**
   - Identify the source + test files the change created/touched (from tasks.md and the diff).
   - Run the project's checks yourself and capture results to feed reviewers: typecheck/build and the
     test suite (e.g. `npm run typecheck && npm test`, or the project's equivalent). A red baseline is
     itself a finding — report it and still review.

3. **Launch the review workflow** (Workflow tool). Dimensions are code-review + conformance oriented:

   ```js
   export const meta = {
     name: 'opsx-review-apply',
     description: 'Completeness / correctness / spec-conformance review of an applied OpenSpec change',
     phases: [{ title: 'Review' }, { title: 'Verify' }, { title: 'Synthesize' }],
   }
   // CTX: the change's delta requirements+scenarios (verbatim), tasks list, key source/test files,
   //      and the typecheck/test results from step 2. Reviewers MUST read real code and cite file:line.
   const DIMENSIONS = [
     { key:'spec-conformance', focus:'For EACH requirement & scenario in the delta specs: is it actually implemented in code, and is there a test that exercises that scenario? Map each finding to a specific requirement. Flag requirements with no implementation or no test.' },
     { key:'task-completeness', focus:'For EACH task in tasks.md: is it genuinely done as written (not a stub/TODO/placeholder, not partially wired)? Flag tasks marked [x] whose code does not actually do what the task says.' },
     { key:'correctness', focus:'Bugs and missed edge cases in the new/changed code: error handling, transactions/atomicity, idempotency, concurrency, null/empty inputs, off-by-one, resource cleanup, data-loss paths. Cite file:line and a concrete failing scenario.' },
     { key:'test-adequacy', focus:'Do the tests actually prove the behavior, or are assertions weak/happy-path-only? Missing negative/edge/regression cases? Tests that would pass even if the feature were broken?' },
     { key:'regression-drift', focus:'Did the change alter behavior it promised to preserve (e.g. "byte-for-byte", "no behavior change", backward-compat), break an existing contract/API, or leave dead/duplicated code? Check the proposal/design non-goals and equivalence claims against the code.' },
   ]
   const FINDINGS = { type:'object', additionalProperties:false, properties:{ findings:{ type:'array', items:{ type:'object', additionalProperties:false, properties:{
     title:{type:'string'}, dimension:{type:'string'}, requirementOrTask:{type:'string', description:'the spec requirement / scenario / task id this maps to'},
     file:{type:'string'}, location:{type:'string'}, severity:{type:'string', enum:['blocker','major','minor','nit']},
     claim:{type:'string'}, evidence:{type:'string', description:'quote or file:line'}, suggestion:{type:'string'} },
     required:['title','dimension','severity','claim','suggestion'] } } }, required:['findings'] }
   const VERDICT = { type:'object', additionalProperties:false, properties:{ isReal:{type:'boolean'},
     severity:{type:'string', enum:['blocker','major','minor','nit','invalid']}, confidence:{type:'number'}, reasoning:{type:'string'}, refinedSuggestion:{type:'string'} },
     required:['isReal','severity','reasoning'] }
   const REPORT = { type:'object', additionalProperties:false, properties:{
     verdict:{type:'string', enum:['ready-to-archive','needs-work']},
     summary:{type:'string'},
     conformance:{ type:'array', description:'one row per delta requirement', items:{ type:'object', additionalProperties:false, properties:{
       requirement:{type:'string'}, implemented:{type:'string', enum:['yes','partial','no']}, tested:{type:'string', enum:['yes','no']}, notes:{type:'string'} },
       required:['requirement','implemented','tested'] } },
     mustFix:{type:'array', items:{type:'string'}}, shouldFix:{type:'array', items:{type:'string'}},
     missingTests:{type:'array', items:{type:'string'}}, missedClasses:{type:'array', items:{type:'string'}} },
     required:['verdict','summary','conformance','mustFix'] }

   phase('Review')
   const found = await parallel(DIMENSIONS.map(d => () =>
     agent(`${CTX}\nDIMENSION: ${d.key} — ${d.focus}\nReview ONLY this dimension. Read the real code/tests; return your MOST MATERIAL findings (no padding), each grounded in file:line and mapped to a requirement or task.`,
       { label:`review:${d.key}`, phase:'Review', schema:FINDINGS })))
   const unique = dedupe(found.filter(Boolean).flatMap(r => r.findings))

   phase('Verify')
   const verified = await parallel(unique.map(f => () =>
     agent(`${CTX}\nAdversarial SKEPTIC: REFUTE this finding by re-reading the code. Default isReal=false if the code already handles it, a test already covers it, or it's taste. If real, set the TRUE severity and confirm which requirement/task it breaks.\n${JSON.stringify(f)}`,
       { label:`verify:${f.dimension}`, phase:'Verify', schema:VERDICT }).then(v => ({ finding:f, verdict:v })).catch(() => null)))
   const confirmed = verified.filter(Boolean).filter(x => x.verdict?.isReal && x.verdict.severity !== 'invalid')

   phase('Synthesize')
   const report = await agent(`${CTX}\nLead reviewer: build the conformance matrix (one row per delta requirement: implemented yes/partial/no, tested yes/no, notes) grounded in the confirmed findings and the code; then list must-fix (blockers/majors) vs should-fix, missing tests, and a completeness-critic pass. Give a single verdict: ready-to-archive or needs-work.\nCONFIRMED:${JSON.stringify(confirmed)}`,
     { label:'synthesize', phase:'Synthesize', schema:REPORT, effort:'high' })
   return { counts:{ raw:found.length, unique:unique.length, confirmed:confirmed.length }, confirmed, report }
   ```

4. **Present the result**
   - The **conformance matrix** first (requirement → implemented? tested? notes) — this is the headline.
   - Then the verdict (**ready-to-archive** / **needs-work**), must-fix vs should-fix, and missing tests.
   - Each finding cites `file:line` and the requirement/task it maps to. Lead with the raised → confirmed
     counts so the adversarial filter is visible. A small matrix/severity visual is often worth it.

5. **Offer to act**
   - Offer to fix the must-fix findings (code + tests) and re-run typecheck/tests, or to add the missing
     tests. Let the user choose; don't auto-edit.
   - If the verdict is **ready-to-archive**, say so plainly and point to `/opsx:archive` (after `/opsx:sync`).

**Guardrails**
- Anchor every finding to a delta requirement/scenario or a task — this is conformance review, not a
  generic lint. "Looks fine" is not a finding; "requirement X has no test" is.
- Ground in real `file:line`; the skeptic kills unsubstantiated or already-handled claims.
- Run the project's typecheck + tests yourself first and report the true result — never assume green.
- Scale agent count to the change size; reviewing code, stay read-only until the user accepts a fix.
