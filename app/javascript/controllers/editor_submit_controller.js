import { Controller } from "@hotwired/stimulus"

// Browsers omit an unregistered custom element from the submitted form.
// Start disabled in HTML and enable only this form's Save button.
export default class extends Controller {
  async connect() {
    try {
      const Lexxy = await import("lexxy")
      Lexxy.configure({ default: { attachments: false } })
      this.element.disabled = false
    } catch (error) {
      this.element.form?.classList.add("editor-unavailable")
      console.error("Could not load the document editor", error)
    }
  }
}
