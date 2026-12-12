# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers", preload: false
# Upstream Lexxy 75cc141d4aa074d759196765ca227ba98c5c52f0 (Lexical 0.53.0).
# Built with the upstream Yarn lockfile and Rollup. Restore the gem asset when it includes the fix.
pin "lexxy", to: "lexxy-75cc141d.js", preload: "editor"
# Lexxy imports DirectUpload on demand. Our text fields disable attachments.
pin "@rails/activestorage", to: "activestorage.esm.js", preload: false
pin "@github/webauthn-json", to: "@github--webauthn-json.js" # @2.1.1
pin "sortablejs", preload: false # @1.15.7
