module HelpHelper
  # Buddy Check and membership drives have separate lists. A caller's default
  # membership year may not be the year of the assignment they want to print.
  def call_sheet_destinations
    if full_membership_access?
      return [ [ "Membership drives", membership_drives_path ], [ "Buddy Check drives", membership_drives_path(purpose: "buddy_check") ] ]
    end

    access = MembershipAccess.new(user: current_user, organization: Organization.first!)
    assignments = access.assignments.where(person_id: access.people.select(:id))
    lists = assignments.distinct.pluck("membership_drives.purpose", "membership_drives.membership_year")
    filters = lists.map { |purpose, year| [ purpose == "buddy_check" ? purpose : nil, year ] }.uniq
    filters.sort_by { |purpose, year| [ purpose.to_s, -year ] }.map do |purpose, year|
      label = purpose ? "Buddy Check drives" : "Membership drives"
      [ "#{label} · #{year}", membership_drives_path(membership_year: year, purpose:) ]
    end
  end

  def help_instructions(topic)
    require "kramdown"
    html = Kramdown::Document.new(topic.markdown, auto_ids: false, syntax_highlighter: nil).to_html
    sanitize(html, tags: %w[p strong em h2 h3 ol ul li blockquote], attributes: [])
  end
end
