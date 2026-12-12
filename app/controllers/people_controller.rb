class PeopleController < ApplicationController
  before_action :require_authentication

  def index
    @can_manage = current_user.can?("manage_settings")
    scope = people_visible_to_current_user.left_outer_joins(:user).includes(:user, position_assignments: :position_title)

    if params[:q].present?
      scope = apply_search(scope)
    end

    if full_membership_access?
      scope = apply_membership_filters(scope)
      @filter_options = build_filter_options
    end

    scope = apply_sort(scope)

    people = scope.limit(500).to_a
    today = Organization.current_local_date
    @office_by_person_id = people.to_h { |person| [ person.id, person.active_role_labels(today).first ] }
    @officers, @members = people.partition { |person| @office_by_person_id[person.id].present? }
  end

  def show
    @person = people_visible_to_current_user.includes(:user, position_assignments: :position_title).find(params[:id])
    @user = @person.user
    @can_manage = current_user.can?("manage_settings")

    if @can_manage
      @position_titles = PositionTitle.where(organization: Organization.first, active: true).order(:display_order, :name)
      @position_capability_sources = @user&.position_capability_sources || {}
    end
  end

  private

  MEMBERSHIP_SORT_OPTIONS = {
    "name" => [ :last_name, :first_name ],
    "member_id" => [ :member_number ],
    "paid_through" => [ Arel.sql("roster_paid_through_year DESC NULLS LAST"), :last_name ],
    "status" => [ Arel.sql("CASE WHEN roster_removed_at IS NOT NULL THEN 'Removed from roster' ELSE roster_member_status END"), :last_name ],
    "branch" => [ :roster_branch, :last_name ]
  }.freeze

  MEMBER_SORT_OPTIONS = MEMBERSHIP_SORT_OPTIONS.slice("name", "branch").freeze

  def apply_search(scope)
    search_columns = [ "first_name ILIKE :q", "last_name ILIKE :q", "roster_name ILIKE :q" ]
    search_columns << "member_number ILIKE :q" if full_membership_access?

    scope.where(search_columns.join(" OR "), q: "%#{params[:q]}%")
  end

  def apply_sort(scope)
    sort_options = full_membership_access? ? MEMBERSHIP_SORT_OPTIONS : MEMBER_SORT_OPTIONS
    order_columns = sort_options.fetch(params[:sort], sort_options["name"])
    scope.order(*order_columns)
  end

  def apply_membership_filters(scope)
    if params[:roster_member_status] == Person::REMOVED_ROSTER_STATUS
      scope = scope.where.not(roster_removed_at: nil)
    elsif params[:roster_member_status].present?
      scope = scope.where(roster_removed_at: nil, roster_member_status: params[:roster_member_status])
    end
    scope = scope.where(roster_paid_through_year: params[:roster_paid_through_year]) if params[:roster_paid_through_year].present?
    return scope unless @can_manage

    case params[:login_status]
    when "enabled"  then scope.where.not(users: { id: nil }).where(users: { disabled_at: nil })
    when "disabled" then scope.where.not(users: { id: nil }).where.not(users: { disabled_at: nil })
    when "no_login" then scope.where(users: { id: nil })
    else scope
    end
  end

  def build_filter_options
    statuses = Person.where(roster_removed_at: nil).where.not(roster_member_status: [ nil, "" ])
      .distinct.order(:roster_member_status).pluck(:roster_member_status)
    statuses << Person::REMOVED_ROSTER_STATUS if Person.where.not(roster_removed_at: nil).exists?
    {
      statuses: statuses,
      years: Person.where.not(roster_paid_through_year: nil).distinct.order(roster_paid_through_year: :desc).pluck(:roster_paid_through_year)
    }
  end

  def people_visible_to_current_user
    full_membership_access? ? Person.all : Person.directory_visible
  end
end
