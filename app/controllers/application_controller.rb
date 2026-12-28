class ApplicationController < ActionController::Base
  SESSION_INACTIVITY_LIMIT = 180.days
  SESSION_TOUCH_INTERVAL = 15.minutes

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  # JSON agent clients are not browsers; keep the gate on human HTML, not /api.
  allow_browser versions: :modern, unless: -> { request.path.start_with?("/api") }

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  helper_method :current_user, :authenticated?, :full_membership_access?

  before_action :redirect_to_setup_if_needed
  before_action :resume_session
  before_action :check_history_notice, if: -> { request.get? && authenticated? && (controller_path == "dashboard" || flash[:check_history]) }

  def current_user
    Current.agent_access_token&.user || Current.session&.user
  end

  def authenticated?
    current_user.present?
  end

  def full_membership_access?
    return @full_membership_access if defined?(@full_membership_access)

    @full_membership_access = current_user&.full_membership_access? || false
  end

  def require_authentication
    return if authenticated?

    destination = SignInReturnPath.capture(request)
    session[SignInReturnPath::SESSION_KEY] = destination if destination
    redirect_to new_session_path, alert: "You must sign in first."
  end

  def require_capability(capability)
    require_authentication
    return if performed?
    return if current_user.can?(capability)

    redirect_to root_path, alert: "You do not have permission to open that page."
  end

  def require_any_capability(*capabilities)
    require_authentication
    return if performed?
    return if current_user.can_any?(*capabilities)

    redirect_to root_path, alert: "You do not have permission to open that page."
  end

  def start_new_session_for(user)
    mobile_return_to = self.session[:mobile_authorization_return_to]
    navigation_return_to = self.session[SignInReturnPath::SESSION_KEY]
    reset_session
    self.session[:mobile_authorization_return_to] = mobile_return_to if mobile_return_to
    if SignInReturnPath.destination(navigation_return_to)
      self.session[SignInReturnPath::SESSION_KEY] = navigation_return_to
    end
    session = Session.create!(
      user: user,
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      last_seen_at: Time.current,
      authenticated_at: Time.current
    )
    cookies.signed.permanent[:session_id] = { value: session.id, httponly: true, same_site: :lax, secure: Rails.env.production? }
    Current.session = session
    flash[:check_history] = true
  end

  def after_human_sign_in_path
    mobile_destination = session.delete(:mobile_authorization_return_to)
    navigation_destination = SignInReturnPath.destination(session.delete(SignInReturnPath::SESSION_KEY))
    return mobile_destination if mobile_destination.to_s.start_with?("/oauth/authorize?")

    navigation_destination || root_path
  end

  def terminate_current_session
    Current.session&.destroy!
    Current.session = nil
    cookies.delete(:session_id)
  end

  def redirect_to_setup_if_needed
    return if controller_name == "setup"
    return if setup_complete?
    return if setup_recovery_installed?

    redirect_to new_setup_path
  end

  def resume_session
    return if Current.session.present?

    session_id = cookies.signed[:session_id]
    return if session_id.blank?

    session = Session.find_by(id: session_id)
    return clear_session_cookie if session.blank?

    if session.user.disabled_at.present?
      session.destroy!
      clear_session_cookie
      return
    end

    if session_inactive_too_long?(session)
      session.destroy!
      clear_session_cookie
      return
    end

    touch_session_if_needed(session)
    Current.session = session
  end

  private

  def check_history_notice
    return if controller_path == "admin/history_submissions" || !request.format.html?

    organization = Organization.first
    return unless organization && HistorySubmissions::Access.new(organization).allowed?(current_user)

    @open_history_count = HistorySubmission.open_work.where(organization: organization).count
    response.set_header("Cache-Control", "no-store")
  end

  def setup_complete?
    Installation.setup_completed?
  end

  def setup_recovery_installed?
    Organization.exists? && User.exists?
  end

  def session_inactive_too_long?(session)
    session.last_seen_at.present? && session.last_seen_at < SESSION_INACTIVITY_LIMIT.ago
  end

  def touch_session_if_needed(session)
    return if session.last_seen_at.present? && session.last_seen_at > SESSION_TOUCH_INTERVAL.ago

    current_time = Time.current
    session.update_columns(last_seen_at: current_time, updated_at: current_time)
  end

  def clear_session_cookie
    cookies.delete(:session_id)
    Current.session = nil
  end
end
