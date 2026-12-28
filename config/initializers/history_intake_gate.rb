require_relative "../../lib/middleware/history_intake_gate"

Rails.application.config.middleware.insert_before Rack::MethodOverride, HistoryIntakeGate
