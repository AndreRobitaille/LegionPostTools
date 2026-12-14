# Isolated, explicitly authorized synthetic comparisons. This script does not run app jobs.
require_relative "support/endeavor_history_qualification"
require_relative "support/endeavor_history_qualification_report"

if ARGV.size == 2 && ARGV.last == "report"
  puts JSON.pretty_generate(EndeavorHistoryComparison::QualificationReport.build(JSON.parse(File.read(ARGV.first))))
  exit
end
phases = %w[astra_review discovery verification summary minutes summary_recheck minutes_baseline_recheck minutes_long]
abort "Usage: LEDGER CEILING #{phases.join('|')}" unless ARGV.size == 3 && phases.include?(ARGV.last)
abort "Set ENDEAVOR_EVALUATION_AUTHORIZED=1 after explicit authorization" unless ENV["ENDEAVOR_EVALUATION_AUTHORIZED"] == "1"
abort "Use the test environment" unless Rails.env.test?
abort "Use the Standard OpenAI endpoint" if ENV["OPENAI_BASE_URL"].present? || ENV["OPENAI_DATA_RESIDENCY"].present?

path, ceiling, phase = ARGV
$stdout.sync = true
fixture = Rails.root.join("test/fixtures/files/endeavor_history_comparison.json")
snapshot = JSON.parse(File.read(fixture))
ledger = EndeavorHistoryComparison::Ledger.new(path: path, ceiling: ceiling, resume: ENV["ENDEAVOR_EVALUATION_RESUME"] == "1")
begin
  EndeavorHistoryComparison::Qualification.new(snapshot: snapshot, ledger: ledger).public_send(phase)
ensure
  ledger.close
end
