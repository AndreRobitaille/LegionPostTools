# Rack::MethodOverride reads multipart forms. Check the dedicated credential
# and body limit before that happens, without touching sessions or feed keys.
class HistoryIntakeGate
  PATH = "/history_submissions/intake"
  AUTHORIZED = "legion.history_intake.authorized"
  MAX_BYTES = 32.megabytes

  def initialize(app)
    @app = app
  end

  def call(env)
    return @app.call(env) unless env["PATH_INFO"] == PATH
    return reject(405) unless env["REQUEST_METHOD"] == "POST"

    token = self.class.token
    return reject(503) unless token
    return reject(401) unless ActiveSupport::SecurityUtils.secure_compare("Bearer #{token}", env["HTTP_AUTHORIZATION"].to_s)
    return reject(422) unless env["CONTENT_TYPE"].to_s.match?(%r{\Amultipart/form-data\s*;}i)
    return reject(422) unless env["CONTENT_LENGTH"].to_s.match?(/\A\d{1,9}\z/) && env["CONTENT_LENGTH"].to_i.between?(1, MAX_BYTES)
    return reject(422) unless env["QUERY_STRING"].to_s.empty? && [ nil, "1" ].include?(env["HTTP_HISTORY_VALIDATION_ONLY"])

    env[AUTHORIZED] = true
    @app.call(env)
  end

  def self.token
    value = ENV.fetch("HISTORY_INTAKE_TOKEN") { Rails.application.credentials.history_intake_token if Rails.env.production? }
    return unless value.is_a?(String) && value.match?(/\A\S{32,256}\z/)
    return if value.start_with?("lptw_", "lpt_")

    value
  end

  private

  def reject(status)
    headers = { "content-type" => "application/json", "cache-control" => "no-store" }
    headers["www-authenticate"] = 'Bearer realm="history"' if status == 401
    headers["allow"] = "POST" if status == 405
    [ status, headers, [ '{"errors":{"base":"The submission could not be received."}}' ] ]
  end
end
