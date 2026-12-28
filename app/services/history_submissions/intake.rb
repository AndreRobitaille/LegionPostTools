module HistorySubmissions
  class Intake
    class Invalid < StandardError
      attr_reader :field

      def initialize(field, message)
        @field = field
        super(message)
      end
    end

    class Conflict < StandardError; end

    COMMON = %w[request_id kind full_name email credit basis evidence].freeze
    FIELDS = {
      "photos" => %w[when where people post],
      "story" => %w[when where people post account],
      "fix" => %w[target_url target_title before change],
      "identify" => %w[target_url target_title who spot]
    }.freeze
    FILE_FIELDS = %w[caption origin license rights].freeze
    LIMITS = { "account" => 4_000, "evidence" => 4_000, "caption" => 4_000, "change" => 4_000,
      "target_title" => 500, "target_url" => 1_024 }.freeze
    UUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

    def initialize(parts)
      invalid("base") unless (parts.keys - %w[payload files]).empty?
      raw = parts["payload"]
      invalid("payload") unless raw.is_a?(String) && raw.bytesize <= 256.kilobytes
      @data = JSON.parse(raw, max_nesting: 4, allow_duplicate_key: false)
      invalid("payload") unless @data.is_a?(Hash)
      @files = parts.fetch("files", [])
      validate_fields!
      @documents = validate_documents!
    rescue JSON::ParserError, EncodingError
      invalid("payload")
    end

    def receive!(organization)
      # Release probes use a reserved, undeliverable domain. Never turn a
      # probe into a real submission if its validation header is stripped.
      invalid("email", "Enter a working email address.") if @data.fetch("email").downcase.end_with?(".invalid")

      @organization = organization
      @digest = Digest::SHA256.hexdigest(JSON.generate([ @data.sort, @documents.map(&:sort) ]))
      existing = HistorySubmission.find_by(request_id: @data["request_id"])
      return replay(existing) if existing

      submission = HistorySubmission.transaction(requires_new: true) do
        record = HistorySubmission.create!(attributes)
        @documents.each_with_index do |metadata, index|
          document = record.documents.create!(metadata.merge(position: index + 1, key: SecureRandom.base58(32)))
          document.store!(@files.fetch(index))
        end
        event = record.events.create!(action: "received")
        event.notify!("commander")
        event.notify!("receipt")
        record
      end
      [ submission.reference, :created ]
    rescue ActiveRecord::RecordNotUnique
      # A concurrent request can win between the lookup and unique insert.
      replay(HistorySubmission.find_by!(request_id: @data["request_id"]))
    end

    private

    def replay(existing)
      raise Conflict unless existing.organization_id == @organization.id && existing.request_digest == @digest

      [ existing.reference, :ok ]
    end

    def attributes
      @data.slice("request_id", "kind", "full_name", "email", "phone", "credit").merge(
        organization: @organization, reference: "H-#{SecureRandom.hex(6).upcase}", request_digest: @digest,
        details: @data.except("request_id", "kind", "full_name", "email", "phone", "credit")
      )
    end

    def validate_fields!
      fields = FIELDS[@data["kind"]] || invalid("kind")
      invalid("payload") unless (@data.keys - COMMON - fields - %w[phone permission complete attachments]).empty?
      (COMMON + fields).each { |field| text!(@data, field) }
      text!(@data, "phone", optional: true) if @data.key?("phone")
      invalid("request_id") unless UUID.match?(@data["request_id"])
      invalid("full_name", "Enter your first and last names.") unless @data["full_name"].split.count { |part| part.match?(/\p{L}/) } >= 2
      email = @data["email"]
      invalid("email", "Enter a valid email address.") unless URI::MailTo::EMAIL_REGEXP.match?(email) && email.split("@").last.include?(".")
      invalid("basis") unless HistorySubmission::SOURCES.key?(@data["basis"])
      %w[permission complete].each { |key| invalid(key, "Confirm this before sending.") unless @data[key] == true }
      if fields.include?("when")
        invalid("when", "Include a year.") unless @data["when"].match?(/\b(?:18|19|20)\d{2}s?\b/)
      else
        invalid("target_url", "Choose the matching History item.") unless Links.item?(@data["target_url"])
        invalid("change", "Give the corrected wording.") if fields.include?("change") && @data["change"] == @data["before"]
      end
    end

    def validate_documents!
      items = @data.delete("attachments") { [] }
      invalid("files") unless items.is_a?(Array) && @files.is_a?(Array) && items.size == @files.size && items.size <= 5
      if @files.empty? && (@data["kind"] == "photos" || @data["basis"] == "scan")
        invalid("files", "Include the file you described.")
      end
      invalid("files") unless @files.all? { |file| file.is_a?(ActionDispatch::Http::UploadedFile) && file.size.between?(1, 15.megabytes) }
      invalid("files", "Keep all files together under 30 MB.") if @files.sum(&:size) > 30.megabytes

      captions = Set.new
      items.each_with_index.map do |item, index|
        invalid("attachments") unless item.is_a?(Hash) && (item.keys - FILE_FIELDS).empty?
        FILE_FIELDS.each { |key| text!(item, key) }
        invalid("attachments") unless HistoryDocument::LICENSES.key?(item["license"])
        invalid("attachments", "Give each file a different caption.") unless captions.add?(item["caption"].squish.downcase)
        item.merge(file_info(@files.fetch(index)))
      end
    end

    def file_info(file)
      name = file.original_filename.to_s
      type = Marcel::MimeType.for(file.tempfile)
      unless name.valid_encoding? && name.length.between?(1, 255) && !name.match?(/[[:cntrl:]]/) &&
          type == file.content_type && HistoryDocument::TYPES[type]&.include?(File.extname(name).downcase)
        invalid("files", "Choose a JPEG, PNG, WebP or PDF with a matching filename.")
      end
      { "filename" => name, "content_type" => type, "byte_size" => file.size,
        "sha256" => Digest::SHA256.file(file.path).hexdigest }
    end

    def text!(data, field, optional: false)
      text = data[field]
      invalid(field) unless text.is_a?(String) && text.valid_encoding? && !text.match?(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/)
      invalid(field) if text.length > LIMITS.fetch(field, 300) || (!optional && text.blank?)
      data[field] = text.strip
    end

    def invalid(field, message = "Check this answer before sending.")
      raise Invalid.new(field, message)
    end
  end
end
