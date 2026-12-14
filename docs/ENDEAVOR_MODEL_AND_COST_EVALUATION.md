# Endeavor model, reasoning and cost evaluation

## December 14 Astra 6.3 decision

Use GPT-6.3 Astra at medium effort for individual discovery, its verifier and the shared
discovery verifier. Keep Sol for shared extraction, summaries, summary verification and
the Post installation's minutes drafts. The [OpenAI prompting guide](https://developers.openai.com/api/docs/guides/latest-model?model=gpt-6.3-astra#prompting-best-practices)
informed the revision. Keep the structured response and source rules. Check every target for
omissions independently. Distinguish funds raised from the amount actually transferred.

Five synthetic searches with a separate check each and eight fixed checker inputs yielded
18 requests per profile. Cases covered the renovation and reserve, annual events, picnic
corrections, an unrelated target, and complete and faulty individual and shared candidates.

| Profile | Flawed reports caught | Clean reports accepted | Searches passed | Estimated USD | Total seconds |
| --- | ---: | ---: | ---: | ---: | ---: |
| Astra 6 high | 5/5 | 2/3 | 5/5 | 1.091910 | 222.4 |
| Astra 6.3 high, adapted | 5/5 | 3/3 | 5/5 | 0.565312 | 73.6 |
| Astra 6.3 medium, adapted | 5/5 | 3/3 | 5/5 | 0.535872 | 68.8 |
| Astra 6.3 low, adapted | 5/5 | 3/3 | 5/5 | 0.535920 | 63.6 |

The original 6.3 high and medium checks missed omitted financial context for one of
13 targets. All adapted efforts caught it and passed two further checks with an explicit
transfer amount. The original Astra 6 objection to an optional contrast between annual
events was scored as unnecessary. Medium and low effectively tied on cost. One run per
case on related fixtures offers limited evidence about future accuracy and cost. The
132 paid test requests including original prompts and follow-ups cost an estimated
$4.710902 from reported usage. No Post records were submitted.

## December 14 comparison setup

The optional `astra_review` phase of `script/qualify_endeavor_models.rb` compares
GPT-6 Astra, GPT-6.3 Astra and GPT-6.2 Sol at high effort. Each gets the same
deliberately flawed shared candidate, a separate clean committee candidate to
check false alarms, and a full-source search with the original Astra checker.
The report tracks missed references, accepted clean controls, repairs, elapsed
time, unknown reservations and cost. Inspect dollar amounts and dispositions
against the actual synthetic evidence before drawing conclusions.

This earlier phase was exercised offline. The paid comparison above tested all three stages separately. It verifies comparison
setup, scoring and restoration of settings. Live runs require explicit paid
authorization and the existing test-only ceiling. No production model change
follows from the price comparison.

## December 3 staged comparison

Use the synthetic Membership and Post Executive Committee reference material to
compare one stage, model, or reasoning setting at a time. Freeze each case before
dispatch and retain the source, expected facts, request, and returned model identity
in the private evaluation ledger. Charge every attempted call against one shared
ceiling. Rejected responses retain their reported usage and unreported usage keeps
its full reservation. Include any repair and fallback in accepted-work cost.

Hold GPT-6 Astra/high fixed while comparing shared discovery with GPT-6.2 Sol at
medium and high and GPT-6.2 Astra/high. Compare verifiers separately on the same
seeded omission, false match, and wrong disposition. Compare summary writers with
a fixed checker and give summary verifiers the same candidate. Use a separate
synthetic transcript for minutes drafting. Inspect the cited source, outcome, and
other material qualifications before recommending any runtime profile change.

