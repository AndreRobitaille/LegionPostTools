module PdfDocumentsHelper
  def document_emblem
    # The locked-down PDF renderer allows only the original print artwork.
    source = rendering_pdf? ? "al-emblem.png" : "al-emblem-320.webp"
    image_tag source, alt: "", class: "agenda-emblem", width: 58, height: 58
  end

  def document_rich_text(content)
    html = content.is_a?(ActionText::RichText) ? content.to_s : sanitize(content.to_s)
    return html unless rendering_pdf?

    fragment = Nokogiri::HTML5.fragment(html)
    fragment.css("img, picture, video, audio, embed, object, iframe").each do |media|
      marker = Nokogiri::XML::Node.new("span", fragment.document)
      marker["class"] = "pdf-omitted-media"
      kind = media.name.in?(%w[img picture]) ? "Image" : "Media"
      description = media["alt"].presence
      marker.content = [ "#{kind} omitted from PDF", description ].compact.join(": ")
      media.replace(marker)
    end
    fragment.to_html.html_safe
  end

  private

  def rendering_pdf?
    respond_to?(:pdf_document?, true) && pdf_document?
  end
end
