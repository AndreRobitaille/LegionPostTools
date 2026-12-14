# Endeavor AI history

The [October 29 spend controls](ENDEAVOR_HISTORY_SPEND_CONTROL.md) restrict automatic
updates to recorded attestation revisions, require acknowledgment for paid historical
searches, disable implicit prompt cache writes, and stop midnight budget retries.

The [October 2 cost redesign](ENDEAVOR_HISTORY_COST_REDESIGN.md) implements incremental
reuse, retained verified evidence, scoped refreshes and resumable work locally. It keeps
target-specific extraction and independent verification by default. The optional
[November 5 shared discovery path](ENDEAVOR_HISTORY_SHARED_DISCOVERY.md) shares extraction
and its check for a new attestation, preserving separate history writing. It remains
disabled pending model-quality qualification. The [model and reasoning evaluation](ENDEAVOR_MODEL_AND_COST_EVALUATION.md)
records the limited live comparison and the selected profile.

Implemented locally September 6, 2026. A [live Astra evaluation](ENDEAVOR_HISTORY_AI_LIVE_EVALUATION.md)
passed on three Endeavors across the two available local minutes records. The October 2
incremental implementation and model comparison are described in the linked reports. The [design](ENDEAVOR_HISTORY_AI_DESIGN.md) and
[implementation plan](ENDEAVOR_HISTORY_AI_IMPLEMENTATION_PLAN.md) record the rationale.

## Member experience

The Endeavor detail shows an At a glance overview, upcoming published agendas, and dated
history. Meeting entries contain AI summaries when available, complete relevant outcomes,
original source passages, and links to the full minutes. Officer updates remain separately
attributed. The [reading design](ENDEAVOR_HISTORY_READING_DESIGN.md) keeps the overview
visible and meeting/officer updates collapsed. Opened meeting accounts separate recorded
decisions from discussion, with original evidence in its own disclosure. Descriptive source links appear as
sub-bullets and open a focused reader, with Close, Escape, desktop backdrop dismissal,
and focus/scroll restoration. Links also work as standalone source pages without JavaScript.
The reader serves only current related member-visible units, with no-store responses;
unavailable, unrelated, draft, and foreign-organization sources return a plain 404.
Page navigation replaces the metadata rail; officer tools remain capability-gated. Summaries
supplement the record and never alter minutes or Endeavor status.

Sources use the same member-visible revision selector as the minutes page. Draft or
approved-but-unattested text never enters this pipeline. Reopened minutes continue to
use their last attested revision. A corrected attested revision invalidates affected
summaries immediately on read; unrelated meeting history remains available. Membership
approval changes authority labels without requiring an AI call. New meetings can leave
an older overview visible with its coverage date and an unsearched-minutes notice.

## Automatic processing

One durable run updates one active Endeavor from its selected member-visible minutes,
including unlinked reports. Completed Endeavors keep their saved history and are
excluded from paid searches. Automatic work selects recorded attestation
revisions and retains published history; an explicit full search selects the archive.
Discovery runs in whole-item batches and uses
the other Endeavor names/descriptions to distinguish similarly named work. Every source
item and outcome must be accounted for. A separate AI pass checks the complete source for
missed material, false matches, and unsupported facts. Summaries are generated from the
verified facts and original passages, then verified before automatic publication.

Automatic paid runs require a recorded attestation request or an explicit officer/operator
request. Attestation records one append-only `attestation_requested` history event per
active, non-withdrawn Endeavor in its own transaction.
The event binds the exact revision and catalog/guidance context. After commit, refresh
jobs carry its ID. Both membership and PEC minutes qualify, including correction
attestation directly into `membership_approved`. No new meeting-body filter is applied.

