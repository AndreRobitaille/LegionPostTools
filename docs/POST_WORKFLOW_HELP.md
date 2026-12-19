# Meeting templates, member help and upload verification

## December 19, 2026 design

A Post officer should be able to add a missing item while preparing a meeting
template. A member should be able to find a task by its name on the screen,
even when the member needs help signing in. Use the same instructions that
officers maintain in the repository.

### Create and add a catalog item (#44)

Keep the officer in the existing Add catalog item flow. Carry the meeting type
and selected section through the picker, a full-page catalog form, validation
and the return to that section. Show where the item will go even if the catalog
category is different. Reuse the catalog fields and wording controls. Explain
that the Post can reuse the new item, that templates get independent copies
and that past agendas stay unchanged. Cancel returns to the same picker.

Use a dedicated nested create path, current `manage_agendas` checks, a scoped
section lookup and one locked transaction for the active catalog entry and
the template copy. Give the form a server-issued identity to prevent duplicate
submissions without making titles unique. A stale or missing destination must
never fall back to a different section. Validate the catalog before copying
and preserve the existing Commander and Adjutant notes boundary.

### Help from maintained instructions (#147)

Use Menu → Help, together with links beside the relevant work. Provide public
email sign-in help with a direct return to the sign-in or code screen. All
other topics require a signed-in member. Explain membership access to anyone
signed in. Offer call sheets to current volunteers and managers, caller
assignment and paper results to managers, and account and position guidance
to settings administrators. Recompute authority on each request, including
bookmarks after turnover, drive closure or assignment expiry. When a reader
loses access, explain how to get help without disclosing work records.
The printing topic links to the separate Membership and Buddy Check drive lists.
For volunteers, retain only the purposes and years of accessible assignments.
Keep renewal and dues controls outside the Buddy Check workflow.

Only explicitly selected sections from maintained guides may appear. Use
stable topic names in URLs, render Markdown with a restricted HTML allowlist,
and keep action links in Rails views behind the same access checks. Never
accept a path or markup from a query parameter. No generation, tracking,
member examples, API handbook content or broad document browser.

### Visual direction

Follow The 1919. Use navy #0A2240, gold #C6A15B, cream #F4EEDD, paper #FBF7EC
and ink #1B222B. Use system sans for working headings and text, tracked capitals
for section labels, and the existing emblem on entry screens. Keep serif for
official documents. Aim for 17–18px instructions, 16px controls, 14px secondary
text, 13px minimum labels and 44px targets. Keep a visible keyboard focus.

Use the existing gold-edged destination strip to carry the officer's chosen
section into the form. For Help, organize a short task directory around Post
duties. Put a plain next action within reach of the relevant instructions.
Avoid adding another tab to the already full primary navigation.

    Add catalog item                     Help
    Meeting type · Section               Signing in
    [Create a new item]                  Sign in by email          ›
    Catalog rows              [Add]      Membership
                                         Print call sheets         ›
    New catalog item
    Meeting type · Section               ← Help
    Reuse and copy explanation           Print call sheets
    Catalog fields and document text     Numbered steps
    [Create and add] [Cancel]            [Open drives]

Keep one readable column for prose and forms at desktop widths and let controls
wrap on phones. Check both sizes, error recovery, keyboard navigation, exact
button names, later requests, duplicate submissions and direct access after
revocation. Confirm a source edit reaches the rendered topic.

### Storage verification (#43)

Website portraits are database columns. Test the real Active Storage disk path
with a synthetic text upload instead. In the isolated image workflow use
disposable PostgreSQL and a named volume, read through the app with current
authority, deny an unauthenticated request and compare the file before and
after both restart and replacement. Keep existing resource limits, worker and
purge checks intact. No provider requests, officer actions or real transcripts.

During an authorized production replacement, compare an isolated, disposable
non-member file using the configured storage service and verify the mount,
size and digest without reading member content. Keep release evidence separate
from the synthetic application exercise. Do not restart production just for
the check.

## Keeping Help current

The source for each topic is the text between the named opening comment
and the next closing comment in a reviewed guide. For example, the sign-in
topic in [the member guide](MEMBER_SIGN_IN_GUIDE.md) starts with
`<!-- help:sign-in -->` and ends with `<!-- /help -->`. The other topics come
from [Membership](MEMBERSHIP_WORKSPACE.md) and [user management](USER_MANAGEMENT_GUIDE.md).
The URL uses the topic identifier, so changing a heading does not break bookmarks.

1. When a screen changes, edit the relevant guide in the same change. Use the
   visible labels, state who can act and explain how to recover. Keep names,
   private examples, developer notes and unimplemented plans outside Help.
2. For a new task, choose a stable lowercase identifier, add one marked passage
   and register its title, summary, group, source and audience in
   [HelpTopic](../app/models/help_topic.rb). Never nest or repeat markers.
   Use prose, emphasis, lists, quotes and second- or third-level headings.
   The renderer strips attributes, links and images. Add permission-checked
   destinations in [the topic page](../app/views/help/show.html.erb) and
   appropriate links beside the task. Public sign-in is the only anonymous route.
3. For a new guide, review the entire file for inclusion in the image.
   Add only its exact path to `.dockerignore` and the production image workflow.
   Do not include the whole documentation tree.
4. Extend [request coverage](../test/controllers/help_controller_test.rb) and
   [browser coverage](../test/system/help_test.rb). Check the guide change in
   the rendered page, including button names, the next action, narrow widths,
   keyboard use and loss of access after the page is bookmarked.
5. The app reads the guides in its deployed revision. The production image check
   loads every excerpt and requests the public sign-in topic. A documentation
   edit reaches members through the normal verified image release. No separate
   content import or external publishing service is involved.
