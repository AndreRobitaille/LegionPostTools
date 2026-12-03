# Shared discovery for newly attested minutes

November 5, 2026. Implementation scope: share complete-source extraction and its
independent verification; retain separate history composition and verification.
The model profile, official-record authority, and member presentation stay the same.

## Expected officer and member outcome

Attesting a meeting should not pay to read the same source separately for every
Endeavor. One extraction/check pair examines all eligible human-defined Endeavors,
including untagged mentions about active Endeavors. Only histories with changed facts
need new prose. The frozen minutes, primary links, and officer actions are never
rewritten. Members keep the existing source-backed history and source reader.

For one small source batch, ordinary discovery is two calls for the meeting, rather
than two per Endeavor. Larger sources retain whole-item batching and explicit input
limits. This is a call-count contract, not a measured dollar or accuracy claim.
Shared batching also limits the target-by-item coverage matrix to one entry per
200 configured output tokens (120 entries at the default cap). For example, 13
targets and 35 items require four source batches. This reserves output room for
negative coverage; unusually verbose facts can still hit the explicit provider cap.

## Scope and durable authority

When the shared-discovery switch is enabled, attestation records the same durable
per-Endeavor requests as before, adding a common group ID and frozen target identities,
guidance, and generations. Only active, non-withdrawn Endeavors receive paid work.
Completing an Endeavor stops queued and subsequent paid work, including manual searches.
Published histories and source links remain available under their existing rules. The
full catalog remains available as identity context for active work.
No paid work occurs inside the attestation transaction.

The shared path applies to the triggering attestation's revision. Older pending
revisions and explicit searches retain their target-specific processing and authority.
A later attestation skips older shared revisions whose automatic attempt failed
permanently and still lacks published coverage. Verified retained coverage is carried
forward. The skipped revision stays outside the edition's coverage, and officers can
explicitly search it with cost acknowledgment. Corrected revisions have new identities.

Each source batch returns exactly one complete item/outcome coverage record for every
target. A separate shared verifier checks every target against the complete supplied
source, including negative matches. An explicit ambiguous match withholds that
Endeavor's update and records its source items. The shared verifier checks every clear
target against the complete source and keeps the identity catalog available. An
all-ambiguous batch makes no verifier call. Explicit ambiguity alone never prompts
another full-batch generation. Other structural or verification failures still receive
at most one repair. There is no automatic paid fallback.

## Corrected attestations

A replacement attestation can reuse verified discovery evidence from the most recent
earlier attested revision of the same minutes. Compare immutable snapshots using
the stable minutes item key. Include each item's heading, section, primary Endeavor,
normalized body, and ordered outcomes with their recorded dispositions. Ignore the
revision prefix when comparing source units. Changes in attendance and formatting
that leave the discovery source identical require no discovery calls.

Reuse only complete, independently verified positive and negative coverage whose
normalization and matching context still apply. For a shared batch, choose the same
correction scope for all targets before dispatching. Include new and changed items
in new discovery and keep every eligible target in scope. A deleted item's facts
are removed. A moved outcome changes both of its item records. Use the existing
bounded full-source check for changed meeting context, headings, reorderings,
cross-item references, or missing trustworthy prior coverage.

Combine verified new coverage and retained entries, then validate the whole result
against the replacement source. Rebind retained evidence and citations to the new
revision. If the material facts and supporting passages still match, retain the
dated account and overview with their evidence IDs rebound. Compose an updated
account when facts change. Publish a derived edition through the existing authority
and stale-source checks. Reopening a draft does not order history work, and adoption
does not schedule an archive replay.

## Confirmed links on a new attestation

Compare complete discovery with a candidate that extracts a linked item's primary
Endeavor first and provisionally marks its other targets as having no match. Keep
untagged items in complete discovery. Give an independent verifier the full source
and all proposed decisions. A missed secondary association sends the meeting back
through complete discovery before any summary can use it. Include that fallback
in the comparison. A confirmed primary link by itself gives no evidence about other
targets. Keep the existing officer controls and production routing during evaluation.

The offline comparison used three synthetic source items, three targets per item,
and manually specified supporting units. The verifier in this experiment compares
the candidate's citations with that reference. Both routes accepted the same four
histories and retained every tested item/target decision after fallback.

