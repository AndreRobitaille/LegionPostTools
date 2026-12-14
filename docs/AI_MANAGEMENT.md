# AI management for one Post

## Decision and scope

Administration → Operations → AI management answers “what did our meeting work cost, what can still run, and who can change it?” This is the single-installation slice of #66–69. A signed-in human needs current `manage_settings` for every page and action. Existing meeting and history permissions still govern starting work. No new agent grants, autonomous retries, record changes or tenant billing.

Keep the existing installation defaults until an administrator acts. Use one optional recurring USD limit across all workflows, including historic work and retries. The local calendar month of dispatch owns each reservation. Warn on this page at 80%. Show ordinary work, history searches, repairs and retries separately. A zero limit stops new spend. Show estimates, outstanding holds, missing data and manually checked charges separately. Allow deliberate human reconciliation of a finished attempt against a bill with a recorded actor and amount. No provider billing import or claim of exact invoiced cost.

## Administrator guide

1. Open **Administration → Operations → AI management**. Open **Spending history** and choose a month. The chart ends with the month you choose. **Activity** filters unsuccessful work, calls awaiting a price and attempts costing at least $1. A failed run can contain successful paid requests.
2. In **Activity**, expand a request for usage, identifiers and its meeting or Endeavor when available. Check the amount against provider evidence before using **Confirm charge**. An explicit zero is appropriate only for a verified unbilled call. The effective amount replaces the estimate or hold, including when you correct an earlier confirmation. A pending entry must be at least a day old to adjust. Unpriced requests without a hold block a configured allowance until reconciled.
3. In **Settings**, enter the recurring monthly limit or leave it blank for no limit. Set **Protect for meetings** to keep optional searches from using the whole budget. Clear this amount when removing the limit. Expand each workflow to pause it or change its models. The installation must enable history. Model and reasoning defaults follow deployment settings. Queued drafts keep the model and reasoning chosen when prepared. In-progress history work stops if its configuration changes. Use the existing Jobs or history controls to deliberately retry when appropriate.
4. In **OpenAI key**, record the Post offices responsible for access and billing. This grants no authority. Test the active key or confirm your identity and paste a replacement. It must allow model listing. That check does not establish model availability or generation permission. Use a project key with the necessary permissions. Revoke retired keys at the provider. Removing the Post key restores installation settings. No key value can be retrieved from this screen.

## Endeavor model defaults · December 14, 2026

An administrator opening Settings must see which model and reasoning level a new request uses.
Keep the navy 1919 workflow legends, warm rules and full-size native controls. Put the actual
choice first in the selected text, for example “GPT 6.3 Astra · Default” and “Medium · Default”.
Stack controls on narrow screens. Choosing Default again clears only the saved choice for that
field. Officers can return to the previous model without changing other tasks.

Search past minutes, Check past minutes and Check shared updates use GPT 6.3 Astra at medium
effort with the evaluated prompts. Other tasks keep their existing models. Only these three
tasks offer Astra 6.3 for active use. Other comparisons remain informational. Model changes
apply to new work without starting requests, rewriting history or changing spending limits.
Verify the defaults against the live effective configuration, including any saved overrides.

## Interaction and visual direction

Use The 1919 workspace, system sans headings and copy, tracked section labels, and tabular numerals for comparable amounts. Navy #0A2240, gold #C6A15B, ink #1B222B, paper #FBF7EC, cream #F4EEDD and attention red #8C1622. Use a compact month selector and a bounded working column with a narrower allowance column. The signature is a single allowance bar with separate solid and striped segments for estimated spend and funds still held. Pair each segment with text amounts. Replace a generic grid of totals with named Post work and the actual runs behind the amount. Use the same section headers, rows and controls as Administration. Stack on phones, keep interactive text at 16px and targets at least 44px.

    AI management                 [Month]
    Plan ahead   Spending history   Cost estimator   Activity   Settings   OpenAI
    Meeting work by workflow    | Monthly allowance
    Prior months                | Estimate / held / left
    Attention and run details   | Change limit

Opening pages, changing period and filtering never contacts OpenAI. A separate explicit connection check lists models without generating content. Replacing a key requires recent authentication, a successful check and a fresh settings version. Keep only an authenticated encrypted override bound to this Post, using a purpose-specific key derived from the Rails secret. Never return the value, write it to logs or store it in an audit event. Remove the override explicitly to return to deployment credentials. Never fall back silently on decryption failure. Keep the service endpoint fixed. Do not rotate projects during pending background drafts.

## Accounting and recovery

