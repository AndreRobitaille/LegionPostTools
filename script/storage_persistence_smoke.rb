# Only for the startup smoke's internal network and disposable databases.
require "net/http"
require "stringio"

database = ActiveRecord::Base.connection_db_config
abort "Isolated synthetic storage required" unless Rails.env.production? &&
  database.database == "synthetic" && database.host.to_s.match?(/\Alegion-smoke-[a-z0-9-]+-db\z/) &&
  ENV["APP_HOST"] == "example.invalid" && ActiveStorage::Blob.service.name.to_s == "local"

phase = ARGV.fetch(0)
abort "Unknown storage check" unless %w[upload restart replacement].include?(phase)
sample = "Synthetic storage check — no meeting or member data."
digest = Digest::SHA256.hexdigest(sample)

if phase == "upload"
  abort "Expected an empty installation" if Organization.exists?
  post = Organization.create!(name: "Synthetic Post", unit_type: "american_legion_post", timezone: "America/Chicago")
  Installation.singleton.update!(setup_completed_at: Time.current)
  actor = User.create!(person: Person.create!(first_name: "Synthetic", last_name: "Officer"),
    email_address: "officer@example.invalid")
  actor.permission_grants.create!(capability: "manage_minutes")
  body = post.meeting_bodies.create!(name: "Synthetic meeting", slug: "synthetic")
  meeting = post.meetings.create!(meeting_body: body, starts_at: Time.current, location_name: "Synthetic room")
  upload = ActionDispatch::Http::UploadedFile.new(tempfile: StringIO.new(sample), filename: "sample.txt", type: "text/plain")
  MeetingTranscripts::Create.new(meeting:, created_by: actor, retention_policy: "retain_restricted", text_upload: upload).call
end

source = MeetingTranscript.sole
abort "Wrong upload" unless source.byte_size == sample.bytesize && source.sha256_digest == digest
abort "Stored bytes differ" unless Digest::SHA256.hexdigest(source.text_file.download) == digest

# Read through the running web container as well as the separate volume consumer.
_, secret = AgentAccessToken.issue!(user: source.created_by, name: "Storage check", expires_in: 5.minutes)
headers = { "X-Forwarded-Proto" => "https", "Accept" => "application/json" }
authorized = headers.merge("Authorization" => "Bearer #{secret}")
client = Net::HTTP.new("smoke-web", 80, nil)
client.open_timeout = 5
client.read_timeout = 15
handbook = client.get("/api", authorized)
abort "Handbook unavailable during #{phase} (HTTP #{handbook.code})" unless handbook.code == "200" && handbook.body.include?("transcript?include_content=true")
path = "/api/meetings/#{source.meeting_id}/transcript?include_content=true"
response = client.get(path, authorized)
abort "Authorized read failed during #{phase} (HTTP #{response.code})" unless response.code == "200" && JSON.parse(response.body).dig("transcript", "content") == sample
denied = client.get(path, headers)
abort "Unauthorized read was not denied" unless denied.code == "401" && !denied.body.include?(sample)
puts "Storage #{phase} passed. Disk /rails/storage, #{sample.bytesize} bytes, SHA256 #{digest}, authorized 200, anonymous 401."
