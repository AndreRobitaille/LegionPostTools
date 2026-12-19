# Commander and Adjutant Guide to User Management

This guide explains how to help members sign in, keep login access current with the
National roster, record Post officers, grant application permissions, and maintain
minutes email recipients.

The account, role, and permission controls described here require **Manage app settings**
(`manage_settings`). A Commander or Adjutant who does not see these controls should ask an
existing LegionPostTools administrator for that permission. Holding a Post office and
administering the application are intentionally separate responsibilities.
Membership drive management uses membership access, as described below.

## The Four Records to Keep Straight

LegionPostTools keeps four related but different things:

1. **National roster record** — imported membership information, including the roster
   email and member status. These fields cannot be edited in LegionPostTools.
2. **Login account** — whether this person can sign in and which email receives sign-in
   messages.
3. **Post role** — a dated office or responsibility, such as Commander, Adjutant, or
   Chaplain.
4. **Application permissions** — what the person may see or change in LegionPostTools.

Changing one does not automatically change all the others. For example, making someone
Commander does not create a login account or make that person a technical administrator.

## Are Members Enabled or Disabled by Default?

A roster import creates or updates the person record and automatically creates an enabled
login account for every Active or Grace member who has a usable, unique roster email.
Current members therefore do not need to be turned on one at a time.

| Account state | What happens |
| --- | --- |
| Active or Grace with a usable unique email | Account is created if needed and sign-in is enabled. |
| Active or Grace after an earlier roster disable | Sign-in is enabled again automatically. |
| Administrator selected **Disable sign-in** | Sign-in stays off until an administrator enables it again. |
| Expired or Deceased | Sign-in is disabled with the roster status recorded as the reason. |
| Missing from the newest roster | Sign-in is disabled with removal from the roster recorded as the reason. |
| Any other or unrecognized status | Sign-in is disabled with the status recorded, and the import reports the problem. |

The application will not disable the last enabled administrator, even if a roster change
would normally do so.

Automatic account creation is skipped when an Active or Grace member has a blank,
invalid, shared, or already-used email. The roster import completes, but its result lists
the member under problems that need review. Imports also replace an existing login
email with National's usable, unique email, preserving the same account and permissions.
Blank, invalid, shared, or occupied addresses keep the existing login email and produce
a review problem. A prior member choice to keep another address does not override an import.

The import result lists who received a new roster record and who received a new sign-in
account. An existing member can receive their first account on a later import. If a
previously Deceased record changes to another status, National's new status is applied
and the result prominently warns you to check it with National. Correct any mistake
there and import a fresh roster. Deliberately disabled accounts remain off. Older import
results may lack names because they recorded only counts.

## Find a Member

<!-- help:login-accounts -->
You need **Manage app settings** to manage sign-in. A Post office by itself
does not give that permission.

1. Sign in and open **People**.
2. Search by name or Member ID.
3. Select the member's name.
4. Under **Login Account**, check that sign-in is enabled and **Login email**
   matches the member's address. Never ask for the member's sign-in code.

## When someone cannot sign in

On **People**, choose a status under **Can sign in?** and select **Apply filters**.

- **Yes** means the account is enabled. Ask the member to check Spam or Junk
  and use the newest email.
- **No** means the account is disabled. Check the reason. For an eligible
  member disabled by an administrator, confirm the address and choose
  **Save email and enable sign-in** when access should resume.
- **No account** means the person has no login. An Active or Grace member
  with a unique, usable email normally gets one at roster import. After
  confirming eligibility and identity, you can enter a unique **Login email**
  and select **Create login account**.

For a wrong roster email, ask the Commander or Adjutant to correct it at
National Headquarters. Check the next roster import and have the member
request a fresh sign-in email. Roster eligibility still applies.
<!-- /help -->

## Review Automatically Created Accounts

After every roster import, review **Sign-in access** and any row or account problems on
the result page. It reports:

- new accounts created and enabled;
- sign-in emails updated from National, or kept because an address needs review;
- accounts enabled again by an Active or Grace status;
- accounts disabled by roster status or removal;
- accounts left off because an administrator disabled them; and
- current members whose missing, invalid, shared, or already-used email prevented account
  creation.

For an Active or Grace member with **No account**:

1. Correct the email at National Headquarters whenever the roster record is wrong.
2. Import the corrected roster.
3. If access is urgent, verify the member and the address independently, enter a unique
   **Login email** on the person's page, and select **Create login account**.

