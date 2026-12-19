module HelpHelper
  def help_instructions(topic)
    require "kramdown"
    html = Kramdown::Document.new(topic.markdown, auto_ids: false, syntax_highlighter: nil).to_html
    sanitize(html, tags: %w[p strong em h2 h3 ol ul li blockquote], attributes: [])
  end
end
