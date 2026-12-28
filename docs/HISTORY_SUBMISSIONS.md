# History submissions

A visitor can offer a photograph, document, memory, correction or identification to
an American Legion Post. The visitor needs no account. Volunteers check the source,
permission and credit in Officer tools → Public website → History submissions.
Acceptance is a handoff to a human editing the public website repository. It leaves
the site unchanged. Integrated editing and publication are deferred to
[issue 238](https://github.com/AndreRobitaille/LegionPostTools/issues/238).

## What volunteers see

Lead with the work that needs attention. The dashboard shows the number of open
submissions and a link. The queue uses The 1919 meeting rows with reference, type,
date, current reviewer and next step. Separate open work and completed records.
Keep the original and proposed correction next to each other in reading order.
Number each file with its own caption, origin, rights and credit. Keep the separate
private contact section away from the proposed reader credit. The review page puts
the material and correspondence in the main column and the current decision and
assignment in a narrow rail. Stack these on a phone with a jump to the actions.

Use the existing navy (#0A2240), gold (#C6A15B), cream (#F4EEDD), paper (#FBF7EC)
and ink (#1B222B), reserving Legion red (#8C1622) for attention or decline.
Use system sans, tracked diamond headings and the existing stacked forms.
Keep body and control type at least 16px and supporting type at least 14px.
The contributor sees a single, narrow question and reply form.

## Authority and decisions

- Resolve the Commander from the active Post office with the Commander handoff
  duty (`approve_minutes`), its current dated assignment in the Post time zone
  and an enabled sign-in account. This follows the same office designation as
  the Commander's agenda. A personal minutes grant does not designate a Commander.
- A separate `review_history_submissions` grant on a person or current office
  allows trusted volunteers to review the queue. Setup, technical administration,
  membership work and publishing alone grant no access. Assign only to another
  eligible reviewer. Assignment coordinates the work and never grants access.
  Recheck authority on every read, download and decision, including after turnover.
- Keep the submitted evidence intact. Record dated actions with the reviewer,
  private notes, questions, replies, decisions and public links. Check the saved
  version under a lock. A stale form cannot reverse another volunteer's work.
- A volunteer can ask for clarification, accept for manual editing, decline with
  a reason or link to an existing submission as a duplicate. A new question
  replaces the previous reply link. A reply returns the item to review. Only
  after acceptance can a volunteer record a manual update and its exact History
  URL. Reopening requires a reason and keeps earlier decisions in the history.
- Send only a general alert with a members link to the current Commander. Send
  the contributor a receipt with an opaque reference. Questions stay on the
  members host behind a signed, expiring, single-question link. The fragment
  reaches the app through a filtered form POST. Opening the link cannot consume
  it. Only one response to the current question is accepted. A contributor
  cannot browse submissions, contact details, files, volunteers or private notes.
  No follow-up opt-out or marketing enrollment is part of this exchange.

## Server contract and privacy

The public site owns the same-site form, exact target lookup and abuse checks.
Its server POSTs multipart data to `/history_submissions/intake` with a separate
`Authorization: Bearer` credential. Never embed it in a page. The website feed
stays read-only. Use a fresh random `HISTORY_INTAKE_TOKEN` (32 bytes or more)
or encrypted `history_intake_token` credential, unique to this pair of apps.
Set `HISTORY_PUBLIC_ORIGIN` to the canonical HTTPS public origin. Never fetch
submitted URLs. Require stable History links for corrections and identifications.

The text field `payload` is a UTF-8 JSON object. Repeat `files[]` in the order
of the attachment descriptions. Limit the body to 32 MiB including framing,
the JSON to 256 KiB and the five or fewer JPEG, PNG, WebP or PDF uploads to
15 MiB each and 30 MiB together. Store originals privately without generating
public blob URLs or previews. Serve only through an authorized, no-store download.
Treat originals as untrusted and check them before making a public derivative.
Do not put contact details, file contents or answers in logs, job arguments,
public snapshots or alert emails.

- Always send `request_id` (UUID v4), `kind`, `full_name`, `email`, optional
  `phone`, `credit` (may be Anonymous), `permission` and `complete` (true),
  `basis` (witness, family, scan, print or web) and `evidence`.
- For photos and story send `when` including year, `where`, `people` and `post`.
  For story add `account`. For fix and identify send `target_url` and
  `target_title`, with `before` and `change` for fix or `who` and `spot` for identify.
- Each entry in `attachments` needs a unique `caption`, `origin`, `license` (own,
  grant or public) and `rights`. Photos and the scan basis require a file.
  Limit text to 300 characters apart from target URL (1024), target title (500)
  and account, change, caption and evidence (4000).
- Return only the reference on create (201) and identical retry (200). Reuse
  the original ID and files after a lost response. Reject conflicting reuse
  (409), invalid input (422), invalid credentials (401), excessive traffic (429)
  and unavailable service (503). The server-only header
  `History-Validation-Only: 1` exercises authentication and validation, returning
  200 and `{"valid":true}` without creating a submission, storing files or sending
  email. Never forward that header from a browser. Use a synthetic address
  ending in `@example.invalid` for probes. The create path rejects the reserved
  `.invalid` domain even if an intermediary removes the validation header.
  Validation traffic uses a separate in-memory rate counter so it cannot write
  to the production cache or consume the public site's submission quota.

## Mail and operation

The submission, file metadata, receipt event and two outgoing messages commit
together. `HistoryDeliveryJob` sends by ID after commit. The two-minute Solid Queue
schedule picks up missed enqueues and due retries. Each send rechecks current
Commander authority or whether the question is still open. Ambiguous or missing
Commander assignments hold the alert. The queue remains available to authorized
reviewers. An answer also alerts the current Commander.

Use the installation's usual `MAIL_PROVIDER`. With Loops, create a separate
transactional email using [the message](../emails/history-v1.lmx) and
[its settings](../emails/history-v1.json). Configure the published ID as encrypted
`history_loops_template_id` or `HISTORY_LOOPS_TEMPLATE_ID`. Keep the Post 165
sender username `commander`. Replies use the monitored minutes reply address,
falling back to the Post's public email. Use the existing Loops credential.
Keep `APP_HOST` on the members site and production links on HTTPS. Other
installations using Action Mailer require working SMTP and a sender.

The [Loops transactional API](https://loops.so/docs/transactional) receives
the fixed message variables with audience enrollment disabled. The officer
email links to the sign-in protected queue. The question link uses the URL
fragment to keep the credential out of request logs. A signed link expires
14 days after the question and stops working on reply, replacement or decision.

The worker commits its claim before sending. If it disappears, the claim becomes
available after five minutes. For Loops, retry the same message and key for up to
23 hours, inside the [provider's 24-hour limit](https://loops.so/docs/api-reference/intro).
A changed recipient or message, expired window, duplicate response or exhausted
retries stops automatic attempts. SMTP has no equivalent key and requires a
manual check after an uncertain send. Provider acceptance and inbox delivery
are separate. Check the provider's activity
before confirming a retry on the record. Issue a fresh question if its link has
expired. An already accepted email cannot be retried from the review page.

## Verification

Use a synthetic Post and offline delivery for normal checks. Exercise all four
contribution types, retries, mismatched evidence, expired authority, private
downloads, turn-taking and replay, provider and enqueue failure, and the
manual publication boundary. Test the public form against a separate synthetic
members database. Production checks use validation only, provider template
metadata and aggregate configuration checks. An active worker and a published
template do not establish inbox delivery.