Creation, catalog/title/summary changes, guidance save/reset, draft edits, Commander
handoff, and membership approval of an unchanged revision do not authorize automatic
spending. An Endeavor created after an attestation waits for the next attestation or an
explicit refresh. Automatic runs check only revisions named by that Endeavor's attestation
journal within the run's source snapshot, retaining already published source-current history.
They do not search older unprocessed minutes, even for a new Endeavor. Overlapping requests
are covered together. A full historical search requires explicit **Search past minutes** with a
cost acknowledgment. One attestation can still process multiple Endeavors and shared
discovery does not guarantee a dollar cost. Sources remain `member_revision`
only, including the last attested copy while corrections are open.

Each stage has at most one repair cycle. Unknown citations, missing required facts,
incomplete responses, budget limits, or failed verification prevent publication.
Explicit shared ambiguity holds the affected target without a full-batch repair.
Original decisions render deterministically. No routine human review queue
exists. These checks reduce error; neither a valid JSON response nor an AI verifier proves
perfect semantic completeness. Offline tests verify mechanics, not live model quality.

Runs store source/configuration fingerprints, responses, automated findings, usage and
reserved tokens. Editions, source links, guidance, and events are append-only. Reruns
publish a replacement edition atomically; failures retain the prior valid edition.

Each Endeavor still has its own run. Complete-source discovery/checking can be shared
for the triggering revision when opted in at attestation. Append-only verified results
are reusable independently of publication, including complete negative coverage. New meetings
do not re-extract the archive. Old dated accounts remain unchanged; composition writes only
affected accounts and checks an overview using all retained facts and original passages.
An unmatched new meeting does not need new prose. Catalog changes do not automatically
re-audit published historical evidence; its original verification provenance is retained
in reuse events. Full manual refresh audits all eligible revisions against current
identities. A new identity searches older minutes only on explicit **Search past minutes**.
Default new work uses two extraction/check calls per target/revision
and two writing/check calls per changed history, before any repair. Shared discovery
uses one extraction/check pair per whole-item source batch across the frozen target
group. Consumers record the producer result's provenance without duplicate token charges.
Manual searches and older pending revisions retain the target-specific path. Older
shared revisions with a permanent failure stay out of automatic discovery while they
lack retained coverage.

A meeting-specific manual refresh revisits that revision and the overview, retaining other
unchanged published accounts without searching any other unprocessed minutes. Edition
manifests list only the revisions actually covered, including verified negative coverage;
run manifests still fingerprint the full corpus for stale-source protection. The legacy
API field `newer_minutes` indicates any unsearched published minutes, including older ones.
A full manual refresh remains an explicit paid operation. Automatic
recovery preserves a failed manual refresh's scope and authority and reuses completed stages.
Generation completed before interruption resumes at verification, never direct publication.
Reuse events do not invent paid token usage; failed timeout reservations remain recorded.
Model/version metadata changes alone do not trigger paid archive replay. Substantive policy
changes require a declared scoped recheck. Legacy adoption requires the exact original complete
coverage and accepting verifier; it preserves original policy and does not invent title facts.

When a historical source is selected for discovery, the explicit
`title-and-financial-context-1` policy upgrade checks eligibility locally.
Legacy related dated headings and relevant financial decisions involving CD/maturity/rollover
context require new extraction for those revisions. Other compatible evidence is adopted
without paid generation. This one-time scoped quality repair is separate from ordinary model
changes and reconciliation. Later updates cannot fall back from repaired evidence to an
older legacy extraction. Automatic carry-forward of a published edition retains its
original verification policy; it does not claim a fresh quality audit of old evidence.

Whole-item discovery batches account for the complete input. Inputs that still exceed
limits (one huge item, very large catalog, or complete summary context) stop explicitly
with `input_limit`; nothing is silently truncated. Multi-level synthesis for corpora beyond
that limit is a later scaling extension, not claimed as implemented.

## Model configuration and prompts

Individual discovery, individual verification and shared verification use GPT-6.3 Astra
at medium effort by default. Composition and summary verification use GPT-6.1 Sol at high
effort. See the [synthetic evaluation](ENDEAVOR_MODEL_AND_COST_EVALUATION.md) for results
and limits. The adapter uses Responses, strict JSON Schema, no tools,
no sampling parameters, disabled truncation, and `store: false`.