| Report | Full discovery calls | Primary-first calls | Full discovery bytes per accepted history | Primary-first bytes per accepted history |
| --- | ---: | ---: | ---: | ---: |
| Linked only | 2 | 2 | 1,917 | 1,684 |
| Untagged | 2 | 2 | 2,983 | 2,983 |
| Mixed finance | 2 | 4 | 1,543 | 2,817 |

The bytes include serialized discovery and verification inputs and outputs. Each
accepted history adds the same writing/checking pair in both routes. The combined
workload takes 14 calls with complete discovery and 16 with primary-first routing.
At an illustrative four UTF-8 bytes per token, the Standard GPT-6 Astra input/output
rates and a common $0.022344 writing/checking cost give $0.03319 per accepted history
for complete discovery and $0.03508 for primary-first routing, including the mixed
case fallback. This model omits provider framing and unmeasured reasoning. It does
not establish billed cost. Keep complete discovery enabled. Reproduce the comparison
in the test database with
`CONFIRMED_LINK_REPORT=1 bin/rails test test/services/endeavor_history/confirmed_link_comparison_test.rb`.

## Smaller discovery and composition inputs

In discovery, keep one explicit decision per supplied item and target. Keep a
checkable assessment for every outcome, including negative assessments. Unrelated
entries carry no facts and need no narrative rationale. Keep useful reasons for
ambiguous decisions. The independent verifier still sees all supplied source units
and the complete set of decisions. Expand accepted compact results into the
established stored coverage format so existing editions and citations remain readable.

For composition, send every retained verified fact, its source units and item
headings, meeting dates, and the list of dated accounts to generate. Preserve the
disposition and context on cited outcomes. Older verified facts stay available to
the overview even when their dated accounts are reused. Keep the full verified
evidence in the edition for citations, corrections, and auditing. Measure discovery
and composition separately on the same synthetic inputs and model profile.
Prompt version `endeavor-incremental-5` records the changed provider schema and
composition input on subsequent attempts. A new prompt or schema does not change
attestation eligibility or schedule existing history for replay.

On the 33-item, three-target fixture, the discovery candidate went from 13,616 to
6,984 serialized bytes across the same 99 decisions. The complete-source verifier
input went from 16,164 to 9,532 bytes. On a separate composition fixture, the writing
input went from 8,687 to 4,785 bytes and its verifier input from 9,610 to 5,708 bytes,
with one writing call and one verification call. These measurements omit provider
framing and do not measure reported tokens, repair frequency, or billed cost.

## Repairing a localized verification failure

An independent shared verifier can name an Endeavor, item, and source-unit IDs for
each material finding. A repair regenerates only the reported targets and source
items, and replaces only the rejected item/target pairs. Verify the merged candidate
against the complete original batch before publication. A missing, inconsistent,
cross-batch, or unlocalized finding uses the existing bounded whole-batch repair.
An unsuccessful repair holds the work. Keep the advisory lock, provider reservation,
source and authority checks, and reuse of completed calls for both repair paths.
The regeneration and full recheck steps record whether repair was localized or
whole-batch, together with the item and target counts sent on that call.

## Sharing, interruption, and recovery

A database-unique discovery record identifies organization, group, exact source batch,
target context, and stage configuration. A PostgreSQL session advisory lock serializes
its producer without holding row locks during provider calls. Other Endeavor runs
wait and requeue without making paid calls. The producing run records usage once in
the existing stage ledger and saves the accepting shared result append-only.
Consumers record provenance pointing to that result, then use the existing per-Endeavor
fact IDs, composition, publication, and source readers.

The producer's existing bounded retry authority owns recovery. Followers cannot turn
a failed shared call into one retry per Endeavor. Completed producer stages are reused
on an authorized retry; unknown timeout costs retain reservations. Permanent failures,
daily-budget failures, or exhausted retries stop followers. Disabling history, withdrawal,
changed source/catalog/guidance, and revoked manual authority are checked before paid
calls and publication. A changed shared target context invalidates the shared batch.

Shared operational state can progress, but its input identity cannot change. Accepted
results retain database append-only protection. Every consumer still checks its own
current source snapshot and authority; a reusable result never grants spending authority.

## Qualification and rollout

