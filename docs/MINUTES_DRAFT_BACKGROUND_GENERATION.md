# Reliable AI minutes generation

Design and implementation contract, October 7, 2026.

## Problem and intended behavior

The October 6 Membership Meeting had three failed first-pass attempts on October 7.
Each ran for approximately 721 seconds: a synchronous OpenAI request timed out after
360 seconds, then the SDK automatically submitted the same generation again. No
provider response ID survived either timeout. The worker started the jobs immediately;
an earlier, larger transcript had succeeded with the same model and prompt.

Submit one Responses API request with `background: true` and `store: false`, then
persist its response and request IDs on the existing `MinutesDraftRun`. While OpenAI
reports `queued` or `in_progress`, schedule another Solid Queue job after ten seconds
to retrieve that response. Polling jobs release the worker between checks. Disable SDK
retries, so a lost submission response cannot silently start another paid generation.

October 29 spend control: creation also sets `prompt_cache_options.mode` to `explicit`
without breakpoints, avoiding implicit cache writes for the changing minutes input.
Polling continues to retrieve the same response. See [spend control](ENDEAVOR_HISTORY_SPEND_CONTROL.md).

Keep the current model, high reasoning, prompt, output cap, citation validation, and
human review. The existing dispatch page continues to show `running` until a complete,
validated result creates suggestions. No visual layout or user action changes are needed.
Minutes text, attendance, outcomes, and official-record authority remain human-controlled.

The draft-start disclosure must accurately name the configured model and explain temporary
background-response storage before an officer sends the transcript. Visual direction:
preserve The 1919's navy/cream/gold, existing typography, disclosure panel, and source ticket.
Use 16px body text and source values, and raise source-ticket labels to the 13px minimum.
Change the wording within those components;
keep the submission and manual-workspace actions together. Critique the rendered page at
1400px and 390px, including wrapping, horizontal overflow, and the disclosure's legibility.

## Failure and recovery boundaries

- Default each HTTP request to 60 seconds, independently of a 30-minute overall
  generation deadline measured from the durable run start. Existing installations may
  override the HTTP limit with `OPENAI_MINUTES_TIMEOUT_SECONDS`; the overall limit uses
  `MINUTES_DRAFT_GENERATION_TIMEOUT_SECONDS`.
- Re-entering a running attempt with a recorded response ID retrieves that response;
  it never submits another generation. Duplicate jobs cannot stage the result twice or
  overwrite a terminal run. A running attempt with no recorded ID must never be resubmitted.
- Retry transient retrieval timeouts, connection failures, and server errors within the
  overall deadline. Configuration, malformed output, and other terminal errors fail the
  attempt. Preserve already-recorded provider IDs on every failure.
- On overall expiry or unavailable/changed source, attempt cancellation of the known
  response once, then record failure. Cancellation failure cannot trigger regeneration
  or hide the local failure. Failed submission and worker/queue errors remain explicit.
- Recheck draft editability and transcript digest before staging results. A completed
  attempt creates source-bound suggestions atomically and does not apply them.
- A lost initial HTTP response may leave an unknown remote request. This design does
  not promise exactly-once provider execution, automatic crash recovery, or known cost
  when provider usage is unavailable. A deliberate user retry remains a new attempt.

## Attempt accounting

Save the reported model, safe provider status and terminal reason, request and
response IDs, and token counts on the existing draft run. Save terminal metadata
before validating suggestions, so a rejected response still contributes its usage.
The provider reason is a recognized code. The run's failure category describes
what happened in the app, including refusal and local validation errors. Keep all
source text, partial output, and provider error messages outside the run metadata.

Count each run once. A repeated job uses the recorded response ID while the run is
active and leaves terminal runs alone. A deliberate retry has its own usage and
links to the original run. Keep every unreported token count null. Reasoning tokens
are part of output, while cached-input and cache-write tokens describe input.
The existing permission-filtered Jobs API returns the safe metadata for diagnosis.