- Backfill only existing safe usage metadata inside the database. Exclude reused history steps. Earlier amounts are retrospective estimates. Preserve unknowns, including missing or reserved counts.
- Serialize budget decisions and settings changes per organization. Reserve conservatively for bounded input and maximum output under the applicable price schedule before each paid submission, including verification, repair and retries. The existing daily history guard and installation switches still apply. Never hold a database lock over HTTP.
- One entry per actual submission. Poll and cancel against the original entry. Preserve reported counts and safe identifiers even when validation fails. Timeout or missing usage leaves a hold until later evidence or manual reconciliation. Do not store prompts, outputs, error bodies, names, or transcript text. Record declines without counting them as calls. Use existing deliberate recovery paths. Never replay because someone opened a page, changed a limit or selected a model.
- Store Standard USD rate snapshots from [OpenAI pricing](https://developers.openai.com/api/docs/pricing) and the model pages for [Astra](https://developers.openai.com/api/docs/models/gpt-6-astra), [Sol](https://developers.openai.com/api/docs/models/gpt-6.1-sol), [6.2 Sol](https://developers.openai.com/api/docs/models/gpt-6.2-sol), [6.2 Astra](https://developers.openai.com/api/docs/models/gpt-6.2-astra) and [Terra](https://developers.openai.com/api/docs/models/gpt-6.1-terra). Apply the long-context threshold to the whole request. Count cache reads and writes within input and reasoning within output. No special discounts, regional premiums or nonstandard service tiers. A limit controls local authorizations, not OpenAI's invoice or use of the same key elsewhere.
- Validate with synthetic records and offline transports. Check the later request after edits, loss of authority, stale forms, rejected secrets, stopped calls, month boundaries, concurrent reservations, missing usage, duplicate polling, and narrow and desktop browser layouts.

## Planning and reporting design · December 14, 2026

An incoming Post officer should be able to answer “Can we cover the next meetings and what needs my attention?” without selecting a model. Open on **Plan ahead**. Keep **Spending history** and **Cost estimator** next to it. Keep settings, individual requests and the provider key secondary. Use the palette and system type above, with strong navy headings and aligned tabular dollar amounts. Replace the generic grid of totals with a dated meeting list and a single segmented spending bar keyed to the same amounts in text. Gold marks future work, stripes distinguish unresolved holds. Use a horizontal, labeled bar for each month so the amounts and dates stay readable on phones. No hover-only information. Stack the calendar, advice and budget in reading order on narrow screens. Keep warnings specific with an adjacent recovery action.

    Plan ahead     Spending history     Cost estimator    | Activity  Settings  OpenAI key
    Can we cover this month's meetings?                   | Monthly limit
    Dated meeting list with estimated ranges               | Recorded / held / forecast
    Actions before the next meeting                        | Annual planning range

- Attribute costs to the triggering meeting, including draft retries, automatic updates, repairs and verification. Shared calls count once. Group deliberate searches and backfills by original request across retries. Keep unlinked expenses visible. Report the selected month's share separately from whole work totals. Show twelve calendar months, including months with no recorded calls. Describe the largest driver of change and distinguish incomplete periods. Track failed calls, repairs, processing times and human review decisions without treating edits as accuracy scores.
- Estimate from comparable completed work during the last year at current Standard prices. Use the Post calendar and meeting body. Show sample size and uncertainty. Avoid projecting already-started meetings twice. Annual planning uses recent operating patterns, excluding one-off projects. Separate likely costs from reserved amounts and the maximum preflight authorization. Never promise that an estimate authorizes a call. Insufficient data gets an explanation. A project estimate covers paid searches of prior meetings for one Endeavor. Compare 90 days of a chosen task at current and alternative rates, holding usage constant. Exclude missing usage and report coverage. No replay, write or model change from an estimate.
- An optional recurring portion of the monthly limit protects routine work. Manual and backfill history calls, including their repairs and retries, may only spend the remainder. Enforce inside the existing locked reservation and record declines. Default to no protection. Record who changed it. Let the Post identify offices responsible for provider access and billing without storing personal handoff notes or credentials.
- Check available model IDs weekly and on explicit connection tests. Separately compare reviewed prices and exact retirement notices against OpenAI's public documentation. Cache only limited metadata, never a provider error body or key. Warn on stale or failed checks and missing configured models. Listing cannot establish quality or permission to generate. No automatic upgrades or changes to prices, no recurring paid calls. Only recommend a change with relevant evidence. The screen must remain useful with no key or data.
- Verify synthetic mixed workloads, shared updates, old usage, cross-month retries, protected limits, missing costs, provider interruption, key turnover, officer revocation, estimator isolation and narrow and desktop layouts. Use offline provider fixtures only.


## Interpreting the figures

**Plan ahead** uses the Post’s local dates. It estimates meetings from today through month-end that have no recorded paid attempts yet. If there are none, it shows the next scheduled meeting separately. A meeting with a draft underway may still incur follow-up costs. The calendar only covers scheduled work. It cannot predict unscheduled retries or additional projects.

The planning range uses observed minimum and maximum costs for at least two comparable meetings with known usage, repriced at current settings. A meeting with unfinished or unsuccessful work is excluded unless a later attempt completes that task. Failures and retries in a completed task contribute to the price. The monthly low adds the low estimate to recorded expenses. The high also includes outstanding holds. Annual planning requires three completed meetings and three elapsed calendar months. It scales the observed range by the number of completed meetings per month from the first observed month through last month. Unusually long meetings can fall outside the observed range.

**Cost estimator** prices one Endeavor’s search across the requested number of meetings. It divides each completed project’s total by its paid discovery requests excluding repairs, then scales the range from at least two projects. Large meetings may require several searches, while reused evidence may cost nothing. The 90-day comparison prices identical recorded input, cache and output quantities at two current rates, independent of reconciled historical charges. Estimates assume unchanged behavior and exclude missing usage. The price comparison can cover an option that hasn’t passed a quality review.

The [OpenAI model list](https://developers.openai.com/api/reference/resources/models/methods/list/), [Standard rates](https://developers.openai.com/api/docs/pricing) and [API retirement notices](https://developers.openai.com/api/docs/deprecations) have different purposes. Weekly checks compare them separately. A failed check leaves the prior evidence stale. Rate differences and changes in the public document format need human review. The tested options refer to the [synthetic model evaluation](ENDEAVOR_MODEL_AND_COST_EVALUATION.md). A cheaper option is recommended only for the evaluated task and effort with current availability, reviewed prices and paired usage. [Astra 6.3](https://developers.openai.com/api/docs/models/gpt-6.3-astra) is qualified at medium effort for the three Endeavor tasks above.
