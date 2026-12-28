class HistoryIntakesController < ActionController::API
  before_action :authorize_intake
  rate_limit to: 60, within: 1.minute, by: -> { "history-intake" },
    with: -> { response.set_header("Retry-After", "60"); head :too_many_requests }

  rescue_from StandardError, with: :unavailable
  rescue_from HistorySubmissions::Intake::Invalid, with: :invalid
  rescue_from HistorySubmissions::Intake::Conflict, with: -> { render json: { errors: { request_id: "This reference was already used." } }, status: :conflict }

  def create
    intake = HistorySubmissions::Intake.new(request.request_parameters)
    return render json: { valid: true } if request.headers["History-Validation-Only"] == "1"

    reference, status = intake.receive!(Organization.first!)
    render json: { reference: }, status:
  end

  private

  def authorize_intake
    response.set_header("Cache-Control", "no-store")
    return head :unauthorized unless request.get_header(HistoryIntakeGate::AUTHORIZED)
    head :service_unavailable unless HistorySubmissions::Links.origin
  end

  def invalid(error)
    render json: { errors: { error.field => error.message } }, status: :unprocessable_entity
  end

  def unavailable(error)
    Rails.logger.error("History intake unavailable (#{error.class.name}).")
    head :service_unavailable
  end
end
