source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.2"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use sqlite3 as the database for Active Record
gem "sqlite3", ">= 2.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
gem "bcrypt", "~> 3.1.7"
# Passkey (WebAuthn) ceremony verification
gem "webauthn"

# Pin below 3.x: JSON.parse there is keyword-only and breaks
# ActiveSupport::JSON.decode's positional-hash call (used by signed cookies /
# MessageVerifier), which is otherwise pulled in transitively.
gem "json", "< 3"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "mission_control-jobs"
gem "solid_cable"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
gem "kamal", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

# Audit trail for model changes
gem "paper_trail"
# Stripe Checkout sessions and webhook verification
gem "stripe"
# ZIP archive generation for tax export PDF bundles
gem "rubyzip", require: "zip"
# Pagination with infinite scroll support
gem "geared_pagination"

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Audits gems for known security vulnerabilities [https://github.com/rubysec/bundler-audit]
  gem "bundler-audit", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
  # Preview emails in the browser instead of sending
  gem "letter_opener"

  # Live MCP server for coding agents, plus agent skills shipped by bundled gems
  gem "layered-rails-skills"
  gem "rails-hyperdrive"
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem "capybara"
  gem "mocha"
  gem "selenium-webdriver"
  gem "webmock"
end

gem "reactionview", "~> 0.2.1"

gem "aws-sdk-s3", require: false
gem "image_processing", "~> 2.0"

gem "faraday", "~> 2.14"

gem "countries"
# XML generation for UBL invoices (transitive via Rails, explicit for Nokogiri::XML::Builder + XSD validation)
gem "nokogiri"
gem "csv", "~> 3.3"

gem "rails-informant"

gem "mcp"

gem "rails_semantic_logger"
gem "opentelemetry-sdk"
gem "opentelemetry-exporter-otlp"
gem "opentelemetry-instrumentation-action_mailer"
gem "opentelemetry-instrumentation-action_pack"
gem "opentelemetry-instrumentation-action_view"
gem "opentelemetry-instrumentation-active_job"
gem "opentelemetry-instrumentation-active_support"
gem "opentelemetry-instrumentation-net_http"
gem "prometheus_exporter"
