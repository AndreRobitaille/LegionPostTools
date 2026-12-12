import { application } from "controllers/application"
import { lazyLoadControllersFrom } from "@hotwired/stimulus-loading"

// Also watches for controllers introduced by Turbo visits and frame updates.
lazyLoadControllersFrom("controllers", application)
