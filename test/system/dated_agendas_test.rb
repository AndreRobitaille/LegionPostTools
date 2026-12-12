require "application_system_test_case"
require "base64"

# Browser-driven coverage for dated-agenda management and the member-facing
# published-agenda flow that request tests cannot exercise.
class DatedAgendasSystemTest < ApplicationSystemTestCase
  setup do
    @organization = Organization.create!(
      name: "Robert E. Burns Post 165",
      unit_type: "american_legion_post",
      locality: "Two Rivers, Wisconsin",
      mailing_address: "P.O. Box 11\nTwo Rivers, WI 54241",
      public_email: "wipost165@gmail.com",
      default_location_name: "Manitowoc Rifle and Pistol Club",
      default_location_address: "7227 Sandy Hill Lane\nTwo Rivers, WI 54241",
      timezone: "America/Chicago"
    )
    Installation.singleton.update!(setup_completed_at: Time.current)
    person = Person.create!(first_name: "Jane", last_name: "Doe")
    @user = User.create!(person: person, email_address: "jane@example.com", email_verified_at: Time.current)
    PermissionGrant.create!(user: @user, capability: "manage_agendas")

    @meeting_body = @organization.meeting_bodies.create!(name: "Membership", slug: "membership")
    @meeting_type = @organization.meeting_types.create!(name: "Membership Meeting", slug: "membership-meeting", position: 1, active: true)
    opening = @organization.agenda_item_catalog_entries.create!(title: "Opening Ceremony", slug: "opening-ceremony", category: "ceremony", behavior_type: "scripted_ceremony", position: 1, active: true, body: "Opening")
    report = @organization.agenda_item_catalog_entries.create!(title: "Commander Report", slug: "commander-report", category: "reports", behavior_type: "report_slot", position: 2, active: true, body: "Report")
    @meeting_type.meeting_type_agenda_items.create!(agenda_item_catalog_entry: opening, position: 1, title: "Opening Ceremony", active: true, body: "Opening")
    @meeting_type.meeting_type_agenda_items.create!(agenda_item_catalog_entry: report, position: 2, title: "Commander Report", active: true, body: "Report")
    @agenda = create_dated_agenda_from_template!(organization: @organization, meeting_body: @meeting_body, meeting_type: @meeting_type, starts_at: 1.week.from_now.change(hour: 19, min: 0))

    system_sign_in(@user)
  end

  test "drag-reordering agenda items auto-saves the new order" do
    visit edit_admin_dated_agenda_path(@agenda)

    items = @agenda.dated_agenda_items.ordered.to_a
    first = items.first
    last = items.last

    source = find(".agenda-item-row[data-reorder-id='#{first.id}'] .pos-handle")
    target = find(".agenda-item-row[data-reorder-id='#{last.id}']")
    source.drag_to(target, html5: true)

    assert_selector ".pos-status", text: /saved/i
    assert_not_equal first.id,
      @agenda.dated_agenda_items.ordered.first.id,
      "the first item should no longer be first after dragging it down"
  end

  test "officer adds a meeting-specific discussion topic at desktop and narrow widths" do
    section = @agenda.dated_agenda_sections.create!(title: "New Business", position: 2)
    visit edit_admin_dated_agenda_path(@agenda)
    assert page.evaluate_script("customElements.get('lexxy-editor') === undefined")

    within ".agenda-section", text: "New Business" do
      assert_text "Add a discussion topic for this meeting"
      click_link "Add discussion topic"
    end

    assert_selector "h1", text: "Add discussion topic"
    assert_selector ".picker-destination strong", text: @agenda.title
    assert_select "Agenda section", selected: "New Business"
    assert_not page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth")
    capture_system_screenshot("agenda-discussion-desktop")

    fill_in "Topic title", with: "Consider a community breakfast"
    find("lexxy-editor[name='dated_agenda_item[body]'] [contenteditable='true']").send_keys("Discuss interest and possible dates.")
    find("lexxy-editor[name='dated_agenda_item[commander_notes]'] [contenteditable='true']").send_keys("Invite ideas before asking for a motion.")

    page.current_window.resize_to(390, 844)
    assert_not page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth")
    capture_system_screenshot("agenda-discussion-mobile")
    find("input[name='dated_agenda_item[title]']").click
    find("input[name='dated_agenda_item[title]']").send_keys(:tab)
    assert page.evaluate_script("document.activeElement.closest('lexxy-editor') !== null"), "keyboard navigation should reach the details editor"
    page.current_window.resize_to(390, 2400)
    capture_system_screenshot("agenda-discussion-mobile-notes")
    page.current_window.resize_to(390, 844)

    assert_no_difference [ "AgendaItemCatalogEntry.count", "Endeavor.count" ] do
      click_button "Add discussion topic"
      assert_current_path edit_admin_dated_agenda_path(@agenda)
      assert_text "Discussion topic added."
    end

    item = section.agenda_items.find_by!(title: "Consider a community breakfast")
    assert_equal "Discuss interest and possible dates.", item.body.to_plain_text
    assert_equal "Invite ideas before asking for a motion.", item.commander_notes.to_plain_text
    assert_nil item.endeavor_id
    assert_nil item.agenda_item_catalog_entry_id
    assert_nil item.meeting_type_agenda_item_id
    assert_equal 1, item.position
    assert_not page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth")
    page.current_window.resize_to(390, 2400)
    capture_system_screenshot("agenda-discussion-mobile-section")
    page.current_window.resize_to(390, 844)

    @agenda.approve!(@user)
    @agenda.publish!(@user)
    visit dated_agenda_path(@agenda)
    assert_selector ".agenda-item-title", text: "Consider a community breakfast"
    assert_text "Discuss interest and possible dates."
    assert_no_text "Invite ideas before asking for a motion."

    minutes = travel_to(@agenda.starts_at + 1.day) do
      MeetingMinutes.create_from_meeting!(meeting: @agenda.meeting)
    end
    minutes_item = minutes.items.find_by!(source_dated_agenda_item: item)
    assert_equal item.title, minutes_item.title
    assert_includes minutes_item.agenda_body.to_plain_text, "Discuss interest and possible dates."
    assert minutes_item.body.blank?, "planned discussion is not a record of what happened"
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  test "a failed editor download leaves the menu usable and cannot submit a partial edit" do
    item = @agenda.dated_agenda_items.find_by!(title: "Commander Report")
    chrome = page.driver.browser
    chrome.execute_cdp("Network.enable")
    chrome.execute_cdp("Network.setCacheDisabled", cacheDisabled: true)
    chrome.execute_cdp("Network.setBlockedURLs", urls: [ "*/assets/lexxy-*.js" ])
    visit edit_admin_dated_agenda_agenda_item_path(@agenda, item)

    assert_text "The editor couldn’t load. Copy any changes, then reload this page."
    click_button "Menu"
    assert_selector "#app-menu-panel"
    click_button "Menu"
    fill_in "Title", with: "Unreviewed title"
    assert_button "Save changes", disabled: true
    find_field("Title").send_keys(:enter)
    assert_field "Title", with: "Unreviewed title"
    assert_equal "Commander Report", item.reload.title

    # A text-only editor doesn't need the separate upload library to recover.
    chrome.execute_cdp("Network.setBlockedURLs", urls: [ "*/assets/activestorage*.js" ])
    page.refresh
    assert_selector "lexxy-editor [contenteditable=true]", text: "Report"
    assert_no_text "The editor couldn’t load."
    assert_field "Title", with: "Commander Report"
    assert_button "Save changes", disabled: false
    click_button "Menu"
    assert_link "Meetings"
  ensure
    chrome&.execute_cdp("Network.setBlockedURLs", urls: [])
    chrome&.execute_cdp("Network.setCacheDisabled", cacheDisabled: false)
  end

  test "approved agenda hides drag handles and item edit controls" do
    @agenda.approve!(@user)
    visit edit_admin_dated_agenda_path(@agenda)

    assert_selector ".da-lifecycle .st.st--approved"
    assert_selector ".agenda-meeting-snapshot", text: /Change meeting details/
    assert_no_selector ".pos-handle"
    assert_no_selector "button.row-del"
  end

  test "dated agenda item list and edit page share the removal modal" do
    item = @agenda.dated_agenda_items.find_by!(title: "Commander Report")
    visit edit_admin_dated_agenda_path(@agenda)

    within ".agenda-item-row[data-reorder-id='#{item.id}']" do
      find("button.row-del[aria-label='Remove #{item.title}']").click
      assert_selector "dialog.confirm-dialog[open]"
      assert_selector ".confirm-record-title", text: item.title
      assert_selector ".confirm-dialog-note", text: /catalog and meeting template will not be changed/i
      find("dialog.confirm-dialog").send_keys(:escape)
      click_link "Edit"
    end

    within ".da-danger-zone" do
      click_button "Remove agenda item"
      assert_selector "dialog.confirm-dialog[open]"
      within "dialog.confirm-dialog" do
        click_button "Remove agenda item"
      end
    end

    assert_current_path edit_admin_dated_agenda_path(@agenda)
    assert_text "Agenda item removed."
    assert_not DatedAgendaItem.exists?(item.id)
  end

  test "meeting list opens the stable meeting workspace" do
    visit admin_meetings_path

    row = find(".admin-meeting-row", text: @agenda.title)
    assert_includes row.text, "Continue agenda"
    row.click

    assert_current_path admin_meeting_path(@agenda.meeting)
    assert_selector ".meeting-agenda-workflow", text: /Draft agenda.*Continue preparing agenda/m
    assert_no_button "Delete meeting"
  end

  test "Commander reviews document controls and the responsive private notes copy" do
    commander_title = @organization.position_titles.create!(name: "Commander", display_order: 1, required_by_default: true, active: true)
    commander_title.position_capability_grants.create!(capability: "manage_agendas")
    commander_title.position_capability_grants.create!(capability: "approve_minutes")
    commander_title.position_assignments.create!(person: @user.person, starts_on: Organization.current_local_date)
    item = @agenda.dated_agenda_items.find_by!(title: "Opening Ceremony")
    item.update!(
      behavior_type: "roll_call",
      body: "Wording withheld from members",
      show_wording_on_agenda: false,
      show_wording_in_minutes: false,
      commander_notes: "Give three raps, then call the officers."
    )

    visit edit_admin_dated_agenda_agenda_item_path(@agenda, item)

    assert_selector "fieldset.agenda-document-fields legend", text: /Member agenda and minutes/i
    assert_selector "input[name='dated_agenda_item[show_wording_on_agenda]']"
    assert_selector "input[name='dated_agenda_item[show_wording_in_minutes]']"
    assert_selector "fieldset.agenda-document-fields--commander", text: /Commander & Adjutant only/i
    assert_selector "lexxy-editor[name='dated_agenda_item[commander_notes]']"

    visit edit_admin_dated_agenda_path(@agenda)

    assert_link "Open member agenda PDF", href: print_admin_dated_agenda_path(@agenda)
    assert_link "Cmdr Notes PDF", href: commander_admin_dated_agenda_path(@agenda)
    assert_selector ".agenda-item-flag", text: "Agenda wording hidden"
    assert_selector ".agenda-item-flag", text: "Minutes wording hidden"
    assert_selector ".agenda-item-flag--commander", text: "Commander script"
    assert_link "Edit officer list"
    assert_button "Reload assigned officers"

    page.current_window.resize_to(390, 844)

    assert_not page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth")
    result = fetch_pdf(commander_admin_dated_agenda_path(@agenda))
    assert_equal 200, result.fetch("status")
    assert_equal "application/pdf", result.fetch("contentType")
    assert_match(/commander-adjutant-notes\.pdf/, result.fetch("disposition"))
    pdf_data = Base64.strict_decode64(result.fetch("data"))
    assert pdf_data.start_with?("%PDF"), "private notes action should return a PDF document"
    File.binwrite(ENV.fetch("OFFICER_AGENDA_PDF_CAPTURE"), pdf_data) if ENV["OFFICER_AGENDA_PDF_CAPTURE"].present?
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  test "officer reconstructs a historical meeting's officer list without changing Post roles" do
    commander_title = @organization.position_titles.create!(name: "Commander", display_order: 1, required_by_default: true, active: true)
    commander_title.position_capability_grants.create!(capability: "manage_agendas")
    commander_title.position_capability_grants.create!(capability: "approve_minutes")
    commander_title.position_assignments.create!(person: @user.person, starts_on: Organization.current_local_date)
    historical_commander = Person.create!(first_name: "July", last_name: "Commander")
    item = @agenda.dated_agenda_items.find_by!(title: "Opening Ceremony")
    item.update!(behavior_type: "roll_call")

    visit edit_admin_dated_agenda_path(@agenda)

    within ".agenda-item-row[data-reorder-id='#{item.id}']" do
      click_link "Edit officer list"
    end

    assert_selector "h1", text: "Officer list for this meeting"
    assert_text "This list belongs only to this dated agenda."
    assert_not page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth")

    entry = item.roll_call_entries.find_by!(position_title: commander_title)
    select "July Commander", from: "roll-call-entry-#{entry.id}"

    page.current_window.resize_to(390, 844)
    assert_selector ".roll-call-editor-mobile-label", text: /office/i
    assert_not page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth")

    click_button "Save officer list"

    assert_current_path edit_admin_dated_agenda_path(@agenda)
    assert_text "Officer list saved for this meeting."
    assert_equal historical_commander, item.roll_call_entries.reload.find_by!(position_title: commander_title).person
    assert_empty historical_commander.position_assignments

    result = fetch_pdf(commander_admin_dated_agenda_path(@agenda))
    assert_equal "application/pdf", result.fetch("contentType")
    assert Base64.strict_decode64(result.fetch("data")).start_with?("%PDF")
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  test "officer reviews the delete warning and deletes a published agenda" do
    @agenda.approve!(@user)
    @agenda.publish!(@user)
    meeting = @agenda.meeting
    visit edit_admin_dated_agenda_path(@agenda)

    click_button "Delete dated agenda"

    assert_selector "dialog.confirm-dialog[open]"
    assert_selector ".confirm-record-title", text: @agenda.title
    assert_selector ".confirm-dialog-alert", text: /immediately lose access/
    assert_equal "Cancel", page.evaluate_script("document.activeElement.textContent.trim()")

    find("body").send_keys(:escape)
    assert_no_selector "dialog.confirm-dialog[open]"
    assert_equal "Delete dated agenda", page.evaluate_script("document.activeElement.textContent.trim()")

    click_button "Delete dated agenda"
    within "dialog.confirm-dialog" do
      click_button "Delete dated agenda"
    end

    assert_current_path admin_meeting_path(meeting)
    assert_text "Dated agenda deleted. The meeting remains in the record."
    assert_not DatedAgenda.exists?(@agenda.id)
    assert Meeting.exists?(meeting.id)
  end

  test "member navigates from meetings to a published agenda at desktop and phone widths" do
    business_section = @agenda.dated_agenda_sections.create!(title: "Post Business", position: 2)
    @agenda.dated_agenda_items.create!(
      agenda_section: business_section,
      position: 1,
      title: "Community service report",
      summary: "Review this month's service work.",
      behavior_type: "report_slot",
      active: true,
      body: "<ul><li>Completed service work</li><li>Upcoming service work</li></ul>"
    )
    @agenda.dated_agenda_items.create!(
      agenda_section: business_section,
      position: 2,
      title: "Builder Guidance",
      summary: "Screen-only drafting summary.",
      behavior_type: "business_item",
      active: true
    )
    @agenda.approve!(@user)
    @agenda.publish!(@user)

    page.current_window.resize_to(1400, 1400)
    visit root_path
    click_link "Meetings"

    assert_current_path meetings_path
    assert_selector "a.nav-tab--active[aria-current='page']", text: /Meetings/i
    assert_no_selector ".nav-tab", text: "Records"
    assert_selector ".member-meeting-card--featured", text: @agenda.meeting.meeting_type.name
    within ".member-meeting-card--featured" do
      click_link "View agenda"
    end

    assert_current_path dated_agenda_path(@agenda)
    assert_selector ".agenda-masthead h1", text: "Membership Meeting — Agenda"
    assert_selector "img.agenda-emblem[alt='']", visible: :all
    assert_selector ".agenda-meeting-when time", count: 2
    assert_selector ".agenda-meeting-location", text: /Manitowoc Rifle and Pistol Club.*7227 Sandy Hill Lane/im
    assert_selector ".agenda-chapter-number", count: 2
    assert_selector "ol.agenda-chapter-items > li.agenda-item", minimum: 1
    assert_selector ".agenda-item-title", text: "Community service report"
    assert_selector ".agenda-item-body ul li", text: "Completed service work"
    assert_selector ".agenda-item-summary", text: "Screen-only drafting summary."
    assert_equal "disc", page.evaluate_script("getComputedStyle(document.querySelector('.agenda-item-body ul')).listStyleType")
    assert_link "Open agenda PDF", href: print_dated_agenda_path(@agenda)
    assert_not page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth")

    page.current_window.resize_to(390, 844)

    assert_selector ".agenda-masthead h1", text: "Membership Meeting — Agenda"
    assert_selector ".agenda-chapter-number", count: 2
    assert_not page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth")

    result = fetch_pdf(print_dated_agenda_path(@agenda))
    assert_equal 200, result.fetch("status")
    assert_equal "application/pdf", result.fetch("contentType")
    assert_match(/agenda\.pdf/, result.fetch("disposition"))
    pdf_data = Base64.strict_decode64(result.fetch("data"))
    assert pdf_data.start_with?("%PDF"), "agenda action should return a PDF document"
    File.binwrite(ENV.fetch("AGENDA_PDF_CAPTURE"), pdf_data) if ENV["AGENDA_PDF_CAPTURE"].present?
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  private

  def fetch_pdf(path)
    previous_port = ENV["PDF_RENDER_PORT"]
    ENV["PDF_RENDER_PORT"] = URI.parse(page.current_url).port.to_s

    evaluate_pdf_async_script(<<~JAVASCRIPT, path)
      const path = arguments[0];
      const done = arguments[arguments.length - 1];

      fetch(path, { credentials: "same-origin" })
        .then(async (response) => {
          const blob = await response.blob();
          const reader = new FileReader();
          reader.onloadend = () => done({
            status: response.status,
            contentType: response.headers.get("content-type"),
            disposition: response.headers.get("content-disposition"),
            data: reader.result.split(",", 2)[1]
          });
          reader.readAsDataURL(blob);
        })
        .catch((error) => done({ error: error.message }));
    JAVASCRIPT
  ensure
    ENV["PDF_RENDER_PORT"] = previous_port
  end
end
