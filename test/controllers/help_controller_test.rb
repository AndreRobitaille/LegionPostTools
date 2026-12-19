require "test_helper"
require_relative "../support/membership_workspace_helpers"

class HelpControllerTest < ActionDispatch::IntegrationTest
  include MembershipWorkspaceHelpers

  setup { setup_membership_workspace }

  test "only sign-in instructions are public and code recovery keeps the original browser challenge" do
    get help_path, params: { id: "sign-in" }
    assert_redirected_to new_session_path
    HelpTopic::TOPICS.reject { |topic| topic.id == "sign-in" }.each do |topic|
      get help_topic_path(topic.id)
      assert_redirected_to new_session_path
    end
    get help_topic_path("membership-access", return_to: "https://elsewhere.invalid")
    follow_redirect!
    assert_select "a[href=?]", help_topic_path("sign-in")
    get help_topic_path("sign-in", from: "https://elsewhere.invalid", path: "ROLES.md")
    assert_response :success
    assert_select "a[href=?]", new_session_path
    assert_select "h1", text: "Sign in by email"
    assert_select ".help-instructions ol li", text: /Send my sign-in email/
    assert_select ".help-instructions", text: /15 minutes/
    assert_select ".help-instructions", text: /Spam or Junk/
    assert_select ".help-instructions", text: /Commander or Adjutant/
    assert_select ".help-instructions a, .app-menu-panel, a[href^='https:']", count: 0
    assert_no_match(/Post roles|Access through|#{@member.full_name}/i, response.body)

    perform_enqueued_jobs { post session_path, params: { email_address: @other.email_address } }
    code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b\d{4} \d{4}\b/]
    assert code
    follow_redirect!
    assert_select "a[href=?]", help_topic_path("sign-in", from: "code")
    get help_topic_path("sign-in", from: "code")
    assert_select "a[href=?]", code_session_path, text: "Return to your code"
    get code_session_path
    assert_difference("Session.count", 1) { post code_session_path, params: { code: } }
    assert_redirected_to help_topic_path("membership-access")
    follow_redirect!
    assert_select ".help-access", text: /no current Membership duties/
  end

  test "a saved link checks the signed-in caller's current assignment after signing in" do
    get help_topic_path("call-sheets")
    assert_redirected_to new_session_path
    @assignment.update!(revoked_at: Time.current)
    link = MagicLink.create_for!(@volunteer)
    post magic_link_session_path, params: { token: link.token }
    assert_redirected_to help_topic_path("call-sheets")
    follow_redirect!
    assert_redirected_to help_path
    follow_redirect!
    assert_select ".app-flash", text: /current access/
    assert_select "a[href=?]", help_topic_path("call-sheets"), count: 0
  end

  test "member sees a current explanation and a contact route but no manager or volunteer work" do
    sign_in_as(@other)
    get people_path
    assert_select "a[href=?]", help_topic_path("membership-access")
    assert_topics "membership-access", "sign-in"
    get help_topic_path("membership-access")
    assert_select ".help-access", text: /no current Membership duties/
    assert_select ".help-instructions", text: /1st Vice Commander/
    assert_select ".help-instructions", text: /Adjutant/
    assert_select ".help-instructions", text: /Ending a role does not remove a separate manual grant/
    assert_select ".help-instructions", text: /No separate .Membership Officer./
    assert_select ".help-workspace a[href=?]", post_contact_path
    assert_select ".help-workspace a[href^='/membership']", count: 0
    assert_denied "call-sheets"
    assert_denied "login-accounts"
    get help_topic_path("ROLES")
    assert_response :not_found
    get help_topic_path("UNKNOWN", guide: "DEPLOYMENT", id_override: "login-accounts")
    assert_response :not_found
  end

  test "volunteer call sheet help and the actual print action end on revocation, expiry and closure" do
    sign_in_as(@volunteer)
    assert_topics "membership-access", "call-sheets", "sign-in"
    get help_topic_path("membership-access")
    assert_select "a[href=?]", membership_follow_up_path
    get membership_drive_path(@drive, membership_year: @year)
    assert_select ".drive-help a[href=?]", help_topic_path("call-sheets")
    assert_select ".drive-help a", count: 1
    assert_select "input[value='Open call sheets PDF']"
    get help_topic_path("call-sheets")
    assert_select ".help-instructions", text: /Open call sheets PDF/
    assert_select ".help-workspace a[href=?]", membership_drives_path(membership_year: @year)
    assert_denied "paper-results"
    assert_denied "assign-callers"
    @assignment.update!(expires_on: Organization.current_local_date)
    get help_topic_path("call-sheets")
    assert_response :success
    travel 1.day do
      assert_denied "call-sheets"
      assert_topics "membership-access", "sign-in"
    end
    @drive.update!(closed_at: Time.current)
    assert_denied "call-sheets"
    @drive.update!(closed_at: nil)
    @assignment.update!(revoked_at: Time.current)
    assert_denied "call-sheets"
    get print_membership_drive_path(@drive, membership_year: @year)
    assert_response :forbidden
    assert_select "a[href=?]", help_topic_path("membership-access")
  end

  test "printing links follow the caller's permitted drive types and years without crossing into other work" do
    buddy = @organization.membership_drives.create!(title: "Friendly visits", purpose: "buddy_check", membership_year: @year - 1,
      starts_on: @drive.starts_on, ends_on: @drive.ends_on, created_by: @officer)
    assignment = buddy.assignments.create!(person: @unassigned, assigned_to: @volunteer, assigned_by: @officer, expires_on: buddy.ends_on)
    buddy_url = membership_drives_path(purpose: "buddy_check", membership_year: buddy.membership_year)
    membership_url = membership_drives_path(membership_year: @year)
    sign_in_as(@volunteer)
    get help_topic_path("call-sheets")
    assert_select ".help-workspace a[href=?]", membership_url
    assert_select ".help-workspace a[href=?]", buddy_url
    get buddy_url
    assert_response :success
    assert_select "a[href=?]", membership_drive_path(buddy, membership_year: buddy.membership_year)
    assert_select ".drive-help a", count: 1
    assert_select ".drive-help a[href=?]", help_topic_path("call-sheets")
    assert_no_match(/Fall renewal calls/, response.body)
    assignment.update!(revoked_at: Time.current)
    get help_topic_path("call-sheets")
    assert_select ".help-workspace a[href=?]", membership_url
    assert_select ".help-workspace a[href=?]", buddy_url, count: 0
    sign_in_as(@officer)
    get help_topic_path("call-sheets")
    assert_select ".help-workspace a[href=?]", membership_drives_path(purpose: "buddy_check")
    assert_select ".help-workspace a[href=?]", membership_drives_path
  end

  test "a membership lead sees assignment and transcription tasks until the last source of access ends" do
    sign_in_as(@officer)
    assert_topics "membership-access", "assign-callers", "call-sheets", "paper-results", "sign-in"
    get membership_drives_path(membership_year: @year)
    assert_select "a[href=?]", help_topic_path("membership-access")
    assert_select ".drive-help a", count: 3
    get membership_drive_path(@drive, membership_year: @year)
    assert_select ".drive-help a[href=?]", help_topic_path("paper-results")
    assert_select ".drive-help a[href=?]", help_topic_path("assign-callers")
    get help_topic_path("assign-callers")
    assert_select ".help-instructions", text: /Assign selected members/
    assert_select ".help-instructions", text: /Revoke assignment/
    assert_select ".help-instructions", text: /Close drive/
    assert_select ".help-instructions", text: /enabled website/
    assert_select ".help-instructions", text: /Access through/
    get help_topic_path("paper-results")
    assert_select ".help-instructions", text: /Paper reference/
    assert_select ".help-instructions", text: /Record contact/
    assert_select ".help-instructions", text: /no separate paper-only caller/
    assert_denied "post-roles"
    grant = @officer.permission_grants.create!(capability: "manage_people")
    @office.update!(ends_on: Organization.current_local_date - 1)
    get help_topic_path("assign-callers")
    assert_response :success
    grant.destroy!
    assert_denied "assign-callers"
  end

  test "administrators can follow each directory topic without exposing raw policy, identities or unsupported links" do
    grant = @other.permission_grants.create!(capability: "manage_settings")
    sign_in_as(@other)
    get person_path(@member)
    assert_select "a[href=?]", help_topic_path("login-accounts")
    assert_select "a[href=?]", help_topic_path("post-roles")
    get admin_position_titles_path
    assert_select "a[href=?]", help_topic_path("post-roles")
    assert_topics(*HelpTopic::TOPICS.map(&:id))
    HelpTopic::TOPICS.each do |topic|
      get help_topic_path(topic.id)
      assert_response :success
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_select "meta[name=turbo-cache-control][content=no-cache]"
      assert_select "h1", text: topic.title
      assert_select ".help-instructions strong", minimum: 1
      assert_select ".help-instructions a, .help-instructions img, .help-instructions script", count: 0
      instructions = css_select(".help-instructions").first.text
      assert_no_match(/<!--|manage_settings|\.md\b|#{@member.full_name}|#{@other.email_address}|\*\*/, instructions)
      css_select(".help-workspace a").map { |a| a["href"] }.uniq.each do |href|
        assert_match(%r{\A/[^/]}, href)
        get href
        assert_response :success, "Bad help destination #{href} in #{topic.id}"
      end
    end
    get help_topic_path("post-roles")
    assert_select ".help-instructions", text: /Save permissions/
    assert_select ".help-instructions", text: /Post Positions/
    assert_select "a[href=?]", admin_position_titles_path
    grant.destroy!
    assert_denied "post-roles"
  end

  test "a changed guide reaches the page, with only its marked instructions and no active markup" do
    Dir.mktmpdir do |dir|
      guide = Pathname(dir).join("MEMBER_SIGN_IN_GUIDE.md")
      source = "Private introduction\n<!-- help:sign-in -->\n**Revised instructions**\n\n[Link](https://example.com) <img src=x> <em style='color:red'>safe</em>\n<!-- /help -->\nPrivate appendix"
      guide.write(source)
      with_stubbed_class_method(HelpTopic, :guide_directory, -> { Pathname(dir) }) do
        get help_topic_path("sign-in")
        assert_select ".help-instructions strong", text: "Revised instructions"
        assert_select ".help-instructions em", text: "safe"
        assert_select ".help-instructions [style], .help-instructions img, .help-instructions a", count: 0
        assert_no_match(/Private introduction|Private appendix/, response.body)
        guide.write(source.sub("Revised instructions", "New instructions"))
        get help_topic_path("sign-in")
        assert_select ".help-instructions strong", text: "New instructions"
        [ "", source + "\n" + source, source.sub("<!-- /help -->", ""), source.sub("**Revised", "<!-- help:unknown -->\n**Revised") ].each do |bad|
          guide.write(bad)
          assert_raises(ArgumentError) { HelpTopic.find("sign-in").markdown }
        end
      end
    end
  end

  private

  def assert_topics(*ids)
    get help_path
    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select ".app-menu-actions a[href=?][aria-current='page']", help_path, text: "Help"
    assert_equal ids.map { |id| help_topic_path(id) }, css_select(".help-workspace a").map { |a| a["href"] }
  end

  def assert_denied(id)
    get help_topic_path(id)
    assert_redirected_to help_path
    assert_match(/current access/, flash[:alert])
    follow_redirect!
    assert_select "a[href=?]", help_topic_path(id), count: 0
  end
end
