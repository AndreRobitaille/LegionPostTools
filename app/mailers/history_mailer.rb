class HistoryMailer < ApplicationMailer
  def notice(email, variables)
    @notice = variables
    mail to: email, subject: variables.fetch(:subject), reply_to: variables.fetch(:reply_to)
  end
end
