require "application_system_test_case"
require_relative "../support/history_submission_support"

class HistorySubmissionsSystemTest < ApplicationSystemTestCase
  include HistorySubmissionSupport

  setup do
    setup_history
    ActionMailer::Base.deliveries.clear
    @record = receive_history("photos")
  end

  teardown do
    page.driver.browser.manage.window.resize_to(1400, 1400)
    teardown_history
  end

  test "the Commander signs in, assigns a review, receives a private reply and tracks the manual publication" do
    system_sign_in(@commander)
    assert_text "1 open History submission"
    capture_system_screenshot("history-sign-in")
    visit officer_tools_path
    click_link "History submissions", match: :prefer_exact
    assert_selector "h1", text: "History submissions"
    assert_text @record.reference
    capture_system_screenshot("history-open")
    click_link @record.reference
    assert_text "Band rehearsing before the concert"
    assert_no_text @record.full_name
    capture_system_screenshot("history-review")
    select @reviewer.person.full_name, from: "Assigned reviewer"
    click_button "Update reviewer"
    assert_text "Reviewer updated."
    assert_equal @reviewer, @record.reload.assigned_to
    fill_in "Private note for reviewers", with: "Check the spelling against the program."
    click_button "Save private note"
    assert_text "Private note saved."
    resize_phone
    click_link "Review actions"
    find("summary", text: "Ask for clarification").click
    fill_in "Question for the contributor", with: "Which month was the concert?"
    check_width
    capture_system_screenshot("history-question-phone")
    click_button "Send question link"
    assert_text "Waiting for a reply"
    assert_equal "waiting", @record.reload.status
    @record.current_question.deliveries.sole.deliver!
    email = ActionMailer::Base.deliveries.last
    private_link = email.body.decoded.lines.map(&:strip).find { |line| line.include?("/history/reply#") }
    assert private_link.present?

    Capybara.reset_sessions!
    visit URI(private_link).request_uri + "#" + URI(private_link).fragment
    assert_text "Which month was the concert?"
    assert_no_text "Check the spelling"
    assert_no_text @record.full_name
    assert_no_selector ".app-menu-btn"
    assert_nil URI(page.current_url).fragment
    assert_nil URI(page.current_url).query
    check_width
    capture_system_screenshot("history-reply-phone")
    fill_in "Your reply", with: "June. The event is in my diary."
    click_button "Send my reply"
    assert_text "Thank you for your reply"
    assert_equal "pending", @record.reload.status
    visit URI(private_link).request_uri + "#" + URI(private_link).fragment
    assert_text "This link is no longer available"

    system_sign_in(@reviewer)
    click_link "Review History submissions"
    assert_text @record.reference
    check_width
    capture_system_screenshot("history-open-phone")
    click_link @record.reference
    assert_text "June. The event is in my diary."
    assert_text "Check the spelling"
    check_width
    capture_system_screenshot("history-review-phone")
    find("summary", text: "Private contact information").click
    assert_text @record.full_name
    click_button "Accept for handoff"
    assert_text "Ready for website editor"
    assert_empty WebsitePublication.all
    fill_in "Published History link", with: "https://harbor.example.test/history/explore#see-band"
    click_button "Record publication"
    assert_text "Publication recorded."
    assert_link "View published item", href: "https://harbor.example.test/history/explore#see-band"
    assert_empty WebsitePublication.all
    assert_equal "published", @record.reload.status
    check_width
    visit root_path
    assert_no_selector ".history-notice"
  end

  private

  def resize_phone
    page.driver.browser.manage.window.resize_to(390, 844)
  end

  def check_width
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
  end
end
