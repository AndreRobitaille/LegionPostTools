module ApplicationHelper
  def members_site
    Rails.application.config.x.members_site
  end

  def entry_emblem
    image_tag "al-emblem-320.webp", alt: "The American Legion emblem", class: "entry-emb",
      width: 132, height: 132, fetchpriority: "high"
  end

  def members_browser_title
    return members_site.name unless authenticated?

    content_for(:title).presence || members_site.name
  end

  def page_javascript(controller:)
    # Declare the map first. Vary only the preloads, so a failed editor download
    # cannot prevent the application from starting.
    preloads = content_for?(:document_editor) ? "editor" : "application"
    safe_join [
      javascript_inline_importmap_tag(Rails.application.importmap.to_json(resolver: self)),
      javascript_importmap_module_preload_tags(entry_point: preloads),
      javascript_module_preload_tag(asset_path("controllers/index.js"), asset_path("controllers/application.js"),
        asset_path("controllers/#{controller}_controller.js")),
      javascript_import_module_tag("application")
    ], "\n"
  end

  def document_editor(form, attribute)
    content_for :document_editor, "yes", flush: true
    form.rich_text_area attribute, attachments: "false" do
      tag.span(class: "editor-load-status", role: "status") do
        tag.span("Loading editor… If it doesn’t open, copy any changes and reload this page.", class: "editor-loading") +
          tag.span("The editor couldn’t load. Copy any changes, then reload this page.", class: "editor-load-error")
      end
    end
  end

  def document_submit(form, label)
    form.submit label, class: "btn-primary", disabled: true, data: { controller: "editor-submit" }
  end

  def agent_access_token_status(token)
    return "Revoked" if token.revoked?
    return "Expired" if token.expired?
    return "Owner disabled" if token.user.disabled_at.present?

    "Active"
  end
end