The new account follows National roster eligibility immediately. Creating an account does
not assign a Post role or grant administrative powers.

## Correct a Wrong Email Address

The roster email and login email are separate fields. Importing National's roster updates
both when the address is valid, unique, and available. Existing verification and outstanding
emailed sign-in challenges are cleared when the login email changes; request a fresh email.

### What to Tell the Member

> Your Post website uses the email address connected to your American Legion membership
> record. The Commander or Adjutant can help correct that National record. After the
> correction reaches our next roster import, we will make sure your login uses the new
> address and tell you when to try again.

Do not edit around an incorrect National record and treat the local workaround as the
permanent answer. Correct the source record first so future rosters, renewals, and Post
communications use the right address.

### Correction Procedure

1. Confirm the member's identity and the correct email address.
2. Have the Commander or Adjutant correct the email in the American Legion membership
   record at National Headquarters.
3. Import the updated National roster through **Admin → Import roster**.
4. Open **People**, find the member, and confirm that **Roster email** now shows the
   corrected address.
5. Confirm the login email now matches. If it does not, review the import's address
   problem and resolve the missing, invalid, shared, or already-used address.
6. Ask the member to request a fresh sign-in email and confirm that it arrives.

After import, run **Sync email audience** to update Loops. Existing email opt-outs
stay in force. Members missing from the roster or marked Deceased lose sign-in and
are globally unsubscribed from Loops when the sync runs, across every email list.
The contact and unsubscribe history are kept, and returning members are not
automatically resubscribed. The last enabled administrator retains the existing
sign-in safeguard and is flagged for review.

If access is urgent before a roster import can occur, an administrator may enter a
verified address while creating or re-enabling the account. The account still follows
roster eligibility; correct the National record and reconcile the email afterward.

## Disable or Re-enable Sign-in

### Disable

1. Open **People** and select the member.
2. In **Login Account**, select **Disable sign-in**.

This keeps the person's roster record, role history, permissions, and account. It records
**disabled by an administrator** as the reason. A later Active or Grace roster import
will not turn the account back on.

Use manual disabling only when access must remain off regardless of the current roster.
Ordinary membership changes need no manual action; the next roster import handles them.

### Re-enable

1. Open the disabled member's **Login Account** section.
2. Confirm or correct the **Login email**.
3. If the member is Active or Grace, select **Save email and enable sign-in**.

For Expired, Deceased, removed, or other ineligible roster states, the email can be saved
but sign-in stays off. The panel states the reason. If National later returns the member to
Active or Grace, sign-in returns automatically unless an administrator disabled it.

The application blocks disabling the last enabled administrator. Keep at least two
trusted administrators when practical so officer turnover or a lost email account does
not create an avoidable lockout.

## Make Someone a Post Officer

<!-- help:post-roles -->
You need **Manage app settings** to assign offices and change permissions.
First check that the person has an enabled **Login Account**.

Post roles are dated records. Keep their history instead of overwriting one officer with
another.

1. Open **People** and select the person.
2. Find **Post Roles**.
3. Under the existing roles, choose the new **Role**.
4. Enter the date the term **Starts on**.
5. Select **Assign role**.

To end a current role, select **End role** or enter the correct **Ended** date and select
**Save dates**. An assignment is active through its end date. A future start date does
not make the role current until that date arrives.

If the needed title is missing, go to **Menu → Administration → Post positions** and add or activate the
position before assigning it. Do not create a second spelling of an existing office.

## Membership Access Supplied by a Position

In the standard American Legion Post setup, current assignments as Commander, 1st Vice
Commander, and Adjutant are configured to provide full membership and renewal access.
The 1st Vice Commander handles membership. Do not create a separate "Membership Officer"
position for that responsibility. Assign the existing office under **People → person →
Post Roles**. No additional membership permission checkbox is needed. Other positions
begin with ordinary member directory access.

Under **Post Positions**, the **Full membership access** marker identifies a
title that grants this access. **Grant membership access** and **Remove membership
access** change the policy for everyone currently holding that position. Change this
only as a deliberate Post policy decision. This access begins and
ends with the dated assignment, but it still requires the person to have an enabled login
account before they can sign in and use it.

The standard setup also gives the current Commander agenda preparation and minutes
approval, and gives the current Adjutant agenda preparation, minutes drafting, and
attestation. The person's permissions panel labels these as supplied by the current Post
role. They end automatically with the dated assignment and are not copied into permanent
manual permissions. Other standard positions receive no application capability merely
for being an officer.

