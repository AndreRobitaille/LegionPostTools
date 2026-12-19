module Admin
  class TemplateCatalogEntriesController < ApplicationController
    before_action -> { require_capability("manage_agendas") }
    before_action :set_destination

    def new
      category = AgendaItemCatalogEntry::CATEGORIES.key(@section.title) || "special"
      @entry = @organization.agenda_item_catalog_entries.new(category:, behavior_type: category == "reports" ? "report_slot" : "business_item")
      @creation_token = verifier.generate("template-#{SecureRandom.uuid}", purpose: token_purpose)
    end

    def create
      @creation_token = params[:creation_token]
      slug = verifier.verified(@creation_token, purpose: token_purpose) if @creation_token.is_a?(String)
      return redirect_to template_path, alert: "Choose the section again to create a catalog item." unless slug

      @entry = @organization.agenda_item_catalog_entries.new(entry_params.merge(slug:, active: true))
      item = @meeting_type.with_lock do
        @section.lock!
        if @organization.agenda_item_catalog_entries.exists?(slug:)
          return redirect_to template_path, alert: "This form was already saved. Check the template before adding another item."
        end

        @entry.position = @organization.agenda_item_catalog_entries.kept.where(category: @entry.category).maximum(:position).to_i + 1
        @entry.save!
        MeetingTypeAgendaItem.create_from_catalog_entry!(@entry, position: @section.agenda_items.maximum(:position).to_i + 1,
          meeting_type: @meeting_type, agenda_section: @section)
      end
      redirect_to template_path(item), notice: "Catalog item created and added to #{@section.title}."
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
      @entry.errors.add(:base, "The template changed. Check the section and try again.") if @entry.errors.empty?
      render :new, status: :unprocessable_entity
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_meeting_types_path, alert: "This template or section is no longer available. Nothing was added."
    end

    private

    def set_destination
      @organization = Organization.first!
      @meeting_type = @organization.meeting_types.find(params[:meeting_type_id])
      @section = @meeting_type.meeting_type_agenda_sections.find_by(id: params[:agenda_section_id])
      return if @section

      redirect_to edit_admin_meeting_type_path(@meeting_type), alert: "This section is no longer available. Choose another section."
    end

    def entry_params
      attributes = params.require(:agenda_item_catalog_entry).permit(
        :title, :summary, :category, :behavior_type, :body, :commander_notes, :show_wording_on_agenda, :show_wording_in_minutes
      )
      # Legacy headings and categories are preserved only on existing entries.
      attributes[:category] = nil unless AgendaItemCatalogEntry::CATEGORIES.key?(attributes[:category])
      attributes[:behavior_type] = nil unless AgendaItemCatalogEntry::EDITABLE_BEHAVIOR_TYPES.key?(attributes[:behavior_type])
      attributes
    end

    def template_path(target = @section)
      edit_admin_meeting_type_path(@meeting_type, anchor: ActionView::RecordIdentifier.dom_id(target))
    end

    # The catalog's unique, app-owned slug identifies this submission even after edits.
    def verifier = Rails.application.message_verifier(:template_catalog_entry)
    def token_purpose = "user:#{current_user.id}:section:#{@section.id}"
  end
end