`ENDEAVOR_HISTORY_SHARED_DISCOVERY_ENABLED=1` opts new attestations into this path;
the application default remains off. The Post 165 deployment profile enables sharing
after the bounded evaluation and authorized rollout; other installations must opt in.
Turning it off stops queued shared work rather than silently multiplying calls through
the old path. Shared extraction and verification inherit the corresponding discovery
settings unless `OPENAI_ENDEAVOR_SHARED_DISCOVERY_MODEL`,
`OPENAI_ENDEAVOR_SHARED_DISCOVERY_REASONING`, `OPENAI_ENDEAVOR_VERIFY_SHARED_DISCOVERY_MODEL`,
or `OPENAI_ENDEAVOR_VERIFY_SHARED_DISCOVERY_REASONING` overrides them. The Post 165
profile qualifies GPT-6.2 Sol high for shared extraction with GPT-6 Astra high as its
verifier. See the [release comparison](ENDEAVOR_MODEL_AND_COST_EVALUATION.md#post-165-release-qualification).

The authorized `GET /api/endeavors/:endeavor_id/history` response reports the configured
`enabled` and `shared_discovery_enabled` switches separately. Both must be true for new
attestations to use sharing; the shared switch alone does not enable processing. Reads
do not start work. Inspect run manifests and reuse provenance to distinguish shared
attestations from older or explicitly refreshed work.

The officer history page uses the existing 1919 search card. On a completed Endeavor,
plain body text explains how to reopen it before searching. Saved history and technical
details remain accessible from the same page. Use the existing type and spacing.

Offline fixtures must prove one shared pair across multiple histories, exclusion of
completed work, untagged matches, no-match verification, source-reader provenance, unchanged official
records, correction replacement, stale authority, concurrent producers, recovery after
extraction, target-scoped ambiguity, permanent failure fan-out, and no paid replay of
blocked revisions at the next attestation. Existing tests
remain useful for manual searches and publication. Synthetic provider fixtures establish
mechanics, not actual model recall. Paid qualification must independently inspect source
facts, annual-identity ambiguity, mixed reports, corrections, negative coverage, and
repair cost before enabling the switch in production.

## Bounded comparison

The explicit evaluation runner consumes a frozen JSON snapshot and writes private
files only. It uses production extraction, composition, schemas, validation and
repair rules, replacing persistence and shared coordination with an in-memory store.
Run shared, target-specific, and repeated shared passes against identical sources.
Expected associations and material facts must be written before inspecting output;
model verification alone is not a quality score. Review facts and final prose against
that checklist, including rejected motions, completed work, untagged finance,
overlapping identities, annual-event distinctions, corrections and negative matches.

Before each provider request, persist a conservative dollar reservation covering
input bytes plus overhead and the full output cap. Count incomplete responses when
usage is available, retain the reservation after unknown failures, and stop the whole
comparison on a budget or transport failure. No automatic retries outside production's
one semantic repair are allowed. Existing output files cannot be overwritten; all
passes in one invocation share one ceiling. Prices and model names must be explicit
and current; figures are list-price estimates, not invoice reconciliation.

Synthetic qualification precedes an authorized read-only replay of one representative
attested meeting. A replay never writes history editions or official minutes. Keep
private source and response files outside Git. Production observation follows only
after a separately authorized rollout: compare cost per attestation and source batch,
shared producer reuse, retries, failed/waiting consumers, and source-grounded quality.

Run only after explicit paid-evaluation authorization, with credentials supplied
securely. The ledger path must be outside the repository. Reuse the same path and
ceiling for every pass in the approved pilot; use a new label, never erase a failed
attempt or raise the ceiling to make a run fit.

```sh
RAILS_ENV=test ENDEAVOR_EVALUATION_AUTHORIZED=1 bin/rails runner \
  script/compare_endeavor_history.rb SNAPSHOT PRIVATE_LEDGER 10 synthetic-shared-1 shared
```

Repeat with labels `synthetic-baseline` / mode `baseline` and
`synthetic-shared-2` / mode `shared`. The synthetic source and prewritten expectations
are in `test/fixtures/files/endeavor_history_comparison.json`. Inspect the ledger's
source, requests, responses, accepted histories, model signatures and reserved costs.
It fixes service tier to standard, uses the production output cap, and refuses unknown
model prices or long-context inputs. An interrupted ledger is retained for inspection;
there is no automatic resume or paid replay. Snapshot expectations never reach the model.
