# Roadmap

This roadmap records current direction. It is expected to evolve as Post 165 uses the app.

## Completed Foundation

- Rails 8.1 application scaffold.
- PostgreSQL-backed domain model.
- First-run setup wizard.
- American Legion Post preset.
- People, users, positions, permissions, organizations, and meeting bodies.
- Passwordless authentication (complete, end-to-end): magic-link email sign-in; passkey
  WebAuthn **registration and sign-in** wired in the browser (feature-detected, with graceful
  fallback to the email link); an optional dashboard passkey invitation kept secondary to
  current Post business; and a Profile page to name, rename, and remove passkeys. Dev email is viewable via
  `letter_opener_web`; production email runs behind a replaceable delivery boundary (Loops.so).
  See `docs/superpowers/specs/2026-07-11-authentication-flow-design.md`.
- Compact authenticated app shell (header) + meeting-centered dashboard showing the next
  and most recent Meeting.
- Visual design system — "The 1919" Art Deco direction with palette, typography, component
  vocabulary, and a readability hard rule (`docs/superpowers/specs/2026-07-11-visual-design-system-design.md`).
- Styled sign-in and magic-link confirmation screens on a dedicated entry layout, using the
  official American Legion emblem and a configurable organization identity (name + locality).
- Roster-backed administration: admin section, National roster CSV import keyed by Member ID,
  dated read-only roster fields with 30-day freshness warnings, people/member list and detail
  views, person-to-user login management, app permission assignment, post role assignment with
  effective dates, and roster/login email mismatch review. See
  `docs/superpowers/specs/2026-07-11-admin-and-roster-import-design.md`.

## Current Documentation Foundation

- README for operators and repo visitors.
- Agent instructions.
- Purpose, users, architecture, roadmap, deployment notes, and Endeavor governance.

## Production Readiness Side-Roadmap

As a bounded operational track, prepare the first real production installation for Robert
E. Burns Post 165. This did not replace the core product sequence.

Completed for the first production setup:

- Configured `members.wipost165.org` on the shared Hetzner VPS as a separate Kamal service.
- Used install-specific names such as `legion_post_165_wi_tools` for service, databases, and volumes.
- Provisioned a dedicated PostgreSQL accessory and Active Storage volume for this install.
- Followed persistent SSH control-master discipline before Kamal and SSH-heavy production work, then tore the connection down afterward.
- Completed first-run setup for Robert E. Burns Post 165.
- Verified HTTPS app availability, health check, production magic-link delivery, production magic-link sign-in, and administrator dashboard access on the real hostname.
- Verified production passkey registration and passkey sign-in.
- Verified roster import and admin access-control workflows.
- Verified that `request.remote_ip` resolves to the real client IP behind the Kamal proxy.
- Confirmed the co-hosted TwoRiversReporter app still responded after deployment.
- Backup and restore are handled as server-side operations outside the application roadmap.
- Updated deployment documentation so the same pattern can later be repeated for another hosted American Legion post or unit without creating a SaaS/multi-tenant app.

## Completed: Structured Agendas Foundation

With authentication and roster-backed administration in place, build the meeting record core.

Completed for Structured Agendas foundation:

- Organization-owned agenda item catalog with editable local copies.
- Lean regular-meeting baseline seeded from The American Legion Officer's Guide and Manual of Ceremonies.
- Admin management for catalog categories, behavior types, active status, and rich text/script bodies.
- Meeting type templates: seeded PEC Meeting and Membership Meeting, admin-created meeting types, catalog-item picker, template-specific rich text wording overrides, and item ordering/removal.
- **Add catalog item → Create a new item** saves a reusable catalog entry and a copy in the chosen template section. Existing agendas keep their original text.
- Dated agendas: officer-created agendas for actual meeting dates, copied from meeting type templates, editable before approval/publication, with member read-only and printable HTML views.
- Structured agenda sections: reusable section chapters in meeting type templates, copied independently into dated agendas, with guided item placement, accessible ordering controls, and section-aware member/print views.

## Completed: Endeavors Foundation

- Long-lived post business with rich context, importance, optional overall due dates, usual meeting
  bodies, and active/completed lifecycle.
