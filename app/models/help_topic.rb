# The URL identifies a task. Only this fixed catalog can select a file or audience.
class HelpTopic < Data.define(:id, :title, :summary, :group, :guide, :audience)
  TOPICS = [
    new("membership-access", "Who can use Membership?", "Find the right menu and check what your current role allows.",
      "Membership", "MEMBERSHIP_WORKSPACE", :member),
    new("assign-callers", "Assign volunteers to a drive", "Choose a caller, assign members and set the last day of access.",
      "Membership", "MEMBERSHIP_WORKSPACE", :manager),
    new("call-sheets", "Print call sheets", "Open the PDF and check why a member might be missing.",
      "Membership", "MEMBERSHIP_WORKSPACE", :caller),
    new("paper-results", "Enter returned call sheets", "Record a paper result and keep the caller and date correct.",
      "Membership", "MEMBERSHIP_WORKSPACE", :manager),
    new("login-accounts", "Check a member’s login", "Find a disabled or missing account and check the roster email.",
      "Accounts and offices", "USER_MANAGEMENT_GUIDE", :administrator),
    new("post-roles", "Assign Post roles and permissions", "Record a term, end an office and review separate permissions.",
      "Accounts and offices", "USER_MANAGEMENT_GUIDE", :administrator),
    new("sign-in", "Sign in by email", "Use a link or code and get help if the email does not arrive.",
      "Signing in", "MEMBER_SIGN_IN_GUIDE", :public)
  ].freeze

  def self.find(id)
    TOPICS.find { |topic| topic.id == id }
  end

  def self.guide_directory
    Rails.root.join("docs")
  end

  def available_to?(user)
    return true if audience == :public
    return false unless user && user.disabled_at.nil?

    case audience
    when :member then true
    when :caller then user.membership_workspace_access?
    when :manager then user.full_membership_access?
    when :administrator then user.can?("manage_settings")
    else false
    end
  end

  # A missing, repeated or nested marker must never include the rest of a guide.
  def markdown
    lines = self.class.guide_directory.join("#{guide}.md").readlines(chomp: true)
    marker = "<!-- help:#{id} -->"
    raise ArgumentError, "Expected one Help section for #{id}" unless lines.count(marker) == 1

    start = lines.index(marker) + 1
    excerpt = lines.drop(start).take_while { |line| !line.include?("<!--") }
    ending = lines[start + excerpt.length]
    raise ArgumentError, "Invalid Help section for #{id}" unless ending == "<!-- /help -->" && excerpt.any?(&:present?)

    excerpt.join("\n")
  end
end
