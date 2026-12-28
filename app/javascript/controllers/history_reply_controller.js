import { Controller } from "@hotwired/stimulus"

// A fragment keeps the private capability out of request URLs and referrers.
// Opening the question never consumes the link. The reply is a separate POST.
export default class extends Controller {
  static targets = ["link"]

  connect() {
    const token = window.location.hash.slice(1)
    if (!token) return

    window.history.replaceState(null, "", window.location.pathname)
    this.linkTarget.value = token
    this.element.requestSubmit()
  }
}
