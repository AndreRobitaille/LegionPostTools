class HistoryDeliveryJob < ApplicationJob
  queue_as :background

  def perform(delivery_id = nil)
    if delivery_id
      HistoryDelivery.find_by(id: delivery_id)&.deliver!
    else
      HistoryDelivery.due.find_each(&:enqueue)
    end
  end
end
