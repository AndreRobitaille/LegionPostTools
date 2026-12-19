require "application_system_test_case"
require_relative "../support/membership_workspace_helpers"

class HelpSystemTest < ApplicationSystemTestCase
  include MembershipWorkspaceHelpers

  setup { setup_membership_workspace }
  teardown { page.current_window.resize_to(1400, 1400) }

  test "sign-in help is reachable before signing in at phone and desktop widths" do
    visit new_session_path
    assert_link "Need help signing in?"
    capture_system_screenshot("entry-with-help")
    page.current_window.resize_to(390, 900)
    capture_system_screenshot("entry-with-help-phone")
    find_link("Need help signing in?").send_keys(:enter)
    assert_selector "h1", text: "Sign in by email"
    assert_text "8-digit sign-in code"
    check_readable
    capture_system_screenshot("sign-in-help-phone")
    click_link "Back to sign in"
    assert_current_path new_session_path
    visit code_session_path
    click_link "Get help with your code"
    click_link "Return to your code"
    assert_field "8-digit sign-in code"
    page.current_window.resize_to(1400, 1400)
    click_link "Get help with your code"
    assert_selector "h1", text: "Sign in by email"
    check_readable
    capture_system_screenshot("sign-in-help")
  end

  test "keyboard navigation opens a guide and returns a drive manager to the task" do
    @officer.permission_grants.create!(capability: "manage_settings")
    system_sign_in(@officer)
    find(".app-menu-btn").send_keys(:enter)
    assert_link "Help", exact: true
    page.send_keys(:arrow_up, :arrow_up)
    assert_selector ".app-menu-link:focus", text: "Help"
    page.send_keys(:enter)
    assert_selector "h1", text: "Help"
    assert_link "Assign Post roles and permissions"
    capture_system_screenshot("help-topics")
    find_link("Assign volunteers to a drive").send_keys(:enter)
    assert_selector "h1", text: "Assign volunteers to a drive"
    assert_text "Assign selected members"
    check_readable
    capture_system_screenshot("help-assign")
    click_link "Open drives"
    assert_button "Show drives"
    click_link @drive.title
    assert_button "Open call sheets PDF"
    click_link "How to enter returned call sheets"
    assert_text "Paper reference"
    page.current_window.resize_to(390, 900)
    check_readable
    capture_system_screenshot("help-paper-phone")
    click_link "All help topics"
    assert_selector "h1", text: "Help"
    assert_no_overflow
    capture_system_screenshot("help-topics-phone")
    click_link "Assign Post roles and permissions"
    assert_link "Post positions"
    check_readable
    click_link "Post positions"
    assert_selector "h1", text: "Post Positions"
    assert_link "Help with roles and permissions"
  end

  test "an assigned caller can find printing on a phone and loses that help when the assignment ends" do
    system_sign_in(@volunteer)
    page.current_window.resize_to(390, 900)
    click_button "Menu"
    click_link "Your assigned calls"
    click_link "Drives"
    click_link @drive.title
    assert_button "Open call sheets PDF"
    assert_no_link "How to assign volunteers"
    capture_system_screenshot("drive-help-phone")
    click_link "How to print call sheets"
    assert_selector "h1", text: "Print call sheets"
    assert_text "Open call sheets PDF"
    check_readable
    capture_system_screenshot("help-print-phone")
    page.current_window.resize_to(320, 880)
    check_readable
    @assignment.update!(revoked_at: Time.current)
    refresh
    assert_text "This task needs current access."
    assert_no_link "Print call sheets"
    assert_no_link "Open drives"
    click_link "Who can use Membership?"
    assert_text "There are no current Membership duties"
    assert_link "Contact the Post"
    check_readable
    capture_system_screenshot("help-access-narrow")
  end

  test "a Buddy Check caller can return from printing help without landing in renewal drives" do
    @drive.update!(title: "Friendly visits", purpose: "buddy_check")
    system_sign_in(@volunteer)
    page.current_window.resize_to(390, 900)
    click_button "Menu"
    click_link "Help", exact: true
    click_link "Print call sheets"
    assert_link "Buddy Check drives"
    assert_no_link "Membership drives"
    click_link "Buddy Check drives"
    assert_selector "h1", text: "Buddy Check drives"
    click_link @drive.title
    assert_button "Open call sheets PDF"
    click_link "How to print call sheets"
    assert_text "Buddy Check drives"
    assert_no_overflow
    click_link "Buddy Check drives"
    assert_link @drive.title
  end

  private

  def check_readable
    assert_selector ".help-instructions p"
    assert_no_overflow
    assert_operator page.evaluate_script("parseFloat(getComputedStyle(document.querySelector('.help-instructions p')).fontSize)"), :>=, 16
    assert page.evaluate_script("Array.from(document.querySelectorAll('.help-workspace a')).every(a => a.getBoundingClientRect().height >= 44)")
  end

  def assert_no_overflow
    assert_operator page.evaluate_script("document.documentElement.scrollWidth - window.innerWidth"), :<=, 0
  end
end
