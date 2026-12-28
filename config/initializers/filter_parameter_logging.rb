# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :authorization, :code, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  :q, :phone, :address, :components, :state, :draft, :portrait, :note, :reason, :meeting_transcript, :pasted_text, :transcript_content,
  :exchange_id, :payload, :files, :history_review, :history_reply, :full_name
]
