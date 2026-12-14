require "test_helper"

class AiBudgetConcurrencyTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  test "two jobs cannot spend the same remaining allowance" do
    org = Organization.create!(name: "Concurrent Post", unit_type: "american_legion_post", timezone: "America/Chicago")
    AiSetting.create!(organization: org, monthly_limit: 1.50)
    ready = Queue.new
    start = Queue.new
    workers = 2.times.map do |index|
      Thread.new do
        ApplicationRecord.connection_pool.with_connection do
          organization = Organization.find(org.id)
          ready << true
          start.pop
          AiAttempt.reserve!(organization:, workflow: "minutes", source_id: 50_000 + index, purpose: "meeting",
            stage: "minutes", model: "gpt-6-astra", input_bound: 20_000, output_bound: 20_000).status
        end
      end
    end
    2.times { ready.pop }
    2.times { start << true }
    assert_equal %w[declined pending], workers.map(&:value).sort
    assert_operator Ai::Report.new(org, nil).committed, :<=, 1.50
  ensure
    if org
      AiAttempt.where(organization: org).delete_all
      AiSetting.where(organization: org).delete_all
      org.destroy!
    end
  end
end