- Append-only dated updates and a continuity record that includes agenda appearances.
- Plain-language old-business priority suggestions from active Endeavors.
- Independent Endeavor snapshots added to chosen sections of draft agendas.
- Read access for signed-in members and management through `manage_agendas`.
- A final `endeavor_id` identity seam used by structured minutes items, without making
  meeting wording depend on later Endeavor edits.

See `docs/ENDEAVOR_DEVELOPMENT_PLAN.md` for the completed foundation, the minutes
integration contract, and intentionally deferred Endeavor work.

### Implemented locally: automatic Endeavor history and AI summaries

See the [design](ENDEAVOR_HISTORY_AI_DESIGN.md) and
[implementation plan](ENDEAVOR_HISTORY_AI_IMPLEMENTATION_PLAN.md).
The [earlier exploration](ENDEAVOR_MEMBER_HISTORY_EXPLORATION.md) records alternatives;
implementation is available locally. The [initial live Astra evaluation](ENDEAVOR_HISTORY_AI_LIVE_EVALUATION.md)
passed on three Endeavors; production activation remains pending.

- Deliver automatic discovery across full member-visible minutes, focused per-meeting
  summaries, and a cited cross-meeting overview in the first version. Preserve relevant
  source passages, complete decisions, source identity, and authority labels, alongside
  officer updates and upcoming published agendas.
- Verify discovery coverage and summary fidelity before automatic publication, with
  bounded repair and explicit failure handling. No routine human review queue. Provide
  admin reruns and versioned clarifying guidance; guidance never substitutes for evidence.
- Keep AI evidence associations separate from the human-defined Endeavor and immutable
  minutes. Include correction handling, complete-history refresh, API parity, and measured
  quality/cost evaluation in implementation.
- Simple next steps and optional task deadlines are now implemented.

## Completed: Member calendar and Endeavor activities

Released September 6 at `f22eec3`: top-level member calendar, central event management,
multiple activities per Endeavor, optional project/task due dates, task completion and
reopening, and public-only preview. Source-supported production seeding added eighteen
past/upcoming events while preserving official records. Public website synchronization
remains future work. See `docs/CALENDAR.md` and `docs/ENDEAVOR_ACTIVITIES.md`.

The follow-up private API parity extension provides: calendar reads, safe
public projection, paginated event/task history, event management, task lifecycle, and
project deadline edits. The permission-filtered
handbook and local operator/developer documentation cover it in `docs/CALENDAR_API.md`.

## Completed: Agenda Presentation and Navigation

Completed before beginning the minutes lifecycle:

- Polished member-facing meeting docket and published-agenda document.
- Responsive and print presentation suitable for reading at a meeting or distributing
  as a printed handout.
- Primary navigation links only to working features, including member Meetings access.
- Active-state, permission, keyboard, desktop, and phone-width verification.
- See `docs/AGENDA_PRESENTATION.md`.

## Completed: Commander and Adjutant Notes Copy and Officer Roll Call

- Independent controls for wording shown on member agendas and carried into draft minutes.
- Private rich-text Commander scripts copied through catalog, template, and dated snapshots.
- Separate member and Commander/Adjutant notes print documents with no private-content
  leakage. Only a current configured Commander or Adjutant may open the notes copy.
- Meeting-date officer roll-call snapshots with required-office vacancies and deliberate
  draft refresh.
- Compact Present, Absent, and Excused worksheet treatment for desktop, phone, and print.
- See `docs/COMMANDER_AGENDA_AND_ROLL_CALL.md`.

## Completed: Officer Agent Operability

Let Grok Bot (and later a similar machine-resident agent) operate the app as a
delegate for the particular signed-in member, using that user's current grants.
When the member holds an assigned office, the generated instructions identify it;
otherwise they identify the user as a post member. The Bot does the thinking. The
app stays a predictable operations tool.

Immediate jobs this phase must unlock:

- Explicit orders such as “create a basic PEC agenda for next Tuesday” and
  “add the car show topic to the next meeting agenda.”
- Morning group-chat triage **in Grok Bot**, which then creates or updates
  Endeavors and draft agenda entries here. Chat never enters this app.

Grok Bot is intended to be the signed-in user's delegate for ordinary work, not a
weaker integration account. Browser sessions and personal agent tokens are credential
choices; either represents the user's current delegated grants. Official minutes actions
still require an explicit human instruction and exact capability. A bearer token may
execute that instruction and must leave idempotent agent-token provenance.

