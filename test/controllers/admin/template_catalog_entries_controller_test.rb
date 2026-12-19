require "test_helper"

class Admin::TemplateCatalogEntriesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @post = Organization.create!(name: "Harbor Post", unit_type: "american_legion_post", timezone: "America/Chicago")
    Installation.singleton.update!(setup_completed_at: Time.current)
    @body = @post.meeting_bodies.create!(name: "Membership", slug: "membership")
    @type = @post.meeting_types.create!(name: "Regular meeting", position: 1)
    @other = @post.meeting_types.create!(name: "Special meeting", position: 2)
    @section = @type.meeting_type_agenda_sections.create!(title: "Reports", position: 2)
    @officer = User.create!(person: Person.create!(first_name: "Avery", last_name: "Officer"), email_address: "officer@example.test")
    @grant = @officer.permission_grants.create!(capability: "manage_agendas")
    sign_in_as(@officer)
  end

  test "an active reusable item and independent section copy appear only on subsequent agendas" do
    first = @post.agenda_item_catalog_entries.create!(title: "Regular report", category: "reports", behavior_type: "report_slot", position: 4)
    MeetingTypeAgendaItem.create_from_catalog_entry!(first, position: 1, meeting_type: @type, agenda_section: @section)
    previous = agenda(1.day.from_now)
    form = open_form
    assert_select "select[name='agenda_item_catalog_entry[category]'] option[selected][value=reports]"
    assert_select "select[name='agenda_item_catalog_entry[behavior_type]'] option[selected][value=report_slot]"
    assert_select "input[name='agenda_item_catalog_entry[active]']", count: 0

    assert_difference [ "AgendaItemCatalogEntry.count", "MeetingTypeAgendaItem.count" ], 1 do
      post destination, params: form
    end
    item = @section.agenda_items.reload.last
    assert_redirected_to edit_admin_meeting_type_path(@type, anchor: "meeting_type_agenda_item_#{item.id}")
    follow_redirect!
    assert_select "#meeting_type_agenda_section_#{@section.id} .agenda-item-name", text: "Harbor report"
    entry = @post.agenda_item_catalog_entries.active.find_by!(title: "Harbor report")
    assert_equal 5, entry.position
    assert_nil entry.source_key
    assert_includes entry.body.to_plain_text, "Public wording"
    assert_equal entry, item.agenda_item_catalog_entry
    assert_equal 2, item.position
    assert_equal "Monthly updates", item.summary
    assert_not @other.meeting_type_agenda_items.exists?
    assert_not @type.default_agenda_section.agenda_items.exists?

    entry.update!(title: "Revised catalog title", body: "New wording")
    copy = agenda(1.month.from_now).dated_agenda_items.find_by!(meeting_type_agenda_item: item)
    assert_equal "Reports", copy.agenda_section.title
    assert_equal "Harbor report", copy.title
    assert_includes copy.body.to_plain_text, "Public wording"
    assert_includes copy.commander_notes.to_plain_text, "Officer cue"
    assert_not copy.show_wording_on_agenda?
    assert_predicate copy, :show_wording_in_minutes?
    assert_equal [ "Regular report" ], previous.reload.dated_agenda_items.pluck(:title)
  end

  test "invalid entries keep destination, choices, wording and token for correction" do
    form = open_form
    form[:agenda_item_catalog_entry][:title] = ""
    assert_no_difference [ "AgendaItemCatalogEntry.count", "MeetingTypeAgendaItem.count", "ActionText::RichText.count" ] do
      post destination, params: form
    end
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /Title can't be blank/
    assert_select ".picker-destination", text: /Regular meeting · Reports/
    assert_select "textarea", text: "Monthly updates"
    assert_equal form[:creation_token], css_select("input[name=creation_token]").sole["value"]
    assert_includes response.body, "Officer cue"
    assert_includes response.body, "Public wording"
    form[:agenda_item_catalog_entry][:title] = "Repaired"
    post destination, params: form
    assert_equal "Repaired", @section.agenda_items.sole.title
  end

  test "a failed template copy rolls back the saved catalog entry and rich text" do
    form = open_form
    failure = ->(*) { raise ActiveRecord::RecordInvalid.new(MeetingTypeAgendaItem.new) }
    with_stubbed_class_method(MeetingTypeAgendaItem, :create_from_catalog_entry!, failure) do
      assert_no_difference [ "AgendaItemCatalogEntry.count", "MeetingTypeAgendaItem.count", "ActionText::RichText.count" ] do
        post destination, params: form
      end
    end
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /try again/
    post destination, params: form
    assert_equal "Harbor report", @section.agenda_items.sole.title
  end

  test "a second delivery cannot duplicate or change the first save" do
    form = open_form
    post destination, params: form
    assert_response :redirect
    form[:agenda_item_catalog_entry][:title] = "Different on retry"
    assert_no_difference [ "AgendaItemCatalogEntry.count", "MeetingTypeAgendaItem.count" ] do
      post destination, params: form
    end
    assert_match(/already saved/, flash[:alert])
    assert_equal "Harbor report", @section.agenda_items.sole.title
  end

  test "form identity belongs to its user and legacy headings cannot enter through a forged request" do
    form = open_form
    assert_no_difference [ "AgendaItemCatalogEntry.count", "MeetingTypeAgendaItem.count" ] do
      post destination, params: form.merge(agenda_item_catalog_entry: "wrong shape")
      assert_response :bad_request
      post destination, params: form.deep_merge(agenda_item_catalog_entry: { behavior_type: "section_heading", category: "ceremony" })
      assert_response :unprocessable_entity
      assert_select "option[value=section_heading]", count: 0
      second = User.create!(person: Person.create!(first_name: "Lee", last_name: "Officer"), email_address: "second@example.test")
      second.permission_grants.create!(capability: "manage_agendas")
      sign_in_as(second)
      post destination, params: form
      assert_match(/Choose the section again/, flash[:alert])
    end
  end

  test "a different or removed destination and an invalid form cannot silently select another section" do
    form = open_form
    assert_no_difference [ "AgendaItemCatalogEntry.count", "MeetingTypeAgendaItem.count" ] do
      post destination(@type.default_agenda_section), params: form
      assert_response :redirect
      post destination(@other.default_agenda_section), params: form
      assert_redirected_to edit_admin_meeting_type_path(@type)
      post destination, params: form.merge(creation_token: "invalid")
      assert_response :redirect
      post destination, params: form.except(:creation_token)
      assert_response :redirect
      path = destination
      @section.destroy!
      post path, params: form
      assert_redirected_to edit_admin_meeting_type_path(@type)
      assert_match(/no longer available/, flash[:alert])
    end
  end

  test "the next request rechecks authority after a grant ends" do
    form = open_form
    @grant.destroy!
    assert_no_difference [ "AgendaItemCatalogEntry.count", "MeetingTypeAgendaItem.count" ] do
      post destination, params: form
      assert_redirected_to root_path
      get new_admin_meeting_type_agenda_section_catalog_entry_path(@type, @section)
      assert_redirected_to root_path
    end
  end

  private

  def agenda(time)
    create_dated_agenda_from_template!(organization: @post, meeting_body: @body, meeting_type: @type, starts_at: time)
  end

  def destination(section = @section)
    admin_meeting_type_agenda_section_catalog_entry_path(@type, section)
  end

  def open_form
    get new_admin_meeting_type_agenda_section_catalog_entry_path(@type, @section)
    assert_response :success
    assert_select "form[action=?]", destination
    token = css_select("input[name=creation_token]").sole["value"]
    { creation_token: token, agenda_item_catalog_entry: {
      title: "Harbor report", category: "reports", behavior_type: "report_slot", summary: "Monthly updates",
      body: "<p>Public wording</p>", commander_notes: "<p>Officer cue</p>", show_wording_on_agenda: "0",
      show_wording_in_minutes: "1", active: "0", position: 99, source_key: "untrusted"
    } }
  end
end
