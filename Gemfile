source "https://rubygems.org"

gem "rails", "~> 8.1.3"
gem "propshaft"
gem "pg", "~> 1.1"
gem "pgvector"
gem "neighbor"

# All local gems are vendored under vendor/gems/ — paths are relative to this Gemfile
# AgentKit v2. Points at the local gem for the pilot; switch to the published
# version (`gem "agentkit-rails", "~> 0.2"`) once it ships.
gem "agentkit-rails", path: "../../agents/agentkit-rails-0.2", require: "agentkit"
gem "ruby-a2a",       path: "./vendor/gems/ruby-a2a-0.1.0"
gem "ruby_llm",       path: "./vendor/gems/ruby_llm-1.15.0"
gem "ruby-openai"

gem "puma", ">= 5.0"
gem "importmap-rails"
gem "turbo-rails"
gem "stimulus-rails"
gem "jbuilder"

gem "bcrypt", "~> 3.1.7"
gem "acts_as_tenant"
gem "sidekiq"
gem "sidekiq-cron"

gem "tzinfo-data", platforms: %i[ windows jruby ]

gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

gem "bootsnap", require: false
gem "kamal", require: false
gem "thruster", require: false
gem "image_processing", "~> 1.2"

group :development, :test do
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "rspec-rails"
  gem "climate_control"
  gem "foreman"
  gem "dotenv-rails"

  gem "bundler-audit", require: false
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
end

group :development do
  gem "web-console"
end