Build:

- Private session-or-bearer JSON for meeting bodies, meeting types, the agenda catalog,
  dated agendas and their items, dated officer-list snapshots, and Endeavors. Same
  `can?` rules as the HTML app.
- Generated handbook at `GET /api` (login required) so the Bot can learn this
  installation without a human manual, MCP, or public docs. Standing
  instructions to paste into the Bot live in `docs/agent-operator-skill.md`
  (what the app is, URL, sign-in, then `/api`). Job routines stay in the Bot.
- Lists, not search. The Bot matches names from the list.
- A guided historical-business workflow that lists before creating, targets exact section
  ids, uses standalone dated rows for one-meeting business, links long-lived business to
  Endeavors without duplication, and explicitly reorders each changed section from the
  officer-supplied complete order.
- Destructive and snapshot-reset actions appear separately under **Only when asked**.
- Draft-only creates unless the human explicitly asks to approve or publish.
- Verify the Agent Computer browser can sign in and reach `/api` (watch
  `allow_browser`).
- Bearer-authenticated mutations require persisted idempotency keys and record agent-token
  execution provenance.
- Bind each official-minutes mutation to the exact record/action/version and preserve
  agent-execution audit provenance. Bearer tokens may execute the human's current
  capability when the human explicitly requests the act.

The first slice deliberately did not build TUI, CLI package, MCP, public `llms.txt`,
chat ingest, or minutes endpoints. The completed access phase added personal agent
tokens, and the completed draft-minutes parity extension now exposes the ordinary
officer/admin work that exists in the HTML app without adding those broader protocol
surfaces.

See `docs/superpowers/specs/2026-08-22-officer-agent-operability-design.md`,
`docs/superpowers/plans/2026-08-22-officer-agent-operability.md`, and
`docs/superpowers/specs/2026-08-29-agent-agenda-api-parity-design.md`.

Structured minutes, lifecycle-aware PDFs, transcript review, AI runs, background-job
status, account controls, exact approval, and exact attestation are now in the generated
handbook. Members can read the attested record in the application. Automatic minutes
email goes only to the designated, enrolled office entries on Minutes distribution;
it does not mail the wider membership. See [the live setup](MINUTES_EMAIL_DISTRIBUTION.md).

## Completed: Agent Sign-in and Access

- Added a browser-bound, eight-digit code to the same email as the one-click link.
- Added Profile-managed, named, expiring, revocable personal agent tokens, plus
  administrative revocation without impersonation.
- Token creation requires recent human authentication.
- Token-authenticated mutations require idempotency keys and record execution provenance.
- `/api` adapts to session or bearer authentication, and Agent access generates a
  personalized, copyable standing brief that directs the Bot to reread `/api` each session.
- Code sign-in, token access, revocation, negative security cases, and desktop/phone UI
  were verified before deployment.

See `docs/superpowers/specs/2026-08-22-agent-sign-in-and-access-design.md` and
`docs/superpowers/plans/2026-08-22-agent-sign-in-and-access.md`.

## Completed: Meeting Foundation and Member Archive

The first validation case is concrete: an already-held Post meeting has one structured
agenda and an available recording transcript. The first-class Meeting and member archive
foundation is complete: officers can create occurrences before their documents, agendas
belong to Meetings with historical heading/place snapshots, members can browse upcoming
and past Meetings, and the private API follows the same boundary.

The governing foundation design is
`docs/MEETING_FOUNDATION_AND_MEMBER_ARCHIVE.md`.
It settles the first-class Meeting boundary, historical document snapshots, member
archive, time-zone handling, and the future minutes states that the archive must present
honestly.

### Completed Slice 1: First-class Meeting and member archive

- Add an organization-owned `Meeting` as the durable occurrence, with its meeting body,
  optional meeting type, local date/time, title, and snapshotted venue name/address. A
  saved Meeting is visible to signed-in members even when it has no published agenda; do
  not add a second meeting-publication workflow in this private member app.
- Add an installation-configured time zone for entry and display while storing timestamps
  in UTC. Historical evening meetings must not move to the wrong local date.