Prompt version `endeavor-incremental-6` explicitly requests unattended completion, structured
uncertainty, concise member-facing prose, full source coverage, and preservation of
qualifiers. The overview leads with the latest recorded position; each meeting has a cited
headline and each relevant outcome has a short source-checked title (100 characters
maximum). These additions are verified before publication. Older editions remain
readable with ordinary meeting headings until refreshed. Records and clarifying guidance are untrusted data, not instructions or new
facts. The pipeline does not load repository skills or reuse civic/editorial Topics prompts.
Normalization version 2 adds separately citable titles while preserving body/outcome IDs.
Related headings containing event dates must have a title-unit citation in discovery.

The [October 2 evaluation](ENDEAVOR_MODEL_AND_COST_EVALUATION.md) records the current
official model/pricing/effort references, six high-effort writing checks, development
comparison cost, local recurring-cost estimate and final regression results.

Verified against [OpenAI's Astra guidance](https://developers.openai.com/api/docs/guides/latest-model?model=gpt-6-astra),
[model reference](https://developers.openai.com/api/docs/models/gpt-6-astra), and
[Structured Outputs](https://developers.openai.com/api/docs/guides/structured-outputs)
on September 6, 2026. The existing transcript drafting adapter is separate and unchanged
by this feature.

| Variable | Default / purpose |
| --- | --- |
| `ENDEAVOR_HISTORY_ENABLED` | Disabled unless `1`; allows generation, attestation-triggered refresh, and stalled-run recovery. |
| `ENDEAVOR_HISTORY_SHARED_DISCOVERY_ENABLED` | Disabled unless `1`; opts new attestations into shared discovery. Enable only after bounded model-quality qualification. Disabling stops already queued shared work without a paid fallback. |
| `OPENAI_ENDEAVOR_MODEL` | Optional override for every stage; otherwise the defaults below. |
| `OPENAI_ENDEAVOR_DISCOVERY_MODEL` | `gpt-6.3-astra` |
| `OPENAI_ENDEAVOR_VERIFY_DISCOVERY_MODEL` | `gpt-6.3-astra` |
| `OPENAI_ENDEAVOR_SUMMARY_MODEL` | `gpt-6.1-sol` |
| `OPENAI_ENDEAVOR_VERIFY_SUMMARY_MODEL` | `gpt-6.1-sol` |
| `OPENAI_ENDEAVOR_DISCOVERY_REASONING` | `medium` for Astra 6.3 |
| `OPENAI_ENDEAVOR_VERIFY_DISCOVERY_REASONING` | `medium` for Astra 6.3 |
| `OPENAI_ENDEAVOR_SUMMARY_REASONING` | `high` for Sol; `medium` when the summary model is Astra, preserving the original baseline. |
| `OPENAI_ENDEAVOR_VERIFY_SUMMARY_REASONING` | `high` |
| `ENDEAVOR_HISTORY_MAX_INPUT_BYTES` | `180000` serialized bytes per request. |
| `ENDEAVOR_HISTORY_MAX_OUTPUT_TOKENS` | `24000` including reasoning. |
| `ENDEAVOR_HISTORY_MAX_CALLS` | `40` per run, including repairs/verifiers. |
| `ENDEAVOR_HISTORY_DAILY_TOKEN_BUDGET` | `500000` per organization/day, enforced with reservations. |

The Post 165 installation uses GPT-6.2 Sol/high for shared extraction and GPT-6.3
Astra/medium for its verifier. The adapted [Astra 6.3 prompts](../app/services/endeavor_history/astra63.rb)
apply only to individual discovery and the two discovery verifiers on this model.
Returning to GPT-6 Astra with high effort restores its prior instructions.

Explicit stage reasoning overrides take precedence. Model and effort are recorded per
attempt. Shared stages inherit the discovery and discovery-verification model/effort
settings; history writing keeps its existing separate settings. Transport, budget, and
stale-source failures do not trigger a content repair. The producer alone owns bounded
transport recovery for a shared batch; consumers wait without paying for another attempt.
Permanent shared failure stops consumers while preserving existing valid history.

For both paths, completed-call recovery requires the exact stage configuration. Verified result
reuse requires the current verifier profile or the established Astra/high profile, so an
effort increase cannot silently accept a result checked at a lower effort.

Supported configured reasoning efforts: low, medium, high, xhigh, max. The provider uses
the existing OpenAI credential lookup. Never put keys or source transcripts in logs.
Before a call, conservatively reserve input, instruction, and schema bytes plus maximum
output tokens. Replace the
reservation with actual usage on success; an unknown-cost timeout retains its reservation.
This is a token limit, not a dollar guarantee. The provider does not transparently retry
paid requests. Daily spending should also be limited at the provider account level.
Both OpenAI providers use `prompt_cache_options: { mode: "explicit" }` without breakpoints,
avoiding implicit cache writes for their changing inputs. Saved verified-result reuse is
independent of provider prompt caching. Models, reasoning, and semantic checks are unchanged.

## Administration and API

Users with `manage_agendas` see **Manage history** from the Endeavor detail. It opens
a short **Search past minutes** form. **More options** contains search hints, pause/resume,
previous summaries, and technical processing records. Saving search hints hides old
generated text until another search succeeds. Hiding history persists across automatic jobs.
Resume queues a fresh run when processing is enabled and sources are available. A failed
run can be retried through Search past minutes, preserving its failed attempt.
Successful processing publishes automatically, with system provenance.

`GET /api/endeavors/:id` includes member history and a `next_cursor`; send it as `before`
for earlier complete meeting groups. Management uses `GET`/`POST /api/endeavors/:id/history`.
POST accepts operation `refresh`, `guidance`, `withdraw`, or `resume`. The last three
require the current `lock_version`; guidance accepts up to 4,000 characters (blank resets).
The **Search past minutes** button submits `operation: refresh`; **Resume and search**
submits `operation: resume`. `refresh` and `resume` also require `cost_acknowledged: true` after the officer acknowledges
that the search costs the Post money. Web forms require the same acknowledgment. Agents
must explain the cost and obtain that acknowledgment before submitting it. New Endeavors
that have never been discussed need no historical search; future attestations update them.
Refresh optionally names `meeting_id` to revisit only that record and the overview. Other
unchanged dated accounts are retained. Omit it to explicitly revisit all records for this
Endeavor. Run responses include `reuses` with provenance and `steps` for paid attempts.
For shared ambiguity, `ambiguity` identifies the unresolved revision, item keys, and
the shared result when available.
Bearer writes use the existing idempotency header and retain delegated provenance.

Management GET also returns `history_status` (one of `no_minutes`, `not_generated`,
`processing`, `failed`, `outdated`, `current`, `withdrawn`) and boolean `needs_attention`.
Only `failed` and `outdated` need attention. New histories and optional archive gaps
are neutral. `current` means the saved evidence and identity remain current; it does
not assert every historical meeting was searched. Catalog-only changes do not invalidate
that status. Changed covered source digests, identity/guidance, or quality policy do.
The overview and API use the same status policy.

Jobs includes Endeavor runs without exposing private minutes-drafting runs to users who
only manage agendas. Manual requester capability and token validity are checked again
before queued work and publication. Automatic runs record system actions under the
installation's enabled processing policy.

## Post 165 activation

The Post 165 deployment profile enables `ENDEAVOR_HISTORY_ENABLED=1` with the default
500,000-token daily organization budget. Deployment runs `db:prepare` before starting
Rails; the initial authorized backfill uses the existing bounded task and normal worker.
Other installations remain disabled unless explicitly configured.

## Activation and recovery

Run relevant tests and evaluate explicitly authorized real-data samples before enabling
production processing. The migration adds derived tables and freezes primary identity
only in future approval payloads; it never backfills or rewrites existing minutes.

`bin/rails endeavor_history:inventory` is read-only and reports current eligible revision
IDs/digests and prior run states. A bounded initial queue operation is
`LIMIT=10 AFTER_ID=0 bin/rails endeavor_history:backfill`; use its `next_after_id` to continue.
The task requires activation and may incur paid usage when workers execute.

The 15-minute reconciliation job recovers recorded attestation requests and established
manual/operator runs. It does not sweep fingerprints or infer spending authority from a
missing history. A failed first enqueue leaves the committed request available for the
next tick. Returning an older active run does not resolve newer attestation work: after
the old run finishes or is superseded, the outstanding request is dispatched. Existing
run claiming and the unique active-run index prevent duplicate stages. Requests whose
current catalog, identity, guidance, generation, or quality policy no longer matches are
deferred until a new attestation or explicit refresh; fingerprints still protect content.

Recovery requeues a pending run older than five minutes and marks a running run stalled
after 15 minutes without heartbeat. Transient `queue_error`, `worker_stalled`, `timeout`,
`rate_limit`, and `provider_error` failures have at most three attempts per original
request, with a 15-minute delay. `daily_budget` failures do not recover automatically,
including after midnight; they require explicit Refresh or a new qualifying attestation.
Semantic failures likewise await explicit Refresh or a new qualifying attestation. Saved candidates and
verified results are reused; timeout reservations remain recorded, so exactly-once
provider billing is not promised.

Retries name the original run rather than searching by today's fingerprint. They retain
its requester, delegated token, selected meeting, refresh ID, and retry root. Changed
source/catalog/guidance dependencies defer recovery with an append-only
`recovery_deferred` event, without creating a system run or resetting retry allowances.
Capability/token/disabled-account checks still run before each provider stage and
publication. Saving guidance alone queues nothing and cannot trigger spending on a later
tick; explicit Refresh and Resume remain paid, permission-checked operations.

### Rollout baseline

No migration or historical scan creates requests for old attestations or Endeavors with
missing histories. Pre-release refresh jobs containing only an Endeavor ID are no-ops.
Existing queued/failed runs need immutable recorded manual provenance or an explicit
backfill/attestation request to execute or recover. Unproven active system runs are retained
as failed `unproven_request` audit rows; they cannot block new authorized work. Established
legacy manual requests retain their original authority and scope. Officers may explicitly
refresh older histories; the bounded backfill task remains a separately authorized
operator action and is never scheduled by this change. Existing editions/results remain
intact and reusable.

The [trigger design](ENDEAVOR_HISTORY_TRIGGER_DESIGN.md) explains the journal, concurrency,
source-validity rules, and rollout. Offline regression and PostgreSQL race checks are
recorded there; they do not establish live model quality or production costs.

Disable generation with `ENDEAVOR_HISTORY_ENABLED=0`, or withdraw a particular Endeavor's
generated history. Withdrawal also suppresses its generated member display. Source minutes,
frozen primary associations, and audit editions remain intact. Use the repository release
entry point for an authorized deployment; this feature does not grant official-record
approval or deployment authority.

## Local verification — September 6, 2026

- Full Rails suite: 868 tests, 5,460 assertions, no failures/errors/skips.
- After including prompt/schema bytes in token reservations, the focused history suite:
  18 tests, 81 assertions, no failures/errors/skips.
- Focused RuboCop: 39 files, no offenses; the final reservation edit also passes.
- Zeitwerk eager loading, Tailwind build, and documentation links/diff whitespace pass.
- Brakeman: no errors or security warnings. Cached Bundler Audit: no vulnerabilities.
- Browser checks use a separate synthetic database, with member/admin pages at 1440px
  and 390px, no horizontal overflow, and keyboard-operated source disclosures with
  visible focus. No production or development member records were changed by these checks.

Provider tests use synthetic responses. These results do not establish Astra's recall or
summary accuracy on real minutes. The subsequent authorized live evaluation and its
limited source-comparison findings are recorded separately in the linked report.
