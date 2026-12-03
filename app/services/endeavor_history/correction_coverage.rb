module EndeavorHistory
  class CorrectionCoverage
    attr_reader :source

    def self.for(run:, document:, shared_targets: nil)
      revision = MinutesRevision.find(document.fetch("revision_id"))
      predecessor = revision.meeting_minutes.revisions.joins(:attestation)
        .where(number: ...revision.number).reorder(number: :desc).first
      return unless predecessor && predecessor.payload["title"] == revision.payload["title"]

      source = CorrectionSource.new(previous: SourceDocument.new(predecessor).payload, replacement: document)
      return if source.full_review?

      context = Requests.context(run.manifest)
      contexts = if shared_targets
        shared_targets.to_h do |target|
          identity = target.slice("id", "title", "summary")
          [ identity.fetch("id"), context.merge(target.slice("guidance_id", "generation"), "endeavor" => identity) ]
        end
      else
        { run.endeavor_id => context }
      end

      # Shared consumers must choose the same item set before using the shared producer.
      prior = contexts.to_h do |id, expected|
        [ id, verified_evidence(id, expected, source.previous) ]
      end
      return if prior.values.any?(&:nil?)

      new(source, prior)
    end

    def initialize(source, prior)
      @source = source
      @prior = prior
    end

    def edition_id(endeavor_id) = @prior.fetch(endeavor_id).first

    def retained(endeavor_id) = source.retained_coverage(@prior.fetch(endeavor_id).last)

    def self.verified_evidence(endeavor_id, context, previous)
      revision = { id: previous.fetch("revision_id"), sha256: previous.fetch("sha256") }
      editions = EndeavorHistoryEdition.where(endeavor_id: endeavor_id).joins(:endeavor_history_run)
        .where(endeavor_history_runs: { status: "succeeded" })
        .where("endeavor_history_editions.manifest @> ?", { revisions: [ revision ] }.to_json).order(id: :desc)

      editions.each do |edition|
        next unless Requests.context(edition.manifest) == context && Sources.digest(edition.payload) == edition.sha256

        evidence = edition.payload.fetch("evidence").find do |meeting|
          meeting["revision_id"] == revision[:id] && meeting["sha256"] == revision[:sha256] &&
            meeting["normalization_version"] == SourceDocument::VERSION
        end
        next unless evidence

        source = previous.merge("target_endeavor_id" => endeavor_id)
        Validate.discovery!({ "items" => evidence.fetch("coverage") }, source)
        return [ edition.id, evidence.fetch("coverage") ]
      rescue Error, KeyError, TypeError
        next
      end
      nil
    end
    private_class_method :verified_evidence
  end
end