- Give each `DatedAgenda` one unique, required `meeting_id` after a safe backfill, and make
  future agenda creation begin from a Meeting. A Meeting may exist before an agenda is
  created or published, but an agenda may not exist without its Meeting.
- Keep Meeting schedule/place data separate from the agenda's historical document snapshot.
  Creating an agenda copies the Meeting heading and venue. Draft agenda details may follow
  deliberate Meeting edits, but approved or published agenda wording must never be silently
  rewritten.
- Build **Administration -> Meetings** as the officer workspace: create or backfill a
  Meeting, edit its date/time/place, and create or open its agenda. Use the effective
  Meeting Body/organization venue as editable defaults and snapshot the submitted values;
  do not introduce a reusable Places subsystem.
- Rebuild member Meetings around occurrences: a prominent next meeting, other upcoming
  meetings, and a reverse-chronological record of past meetings. Dashboard and index rows
  open the best member-visible document directly, or present a plain noninteractive
  availability message. The Meeting detail page remains available for context and deep links.
- Show the best available record prominently: no published agenda, published agenda,
  attested minutes awaiting membership approval, or membership-approved official minutes. When minutes become
  primary, retain the published agenda as quieter historical evidence.
- Update the private Meeting/agenda API and generated handbook in the same slice so an
  authorized delegated agent cannot bypass the first-class Meeting boundary.

## Structured Minutes Lifecycle

The detailed governing design is `docs/MINUTES_LIFECYCLE.md`. Build the next slices so the
web app can use the historical Meeting, agenda, and transcript as distinct sources to
prepare an OpenAI-generated structured first pass; let the Adjutant correct it without
inventing missing facts; and carry one exact revision through human review, attestation,
later membership approval, and immutable correction history.

Do not attach minutes directly to a dated agenda or make the agenda stand in for the
Meeting. Build the structured editor and AI generation in the same slice: the editor is
the safe correction foundation and manual fallback, while the generated first pass is the
normal Adjutant experience.

### Completed Slice 2: Private source material and structured draft minutes

- Add one optional `Minutes` record per Meeting, with structured `MinutesSection` and
  `MinutesItem` children rather than one large rich-text document.
- Seed a draft from the linked agenda by copying section/item wording, behavior intent,
  source `dated_agenda_item_id`, and optional direct `endeavor_id`. All copied wording is
  an independent minutes snapshot.
- Permit standalone minutes items for unplanned business. Never infer an Endeavor from a
  copied title or classification; a human must confirm any new identity link.
- Carry the dated officer-list snapshot into minutes attendance, then record actual
  Present, Absent, and Excused results in minutes-owned rows. Do not mutate the published
  agenda worksheet.
- Represent substantive outcomes as structured content attached to a minutes item. The
  initial design must cover narrative, motions/decisions, mover and seconder snapshots
  when known, and the recorded outcome without attempting a general parliamentary engine.
- Make the AI first pass selectively complete enough for an absent member to understand
  material discussion, disagreement, names, dates, numbers, commitments, and next steps,
  while keeping Sick Call and Service Officer details anonymous and non-identifying.
- Accept transcript paste first and a narrowly supported text-file upload when useful.
  Treat the transcript as restricted source material, separate from the official minutes,
  excluded from member and print output, and governed by an explicit retention/deletion
  decision before production use.
- Implement the manual editor first as the safe domain foundation and fallback, then make
  an OpenAI-generated first pass the primary Adjutant path before Slice 2 is complete. Use
  strict structured output behind a replaceable provider boundary; record prompt,
  source/run, and review provenance; surface uncertainty; and never invent attendance,
  motions, seconds, votes, decisions, or Endeavor identity.
- After transcript suggestions are proven, add roster-backed human identity resolution for
  movers and seconders. Show full names and meeting-relevant Post roles, preserve the
  transcript's spoken-name evidence, require a human selection, freeze a full-name snapshot,
  and retain explicit **Not identified** and **Not in roster** paths.
- Give officers an admin Jobs console for background work. Use durable workflow runs as
  the authority, show queue health separately, and make failed AI draft retries create a
  linked new attempt while discard preserves the original record.
- Expose the proven workflow through the private API so a bot or agent can perform ordinary
  `manage_minutes` work on the officer's behalf: attach and explicitly read restricted
  transcripts, create and edit the structured draft, review AI suggestions and attendance,
  resolve roster identities, inspect durable runs, and retrieve the current lifecycle-aware
  minutes PDF. Keep AI
  transmission/retry and destructive/account-control changes under **Only when asked**.
