class HistoryRepliesController < ApplicationController
  layout "history_reply"
  skip_before_action :redirect_to_setup_if_needed, :resume_session
  before_action :protect_reply
  rate_limit to: 30, within: 5.minutes, only: %i[show create], with: -> { head :too_many_requests }
  before_action :load_question, only: %i[show create]

  def new
  end

  def show
  end

  def create
    @answer = @reply[:answer].strip if @reply[:answer].is_a?(String)
    @submission.with_lock do
      return unavailable unless @question.open_question?
      if @answer.blank? || @answer.length > 4_000 || @answer.include?("\0")
        @error = "Enter a reply of up to 4,000 characters."
        return render :show, status: :unprocessable_entity
      end

      @submission.update!(status: "pending")
      @submission.events.create!(action: "reply", body: @answer).notify!("commander")
    end
    redirect_to received_history_reply_path, status: :see_other, flash: { history_reference: @submission.reference }
  end

  def received
    @reference = flash[:history_reference]
    unavailable unless @reference
  end

  private

  def protect_reply
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
  end

  def load_question
    @reply = params[:history_reply]
    return unavailable unless @reply.is_a?(ActionController::Parameters) && @reply[:token].is_a?(String)

    @token = @reply[:token].strip.rpartition("#").last
    @question = HistorySubmissionEvent.find_signed(@token, purpose: :history_reply) if @token.present? && @token.length <= 1_024
    return unavailable unless @question&.open_question?

    @submission = @question.history_submission
  end

  def unavailable
    render :unavailable, status: :gone
  end
end
