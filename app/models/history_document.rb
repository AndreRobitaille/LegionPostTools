class HistoryDocument < ApplicationRecord
  belongs_to :history_submission
  after_rollback :discard_upload, on: :create

  TYPES = {
    "image/jpeg" => %w[.jpg .jpeg], "image/png" => %w[.png],
    "image/webp" => %w[.webp], "application/pdf" => %w[.pdf]
  }.freeze
  LICENSES = { "own" => "Created by the contributor", "grant" => "Owner gave permission", "public" => "Source permits reuse" }.freeze

  # Use the installation's private storage without registering a routable blob,
  # analyzing untrusted media or issuing permanent signed Active Storage URLs.
  def store!(file)
    file.rewind
    ActiveStorage::Blob.service.upload(key, file.tempfile)
  end

  def download
    bytes = ActiveStorage::Blob.service.download(key)
    raise ActiveStorage::IntegrityError unless Digest::SHA256.hexdigest(bytes) == sha256

    bytes
  end

  def download_name
    "#{history_submission.reference}-#{position}#{TYPES.fetch(content_type).first}"
  end

  def readonly?
    persisted?
  end

  private

  def discard_upload
    ActiveStorage::Blob.service.delete(key)
  end
end