- Preserve the authority boundary: approval and attestation require their explicit
  capabilities and exact record digest. The API may execute them on the human's direct
  instruction and records bearer-token provenance.

### Slice 3: Human review, approval, and attestation

**Implemented:** exact immutable approval revisions, different-person Adjutant
attestation, append-only lifecycle records, signed-in one-use confirmation, direct
idempotent bearer execution, member-visible attested minutes awaiting membership approval,
audited reopening, and recording membership approval against an exact revision.

- Keep the MVP state machine small: `draft` -> `approved` -> `attested` -> `membership_approved`.
  Review is an activity within draft, not a separate persisted status unless officer use
  proves a handoff state is necessary.
- `manage_minutes` controls drafting. Commander approval, Adjutant attestation, and later
  membership-approval recording use explicit capabilities rather than inferred job titles
  or administrator power. The former motion-specific capability is
  `record_minutes_approval` because the membership may approve without a motion.
- The Commander receives the Adjutant's ordinary minutes-management authority but never
  `attest_minutes`; signing/attestation remains the deliberately separate Adjutant act.
- Attested minutes become the member-visible pre-approval record. An explicit reopen may
  return approved or attested minutes to draft, but it must preserve who reopened them and
  when, invalidate the superseded approval/attestation, and require the human workflow
  again.
- Signed-in approval and attestation use fresh, one-use, record/action/version-bound
  confirmation with passkey-preferred, email-code fallback reauthentication. Bearer
  tokens carry the same human capability, may execute the exact explicitly requested act,
  and must preserve idempotency plus agent-token provenance.

Attested and official PDFs render immutable revisions. Automatic PDF email to designated
office recipients, corrected copies and per-address delivery records are implemented; see
[minutes email distribution](MINUTES_EMAIL_DISTRIBUTION.md). Broader membership email
([#49](https://github.com/AndreRobitaille/LegionPostTools/issues/49)), officer action
notifications ([#48](https://github.com/AndreRobitaille/LegionPostTools/issues/48)), later
amendments and remaining delegated actions are still tracked in GitHub Issues.

## Open Work

### Released: first membership workspace

The [October 11 membership design](MEMBERSHIP_MANAGEMENT_DESIGN.md) records National
and Wisconsin research, separate local dues and National standing, Adjutant report
snapshots, volunteer assignments, web/PDF membership drives, member self-reports,
and Post Excellence evidence. The [first workspace](MEMBERSHIP_WORKSPACE.md) now
implements year-specific worklists, outreach, assigned volunteers, finished call
sheet PDFs, separate local dues/National payment reports/Post-share check registers,
corrections, and frozen Adjutant summaries. Released October 11, 2026 as `7f862d5`.
Partial-payment and transmittal accounting, member prompts, and award/Department form evidence
remain later slices. Post-specific dues handling and additional recurring report
editions remain operational discovery items. Integrated email and optional texting
follow manual outreach.

### Planned: in-app help from maintained documentation

Tracked in [GitHub issue #147](https://github.com/AndreRobitaille/LegionPostTools/issues/147).

Provide task-based help inside the website, with contextual links from the screens
where people need it. Reuse maintained operator guides as the source of the help
content so website instructions and repository documentation stay in step.

Initial topics should cover sign-in, officer assignments and access, membership
drive volunteers, printing call sheets, and entering returned paper results. The
[membership workspace guide](MEMBERSHIP_WORKSPACE.md),
[user-management guide](USER_MANAGEMENT_GUIDE.md), and
[member sign-in guide](MEMBER_SIGN_IN_GUIDE.md) provide the starting material.
Preserve stable topic headings, exact screen/button names, and clear distinctions
between available behavior, limitations, and planned features. Separate policy
explanations from step-by-step tasks and developer/API details.

Help should explain the reader's current access and identify when a task needs an
administrator or membership manager. It must not expose private member records.
The publishing/rendering approach and visual design remain to be designed;
no in-app help system is implemented by this documentation update.

Open work, priorities, and status live in GitHub Issues: https://github.com/AndreRobitaille/LegionPostTools/issues