The ledger uses Standard short-context list rates. GPT-6.2 Astra costs $8 input,
$40 output, and $0.40 cached input per million tokens. GPT-6.2 Sol costs $2 input,
$10 output, and $0.10 cached input. [OpenAI API pricing](https://developers.openai.com/api/docs/pricing)

Run `script/qualify_endeavor_models.rb` with `bin/rails runner` in the test
environment and use the same private ledger and ceiling for `discovery`,
`verification`, `summary`, and `minutes`. Set `ENDEAVOR_EVALUATION_AUTHORIZED=1`
for an authorized run. `ENDEAVOR_EVALUATION_RESUME=1` reuses completed responses for
the exact recorded request if a trial was interrupted. An unreported in-flight
request retains its reservation. Supply `LEDGER report` to read the report without
dispatching a request. The report lists source-unit checks and expected verifier
rejections. A reviewer still checks entailment, material omissions, and the exact
meaning of motions, dates, and qualifications.

The short transcript comparison uses the production prompt and schema. It runs
synchronously with a common output cap in the isolated runner. Background polling,
the production output cap, and interrupted jobs are covered separately by synthetic
workflow tests. The synthetic transcript input is identified by a digest in the
spend ledger. Complete synthetic provider output is available for review in its
separate private artifact. Partial minutes output and raw provider errors are omitted.

### Shared discovery result

All four extractors used the same synthetic Membership meeting, 13 targets, and
GPT-6 Astra/high verification. Source review found the expected financial terms,
qualified dates, defeated and deferred motions, correction, and joint transfer in
each final candidate. The six negative targets stayed empty. Sol medium needed a
localized repair after verification found the missing $900 in the Scholarship
Program entry. The full recheck accepted the repaired candidate.

| Extractor | Completed calls | Repairs | Reported cost for one accepted batch | Observed seconds |
| --- | ---: | ---: | ---: | ---: |
| GPT-6 Astra high | 2 | 0 | $0.42885 | 95.02 |
| GPT-6.2 Sol medium | 4 | 1 | $0.25261 | 87.14 |
| GPT-6.2 Sol high | 2 | 0 | $0.15656 | 83.48 |
| GPT-6.2 Astra high | 2 | 0 | $0.28540 | 68.86 |

The initial baseline verifier request was interrupted with no reported usage.
The ledger holds its separate $0.63052 reservation. The resumed trial reused the
completed extraction. Observed latency counts the completed calls only. GPT-6.2
Sol high was the lowest-cost accepted candidate on this case and is the first
profile to carry into broader source review.

### Independent verifier result

The fixed candidate contained an omitted defeated motion, a false association to a
thank-you letter, and a reversal of a deferred motion's disposition. All three
discovery verifiers rejected the same candidate and cited each seeded defect. The
reported costs were $0.10143 for GPT-6 Astra high, $0.07074 for GPT-6.2 Astra high,
and $0.01771 for GPT-6.2 Sol high. This negative control does not measure how often
each verifier would reject an otherwise acceptable result.

### Composition qualification

The first comparison used the same verified facts from a Membership meeting and a
Post Executive Committee meeting and held GPT-6.1 Sol high fixed as checker. All
three writers retained the five cited facts in their dated accounts. GPT-6.2 Sol
medium added a claim about the absence of a later roof update. The projected
passages established only the earlier unresolved status, and the checker accepted
the unsupported statement. Separately, both checked summary verifiers rejected the
seeded false approval and exact-price claims. GPT-6.2 Sol also flagged unsupported
present-tense roof status.

The final prompt requires attributing earlier unresolved matters to their source
meeting and checking that absence from the excerpts is never used to infer later
silence. The `summary_recheck` phase reruns the same fixture against that wording.

All three writers preserved the five facts and dated the unresolved roof items to
the earlier meeting on recheck. The same fixed checker accepted each result on its
first pass. Both summary verifiers flagged all three seeded problems, including the
unsupported claim that the roof estimate was still pending.

| Writer with revised prompt | Reported cost for one accepted writing/checking pair |
| --- | ---: |
| GPT-6.1 Sol high | $0.02234 |
| GPT-6.2 Sol high | $0.01617 |
| GPT-6.2 Sol medium | $0.01458 |

The seeded verification calls cost $0.00716 with GPT-6.1 Sol high and $0.00646
with GPT-6.2 Sol high. The lower-cost writer is a candidate for a broader comparison.

### Minutes drafting and total evaluation cost

All three completed short runs preserved both attendance statuses, the $240 quote,
the defeated motion for up to $250, the two-to-six vote, the named mover, and the
unnamed seconder. They kept the December 17 follow-up and used the expected line
ranges. The baseline returned HTTP 520 on its first attempt and completed on one
deliberate retry.

| Draft model at high effort | Reported cost for accepted short draft | Seconds |
| --- | ---: | ---: |
| GPT-6 Astra | $0.07470 | 20.86 |
| GPT-6.2 Astra | $0.06380 | 21.54 |
| GPT-6.2 Sol | $0.01120 | 9.65 |

GPT-6.2 Sol also retained the early facts and the later hall inspection report in
a 370-line synthetic transcript. It cited lines 369–370 for the separate adopted
signage motion, preserved its $75 ceiling, and left the unnamed seconder blank.
That request cost $0.03004 and took 13.82 seconds. This checks late evidence in
a longer transcript. It does not qualify the model for every long draft.

Across 35 requests, reported usage estimated **$1.62566**. Two unreported requests
held **$1.05250** in additional reservations, for **$2.67816** counted against the
authorized $5 ceiling. The estimates cover discovery and composition comparisons,
repair, retests after the prompt change, and the minutes probes. Both unknown-cost
attempts are included in the ledger. Provider billing reconciliation is separate.

GPT-6.2 Sol high led the initial discovery and minutes comparison and advanced to
the release qualification below. GPT-6.2 Sol medium is the
leading writer candidate with the revised prompt. The verifier probes support
testing GPT-6.2 Sol as a checker on a broader mix of acceptable and defective
candidates before changing the independent check.

### Post 165 release qualification

The follow-up used a synthetic Post Executive Committee transcript and a mixed
financial report with six Endeavor targets. Both comparisons used high effort.
Shared discovery retained GPT-6 Astra high as the independent verifier in both arms.

Both drafts preserved the commitment to send the itemized quote by December 18,
the quote's tax exclusion and expiry, the 8–1 postponement, the 7–2 conditional
spending decision, and the distinction between a confirmed pledge and interest.
Both discovery candidates preserved the reserve CD terms, the permit condition on
$1,100 of circuit spending, the separate postponement of the $1,200 refrigerator
purchase, and the $900 pledge conditional on matching donations. Both kept the
completed and tentative anniversary instances distinct and had no newsletter match.
The independent verifier accepted both candidates on the first pass.

| Workflow | GPT-6.2 Sol high | GPT-6 Astra high |
| --- | ---: | ---: |
| Minutes draft | $0.02846 | $0.14088 |
| Shared discovery including verification | $0.09695 | $0.27213 |

Six follow-up requests added an estimated $0.53842. Across 41 requests, the ledger
recorded $2.16408 in reported usage and held $1.05250 for two earlier attempts with
unknown costs, for $3.21658 against the $5 ceiling. Every follow-up request used
synthetic inputs. Observed quality and cost apply to these fixtures.

The Post 165 deployment uses GPT-6.2 Sol high for new shared extraction and minutes
suggestions. Shared and complete-source verification use GPT-6 Astra high. Complete-
source extraction uses GPT-6 Astra high, and account writing and verification use
GPT-6.1 Sol high. Human review governs minutes suggestions. Model settings are excluded
from source dependencies, so this change does not request a replay of existing history.

## October evaluation

October 2, 2026. Evaluation was performed locally; this report records comparison
evidence and estimates rather than a measured monthly production bill. Release
verification is separate from the evaluation.

## Selected profile

| Stage | Model | Reasoning |
| --- | --- | --- |
| Complete-source discovery | GPT-6 Astra | high |
| Complete-source discovery verification | GPT-6 Astra | high |
| Dated accounts and overview | GPT-6.1 Sol | high |
| Account and overview verification | GPT-6.1 Sol | high |

The main efficiency change is durable reuse: a new meeting does not extract old minutes
again, unchanged dated accounts remain byte-identical, and interrupted work resumes from
completed stages. Unmatched new meetings need no new prose. Catalog changes audit prior
matching rather than automatically rewriting it. The implementation retains separate
complete-source checks for each Endeavor; shared generation remains unqualified.

Discovery stays on the existing Astra/high profile because the Sol comparison is too
small to establish equal completeness across all identities and ambiguous cases. Luna
was considered from current documentation but has not been evaluated or selected for
this runtime. Minutes drafting uses its existing separate configuration.

## Current documentation and billing

Official OpenAI documentation was checked on October 2:
[Sol](https://developers.openai.com/api/docs/models/gpt-6.1-sol),
[Astra](https://developers.openai.com/api/docs/models/gpt-6-astra),
[Luna](https://developers.openai.com/api/docs/models/gpt-6-luna),
[model selection](https://developers.openai.com/api/docs/guides/model-selection),
[reasoning](https://developers.openai.com/api/docs/guides/reasoning), and
[prompt caching](https://developers.openai.com/api/docs/guides/prompt-caching).

Standard short-context prices per million tokens:

| Model | Ordinary input | Cached input | Cache writes | Output, including reasoning |
| --- | ---: | ---: | ---: | ---: |
| Astra | $10 | $1 | $12.50 | $50 |
| Sol | $2 | $0.10 | $2.50 | $10 |
| Luna | $0.10 | $0.01 | $0.125 | $0.50 |

The $12.50 figure is Astra's cache-write rate, not a monthly forecast. At identical
ordinary-input/output/cache-write counts Sol is 80% cheaper; task savings depend on
actual tokens, reasoning, failures and repairs. Cache writes are an input category, not
an additional ordinary-input charge. Reasoning is already included in output usage.

Sol supports low, medium, high, xhigh and max; medium is its API default. The application
explicitly selects high for Sol writing. Raising effort can change quality, latency and
output cost; using an identical effort label on Astra and Sol does not prove equivalent
work. Existing all-Astra overrides retain the original medium writing default. Explicit
stage effort overrides take precedence, and attempts record both model and effort.

## Comparison scope and isolation

The comparison used a read-only local snapshot of two member-visible immutable minutes
revisions, July 7 and September 1, with 35 items each. Restricted transcripts were not
replayed. Candidate outputs were written to private files and were never applied to
history editions, official minutes, or development/production records.

The existing Astra outputs were comparison artifacts, not ground truth. Material dates,
amounts, dispositions, qualifications and source associations were checked against the
original passages. Structural checks require complete item/outcome coverage, valid
source/fact IDs and every required dated fact. A separate verification request reads
the candidate and original evidence. Verifier acceptance alone is insufficient evidence
of completeness.

### Initial Sol comparison

The first comparison kept the original high discovery/high verification/medium writing
efforts. Two cases used the original prompt and normalization, followed by four complete
cases using the revised heading/financial-context policy. It used 41 calls, including
repairs and an unfinished fifth revised case, at an estimated $1.6827835 from actual
reported usage. The declared benchmark allowance stopped the unfinished case before
another call; it was not counted as a passing case.

| Revised case | Extracted facts across two meetings | Material source checks |
| --- | ---: | --- |
| Election | 28 | Separate defeated/adopted alternatives, vote totals, appointments, and a request versus evidence of compliance. |
| Car Show | 23 | Account/CD balances and interest, maturity/rollover/term, donor qualifiers, volunteers, and conflicting heading/planning dates. |
| Newsletter | 11 | Recommendation versus decision, unfilled responsibility, lost prior material and approximate distribution count. |
| Ethnic Fest | 12 | Event date in both headings, separate planning date, expected spaces and unconfirmed electricity. |

Car Show composition needed one repair in each original/revised profile after a headline
dropped the word "major" from the donor qualifier. The independent verifier blocked that
overstatement. The initial original-policy Sol extraction also omitted CD context while
passing verification. The latest stored Astra edition had the same omission, although an
earlier Astra edition retained it. This is evidence for improving the source contract
and explicit quality repair, not for claiming either model always finds every fact.

A separate four-call writing probe used an older 20-fact Astra reference. It cost
$0.1836515 and did not qualify: its facts omitted the heading-date discrepancy required
by the new policy. Repair improved qualifiers and future-action wording but could not
produce a supported missing fact. This incompatible reference was excluded from the
controlled effort comparison. The benchmark records retain both failed attempts.

### Controlled writing-effort comparison

Both profiles received the same complete 23-fact Car Show input, original source units,
prompt and strict schema. Summary verification used Sol/high in both. Neither profile
needed a repair; structural checks and source inspection found all 23 facts preserved,
including the original date discrepancy and financial context.

| Writer effort | Writer reasoning tokens | Writing + verification cost | Combined latency |
| --- | ---: | ---: | ---: |
| medium | 62 | $0.087472 | 48.42 seconds |
| high | 823 | $0.093477 | 61.37 seconds |

High added $0.006005, approximately 6.9%, for that accepted writing/checking pass. The
writer itself used 2,330 total output tokens at medium and 3,143 at high; reasoning is
included in those counts. High is selected as a conservative writing setting at this
small cost. This single comparison does not establish that high universally improves
accuracy, nor qualify xhigh/max or lower-effort discovery.

### Final high-effort writing checks

The selected Sol/high writing and Sol/high verification profile is additionally checked
on Election, Newsletter, Ethnic Fest, Members Website and SnowFest. Current complete facts
are used for the first three. The last two use source-checked legacy facts with current
source units; SnowFest's existing July 25 fact also cites its matching heading. These
are writing tests, not new measurements of Astra or Sol discovery recall.

| Case | Required facts | Writing attempts | Accepted writing/checking cost |
| --- | ---: | ---: | ---: |
| Election | 28 | 2 | $0.219674 |
| Car Show, controlled high profile above | 23 | 1 | $0.093477 |
| Newsletter | 11 | 1 | $0.0652245 |
| Ethnic Fest | 12 | 1 | $0.0616795 |
| Members Website | 7 | 1 | $0.051587 |
| SnowFest | 12 | 1 | $0.069432 |

All 93 reference facts survived in the dated accounts. Source inspection confirmed the
material qualifiers: planned versus actual participation, a recommendation versus an
adopted decision, future website capabilities, unconfirmed services, and the later
SnowFest correction/review. Election needed one repair after the first overview led with
older material and a decision title omitted the failed proposal's disposition. The
verifier blocked that candidate; the repaired output retained the exact votes and
separate adopted/defeated alternatives. High effort did not remove the need for checking.

The final five additional cases used 12 calls and $0.467597. Across all comparisons,
including failed probes and unfinished work, **61 calls cost an estimated $2.514981**
from reported usage. No unknown-cost reservations remained. The final declared ceiling
was $3.25. This is development evaluation usage, not ordinary monthly operating cost.
Six examples and one controlled effort comparison provide limited qualification for
the selected writing profile; they cannot establish general accuracy or discovery recall.

## Expected recurring cost

The local September 6 initial six successful history runs contained two source meetings
each. Their Astra discovery/verification calls, including a discovery repair, cost about
$4.56 at current standard rates. One comparable new meeting averages about $0.38 per
Endeavor. Across eight current Endeavors that suggests about $3.04 for discovery/checking.
Repricing those historical writing/checking token counts at Sol rates adds about $0.76
if all eight histories change, including the writing repairs in that sample.

That gives an illustrative **about $4 per new meeting for history**, or **about $5 including
one minutes draft** near the latest local $0.87 drafting estimate. One such meeting/draft
monthly suggests about $5; two suggest about $10. These are extrapolations from local
usage, not a production forecast or guarantee: the new prompts, high Sol effort, actual
affected histories and repair rates can change the result. The controlled high writer's
9.35-cent pass is consistent with this scale but does not validate the whole estimate.

Routine reconciliation and page reads make no paid calls. New identities, catalog
audits, corrected sources, explicit refreshes and the one-time legacy quality repair
add justified work. Report those separately from ordinary meeting updates and model
benchmarks. The deployment's actual usage must establish the monthly cost; the shared
four-call design envelope is not the implemented target-specific pipeline's cost.

## Regression verification

The implementation checks archive reuse, complete negative coverage, byte-identical old
accounts, selected-meeting refresh, budget recovery before/after verification, preserved
manual authority, catalog conflict handling, immutable derived evidence, heading citations,
legacy provenance/adoption, chronology and source/permission changes before publication.
Raising verifier effort audits lower-effort cached facts rather than accepting them as
equivalent. Reuse is reported separately from paid attempts in HTML and API.

- `bin/rails test`: 1,105 tests, 8,181 assertions, no failures/errors/skips. System tests
  are separate.
- Before release, `bin/rails test:system`: 45 tests, 546 assertions, no failures/errors/skips.
- Focused RuboCop: 21 changed Ruby files, no offenses.
- `bin/rails zeitwerk:check`: passed.
- `bundle exec brakeman --no-pager`: installed Brakeman 8.0.6, zero errors/warnings.
  The `bin/brakeman` wrapper's latest-version gate requires 8.1.0 and did not pass;
  no scanner package was installed or changed for this task.
- Migration: applied successfully to the test database. A separate transactional
  down/up smoke check verified direct SQL update/delete rejection, then rolled back all
  schema/data changes. Rails' Ruby schema dump does not include those SQL triggers, so
  schema-loaded tests alone do not validate the database guard.
- Synthetic rendered management page: desktop 1440px and narrow 390px, no horizontal
  overflow, readable type, labelled controls and visible keyboard focus. The static
  preview omitted unrelated asset serving; the unchanged logo was not visually verified.
- Local documentation link targets and `git diff --check`: passed.

During evaluation, automated mutations and browser fixtures used test data only. No
development/production records or official minutes were changed; evaluation did not
perform deployment, commit or push operations.