### Read-only usage baseline

Run this query in `psql` against an authorized database. It emits aggregate metadata
only. The minutes rows count draft runs, including queue failures and lost submissions.
The Endeavor rows count recorded provider steps, with the parent run's outcome.
Reused Endeavor results are excluded, including legacy reuse markers in the steps.
Reserved Endeavor amounts are
estimates and are excluded from reported usage. `unknown_total_attempts` counts missing
provider totals, including those reservations. Each sum stays null if no attempt in
that group reported the category. The sums measure provider-reported tokens and do
not establish billed charges or show prior usage the app already dropped.

```sql
BEGIN READ ONLY;

WITH attempts AS (
  SELECT 'minutes_draft' AS workflow, 'generation' AS stage, model, status AS outcome,
         retry_of_id IS NOT NULL AS retry,
         input_tokens, output_tokens, reasoning_tokens, cached_input_tokens,
         cache_write_tokens, total_tokens
  FROM minutes_draft_runs

  UNION ALL

  SELECT 'endeavor_history', step->>'stage', step->>'model', run.status,
         EXISTS (
           SELECT 1 FROM endeavor_history_events AS event
           WHERE event.endeavor_history_run_id = run.id AND event.action = 'requested'
             AND event.metadata->>'retry_of_id' IS NOT NULL
         ),
         CASE WHEN usage_reported THEN (step->>'input_tokens')::bigint END,
         CASE WHEN usage_reported THEN (step->>'output_tokens')::bigint END,
         CASE WHEN usage_reported THEN (step->>'reasoning_tokens')::bigint END,
         CASE WHEN usage_reported THEN (step->>'cached_input_tokens')::bigint END,
         CASE WHEN usage_reported THEN (step->>'cache_write_tokens')::bigint END,
         CASE WHEN usage_reported THEN (step->>'total_tokens')::bigint END
  FROM endeavor_history_runs AS run
  CROSS JOIN LATERAL jsonb_array_elements(run.steps) AS stages(step)
  CROSS JOIN LATERAL (SELECT step->>'reserved' IS DISTINCT FROM 'true' AS usage_reported) AS usage
  WHERE step->>'reused' IS DISTINCT FROM 'true'
)
SELECT workflow, stage, model, outcome, retry,
       count(*) AS attempts,
       count(*) FILTER (WHERE total_tokens IS NULL) AS unknown_total_attempts,
       sum(input_tokens) AS input_tokens,
       sum(output_tokens) AS output_tokens,
       sum(reasoning_tokens) AS reasoning_tokens,
       sum(cached_input_tokens) AS cached_input_tokens,
       sum(cache_write_tokens) AS cache_write_tokens,
       sum(total_tokens) AS total_tokens
FROM attempts
GROUP BY workflow, stage, model, outcome, retry
ORDER BY workflow, stage, model, outcome, retry;

COMMIT;
```

The December 3 development snapshot contained nine successful drafts with 370,267
reported total tokens and five failed drafts with unknown totals. It also contained
347 recorded Endeavor History provider steps across discovery, verification, and
composition, including retries. This is a baseline of stored usage across the
snapshot's history. It predates the failed-draft accounting change and does not
estimate a monthly bill.

## Privacy and validation

OpenAI background responses can use `store: false`, but temporary response storage
still supports asynchronous execution and polling (roughly ten minutes). Ordinary
abuse-monitoring controls also remain applicable. Do not claim zero retention or log
transcripts/model output. See [OpenAI background mode](https://developers.openai.com/api/docs/guides/background).

Use offline provider fixtures to cover submission, queued/in-progress polling, complete
results, transient and terminal errors, deadline cancellation, source/lifecycle changes,
duplicate completion, durable IDs, and queue scheduling failures. Run the Rails suite,
focused lint, and security checks. Live model access and this installation's background
mode acceptance remain unverified until a separately authorized generation.