## Grant Application Permissions

A Post role describes what the person does for the Post. Application permissions control
what the person can do in LegionPostTools. Grant only what the person actually needs.

1. Make sure the person has a login account.
2. Open the person's page and find **Login Account → Permissions**.
3. Under **Additional manual permissions**, select only the needed permissions.
4. Select **Save permissions**.

Ending an office removes its automatic duties after the end date. It does not
remove a separate manual grant. Review the checkboxes when officers change.
For a volunteer caller, use a drive assignment instead.
<!-- /help -->

Keep these differences in mind when assigning permissions.

- **Manage app settings** makes the person an application administrator who can manage
  accounts, roles, settings, and most operational areas. Reserve it for trusted people
  who actually administer the application.
- **Manage people and accounts** grants full membership access without making the person a technical
  administrator.
- Meeting and records permissions should match the person's real duties.
- **Use the Buddy Checks iPhone pilot** enables mobile sign-in and the phone-related
  Mobile sessions, general-member attendance and reviewed-address controls. The
  pilot is initially granted only to Andre. Other members, officers and application
  administrators do not receive it automatically. Evidence controls additionally
  require current full membership access.
- **Copy permitted Buddy Check contacts to personal Contacts** is a separate grant
  for personal copies. It adds no membership access and does not export a hidden
  assignment-only person's address. Removing either mobile grant takes effect on
  the next request; the existing website permissions remain intact.
- Approval, attestation, and acceptance permissions are personal official-record powers.
  Administrator status does not supply them automatically. A configured current Commander
  or Adjutant assignment may supply the corresponding personal act.
- Permissions marked **Current Post role** are automatic. End or correct the dated role
  assignment instead of adding or removing a duplicate manual permission. The app does
  not retain a duplicate manual grant for a duty the person's current office already
  supplies; add a manual exception after the office ends only if the separate duty
  should continue.

Ending an officer assignment removes access supplied by that office, but a separate
manual grant or another current role can still grant membership access. Similarly,
removing a manual grant does not revoke access supplied by a current office.

At least one enabled person must retain **Manage app settings**. The application prevents
an administrator from removing or disabling the last such account.

## Email Audiences and Minutes Recipients

The three private Loops lists have separate purposes:

| List | How to maintain it |
| --- | --- |
| **Post members** | After reviewing a National roster import, choose **Sync email audience**. Current members keep their opt-outs and independent lists. Departed and Deceased members are globally unsubscribed from all Loops mail. Use Post members for general campaigns. |
| **Minutes recipients** | Maintain office entries under **Officer tools → Minutes distribution** and explicitly enroll their addresses. The same entries receive PEC and monthly minutes. |
| **Post officers** | Reserved for future use. Assigning a Post role or importing/syncing a roster does not populate it. |

Importing a roster does not automatically run the Loops sync. Running the sync preserves
minutes recipients, other lists and opt-outs; it does not send email. When preparing a
general campaign in Loops, choose **Post members**, including when duplicating an old
campaign. Do not select All audience, which also includes outside minutes contacts.

For minutes recipients, current Commander/Adjutant position authority or **Manage app
settings** is sufficient. Open **Minutes distribution**, expand **Add an office**, save
the person's name, office and email, then choose **Enroll address in Loops**. Confirm
**Enrolled**. Use **Pause** to stop an office's authorization, or **Edit office entry**
to change its details. A changed email needs explicit enrollment again and applies to
future meetings' initial mailings; it does not redirect a recorded correction chain.

Automatic minutes emails go only to designated, active website entries with an effective
Minutes recipients enrollment. Post members or Post officers membership alone never
triggers minutes delivery. Adding an address only in Loops does not designate it, and
adding an office entry does not create a website account or grant access.

