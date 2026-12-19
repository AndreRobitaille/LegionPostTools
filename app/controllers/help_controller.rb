class HelpController < ApplicationController
  skip_before_action :redirect_to_setup_if_needed, if: :sign_in_help?
  before_action :prevent_caching
  before_action :require_authentication, unless: :sign_in_help?

  def index
    @groups = HelpTopic::TOPICS.select { |topic| topic.available_to?(current_user) }.group_by(&:group)
  end

  def show
    @topic = HelpTopic.find(params[:id])
    return head :not_found unless @topic

    unless @topic.available_to?(current_user)
      redirect_to help_path, alert: "This task needs current access. Ask your drive lead or a Post administrator to check your assignment or role."
    end
  end

  private

  def sign_in_help?
    action_name == "show" && params[:id] == "sign-in"
  end

  def prevent_caching
    response.cache_control.replace(no_store: true)
  end
end
