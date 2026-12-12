# Page speed and usability

Members should be able to sign in, find a meeting and read its documents on a
phone with a slow connection. An officer should still be able to open a draft,
edit it immediately and see the saved wording on a later visit. Use Lighthouse
to find delays, then judge the change by those jobs.

## Design

- Keep the 1919 sunburst, full-color emblem, gold rules, navy actions and cream
  panels. Keep system sans for controls and serif for documents. Preserve the
  emblem's display size, reserve its space and serve smaller screen assets.
  Keep the original artwork for PDF generation.
- Give supporting text enough contrast on the darker card headings as well as
  the page background. Keep the labeled Menu, keyboard focus and large tap
  targets. On phones put the directory sort controls below the section heading
  so they fit without shrinking the text or hiding the Sort button.
- Keep calendar links and events in place while filters become interactive.
  Leave the normal filter form available when scripting is off.
- Load the menu and sign-in controls promptly. Load editing tools with forms
  that use them, including after Turbo navigation. Keep document styling on
  read-only pages. While an editor loads, mark the waiting field, keep the
  menu available and leave Save disabled. Start with a disabled button in the
  page itself so even a failed script cannot submit a partial form. Explain
  how to recover if loading fails. Keep the confirmation steps, print fidelity
  and full document content.
- Avoid repeating the same lookups for every row. Use the Post's local date,
  check current permissions on each request and preserve member/officer
  boundaries. Never share cached private pages between people or enable
  speculative requests to improve a score.

## How to check

Use the [synthetic role walkthrough](role_walkthroughs/README.md) and local
[Lighthouse](https://developer.chrome.com/docs/lighthouse/overview/) in a
separate browser profile. Keep private URLs, cookies, reports and screenshots
local. Use the same fixtures, compression and browser settings for both runs.
Check the final URL and visible content so a sign-in redirect cannot pass as a
fast member page.

1. Compare cold mobile and desktop loads of sign-in, dashboard, meetings,
   published agenda, calendar, People, officer tools, agenda builder and editor.
   Record requests, transferred bytes, largest contentful paint, layout shift,
   blocking time and accessibility failures. Repeat noisy runs and use medians.
2. At phone and desktop widths, sign in, open Menu, browse a meeting, change
   the calendar display, search and sort People, and open an editor through an
   ordinary link. Check keyboard use, wrapping, console errors, save and reload,
   validation failures and return navigation. Check a PDF separately.
3. Compare request work with a populated roster and meeting history. Exercise
   ordinary and officer views and recheck after a change of authority.

Google's [PageSpeed guidance](https://developers.google.com/speed/docs/insights/v5/about)
uses 2.5 seconds for largest contentful paint, 0.1 for cumulative layout shift
and 200 ms for interaction to next paint at the 75th percentile of field visits.
Lab runs are diagnostic. They cannot establish real-member percentiles or
substitute total blocking time for measured interactions. Leave the member
site's existing search exclusion in place. These checks require no tracking.

## December 12, 2026 comparison

The local test Post had 150 people, 46 meetings and a published agenda with
26 items. Both builds used precompiled assets and compression through Thruster.
Lighthouse 13.8.0 ran in Chromium 159 against 13 pages. Each page had three
cold mobile loads and one desktop check per build. These are mobile medians,
with 1 kB equal to 1,000 bytes.

| Page | Largest contentful paint | Transferred | Requests |
| --- | ---: | ---: | ---: |
| Sign in | 5.70 → 1.35 s | 1,122 → 159 kB | 39 → 13 |
| Dashboard | 1.05 → 0.60 s | 1,138 → 133 kB | 43 → 16 |
| Meetings | 1.54 → 0.60 s | 1,138 → 131 kB | 43 → 15 |
| Published agenda | 1.05 → 0.60 s | 1,139 → 177 kB | 43 → 16 |
| Calendar | 1.54 → 1.39 s | 1,140 → 134 kB | 44 → 17 |
| People | 1.54 → 1.39 s | 1,139 → 132 kB | 43 → 15 |
| Edit agenda item | 1.05 → 0.60 s | 1,139 → 428 kB | 43 → 19 |
| Edit minutes item | 1.56 → 0.60 s | 1,138 → 426 kB | 43 → 18 |

The largest paint on an editing page happens before the editor is ready.
Simulated mobile blocking time rose from 89 to 279 ms on the agenda item and
from 94 to 221 ms on the minutes item. In two separate cold typing trials per
build at 1.6 Mbps, 150 ms latency and 4× CPU slowdown, the agenda editor became
usable in about 3.2 seconds, down from 4.2. Typing could still pause briefly,
but both the title and rich text retained every character. Keep the formatting
tools and check readiness separately from paint.

The agenda used 23 uncached database queries, down from 55. The officer
meeting list used 22, down from 29, and checked transcript availability without
reading the text. People still used 22 uncached queries for a member. Reusing
the Post date and each person's office cut repeated query-cache hits from
345 to 46 on that page.

Across 28 page and role combinations, the browser checks found no horizontal
page overflow at ten widths from 320 to 1,366 pixels. Axe reported no violations
at 390 or 1,366 pixels. Keyboard navigation, a connection loss during editing,
calendar filters without JavaScript and the original 1,000-pixel emblem in
generated PDFs were checked separately.