Post 165 enabled this feature on October 19, 2026. Attestation sends a short cover note
and the existing minutes PDF; corrected text sends a new copy, while unchanged approval
does not. Separate offices may use separate addresses even when held by one person.
See [minutes distribution](MINUTES_EMAIL_DISTRIBUTION.md#manage-minutes-recipients) for
recipient replacement, delivery results and the dated live setup, and
[roster sync](LOOPS_ROSTER_SYNC.md) for eligibility and review problems.

Delivery settings are shown as saved information until you choose **Edit delivery settings**.
Use **Edit email wording** to change the subject and cover note; variable buttons insert the
Post name, short Post name, meeting name, full meeting title, meeting date or copy label.
The preview shows the Post letterhead, PDF attachment instruction and separate status block,
with attested, corrected and approved examples.
Greeting, signature and the minutes' status stay automatic. **Cancel** discards unsaved
changes. Saved wording applies to future attestations; already-recorded mailings keep their
saved wording. See [the editing guide](MINUTES_EMAIL_DISTRIBUTION.md#delivery-settings-and-email-wording).

## Membership Drive Volunteers and Paper Call Sheets

Membership managers assign volunteers under **Membership → Drives → drive → Assign
members to a caller**. Selecting an enabled **Caller**, an **Access through** date, and
the assigned members automatically gives that volunteer access only to their assigned
members. Do not grant **Manage people and accounts** or administration permissions for
ordinary drive work.

To print, open the drive, choose **Call sheets for**, and select **Open call sheets PDF**.
An officer can print and enter returned results for a volunteer who works entirely on
paper. The current named-caller workflow still requires an enabled website account and
also grants scoped website access; there is no separate paper-only caller option.

See the [membership workspace guide](MEMBERSHIP_WORKSPACE.md#give-a-volunteer-assigned-member-access)
for assignment, expiration, printing, and returned-paper steps. Drive management requires
membership access, while creating/enabling accounts requires an application administrator.

## Delegating Account Work to an Agent

The private API is intended to let a bot or agent perform ordinary administrator work for
the signed-in person, not merely report what the website contains. With that person's
current **Manage app settings** permission, the agent may inspect an exact person's account,
create or enable it, disable sign-in, or return a roster-managed account to automatic
roster control. The same last-administrator protection, roster eligibility rules, email
validation, and separation between account, Post role, and app permissions still apply.

Account disable, minutes approval, and minutes attestation actions appear under **Only
when asked** in the live `GET /api` handbook. A personal agent token is delegated access
and must be kept in secure credential storage. It never grants authority the person does
not currently hold; when the human explicitly requests an exact official act, the API
records the token, idempotency execution, record version, and content digest.

## Officer Turnover Checklist

When an office changes hands:

1. Confirm the successor has the correct National roster email.
2. Confirm the successor's automatically created login is enabled; resolve any email
   exception shown by the latest roster import.
3. Assign the successor's Post role with the correct start date.
4. End the former officer's role with the correct end date; do not erase it.
5. Review both people's application permissions separately.
6. Remove administrator or other explicit permissions that no longer match the former
   officer's duties.
7. Disable the former officer's login only if that person should no longer have ordinary
   member access. Ending an office does not normally mean deleting member access.
8. Confirm that another enabled administrator remains before changing an administrator's
   access.

## Troubleshooting

### The member sees “Check your email,” but nothing arrives

That message intentionally does not reveal whether an account exists. Check the member's
page for **No account**, disabled sign-in, the wrong login email, or a missing roster
email. Also ask the member to check Spam or Junk.

### The email is correct, but an old code does not work

The code must be entered in the same browser that requested it. A code or link works once
and expires after 15 minutes. Ask the member to request a new email and use only the new
message.

### The correct email is already in use

Each login email may belong to only one account. Do not work around the error with a fake
address. Identify the existing account and resolve whether the records represent the
same person or two people who share an address.

### The management controls are missing

The signed-in person needs **Manage app settings**. Commander, Adjutant, full roster access,
and **Manage people and accounts** do not by themselves provide account-management controls.

### A roster import did not change access

Open the member's **Login Account** section. It states whether an administrator disabled
the account, National status made the member ineligible, or the member was absent from
the newest roster. A deliberate administrator disable stays off; roster-disabled access
returns automatically with a later Active or Grace status.

After each roster import, review its sign-in access summary and any unsupported member
status warnings before considering the import complete.

## How to Explain the Passkey Message

After a member's first email sign-in, a box at the top of the page offers to set up a
passkey. Use this explanation:

> A passkey is not another password. There is no new word to create, type, or remember.
> Your phone, computer, browser, or password manager stores a safe sign-in key and asks
> for the same fingerprint, face, or device PIN you already use. It is optional, and
> email sign-in will keep working if you select Not now.

Most current phones and browsers have a built-in passkey manager. A member who already
uses 1Password may save the passkey there and use it across devices, but 1Password is a
paid optional choice—not a requirement. Advise members to create a passkey only on a
personal or trusted device.
