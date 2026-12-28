module Admin
  class HistorySubmissionsController < ApplicationController
    include CalendarTimeZone

    PAGE_SIZE = 25
    before_action :protect_review
    before_action :require_authentication
    before_action :require_reviewer
    before_action :load_submission, except: :index

    rescue_from HistorySubmissions::Review::Forbidden, with: -> { head :forbidden }
    rescue_from HistorySubmissions::Review::Invalid, with: :invalid
    rescue_from HistorySubmissions::Review::Conflict, with: :conflict
    rescue_from ActiveStorage::FileNotFoundError, ActiveStorage::IntegrityError, with: :unavailable

    def index
      @closed = params[:filter] == "closed"
      @page = params[:page].to_s.to_i.clamp(1, 10_000)
      collection = @closed ? scope.where.not(status: HistorySubmission::OPEN).order(updated_at: :desc) :
        scope.in_order_of(:status, %w[pending accepted waiting]).order(:created_at)
      records = collection.includes(assigned_to: :person).order(:id).offset((@page - 1) * PAGE_SIZE).limit(PAGE_SIZE + 1).to_a
      @next_page = records.size > PAGE_SIZE
      @submissions = records.first(PAGE_SIZE)
      @stopped = HistorySubmissionEvent.joins(:deliveries).where(history_submission: @submissions,
        history_deliveries: { status: "stopped" }).distinct.pluck(:history_submission_id)
    end

    def show
      @reviewers = @access.reviewers.includes(:person).sort_by { |user| user.person.full_name.downcase }
      @events = @submission.events.includes(:deliveries, actor: :person, assigned_to: :person).to_a
    end

    def update
      @review = params.expect(history_review: [ :operation, :version, :note, :question, :reason, :reference,
        :assigned_to_id, :published_url, :delivery_id, :confirmed ])
      HistorySubmissions::Review.new(@submission, current_user).record!(@review)
      redirect_to admin_history_submission_path(@submission), status: :see_other, notice: notice_for(@review[:operation])
    end

    def download
      document = @submission.documents.find(params[:document_id])
      response.set_header("Content-Security-Policy", "sandbox")
      response.set_header("X-Content-Type-Options", "nosniff")
      send_data document.download, type: "application/octet-stream", disposition: "attachment", filename: document.download_name
    end

    private

    def protect_review
      response.set_header("Cache-Control", "no-store")
      response.set_header("Referrer-Policy", "no-referrer")
    end

    def require_reviewer
      @organization = Organization.first!
      @access = HistorySubmissions::Access.new(@organization)
      head :forbidden unless @access.allowed?(current_user)
    end

    def scope
      HistorySubmission.where(organization: @organization)
    end

    def load_submission
      @submission = scope.find(params[:id])
    end

    def invalid(error)
      @submission.reload
      show
      flash.now[:alert] = error.message
      render :show, status: :unprocessable_entity
    end

    def conflict
      redirect_to admin_history_submission_path(@submission), status: :see_other,
        alert: "This submission changed. Read the latest activity before trying again."
    end

    def unavailable
      render plain: "Could not verify this file. Ask the Post administrator to check storage.", status: :service_unavailable
    end

    def notice_for(operation)
      {
        "assign" => "Reviewer updated.", "note" => "Private note saved.",
        "question" => "Question saved. The contributor’s private link is queued for email.",
        "accept" => "Accepted for handoff. The website editor still needs to make the change.",
        "decline" => "Submission declined.", "duplicate" => "Marked as a duplicate.",
        "publish" => "Publication recorded.", "reopen" => "Reopened for review.",
        "retry_delivery" => "Email queued again."
      }.fetch(operation)
    end
  end
end
