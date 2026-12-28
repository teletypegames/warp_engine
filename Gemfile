source "https://rubygems.org"

gemspec

gem "hailing_frequencies", path: "../hailing_frequencies"

gem "mysql2", "~> 0.5"
gem "json", "< 3"

group :development, :test do
  gem "rspec-rails", "~> 7.0"
  gem "factory_bot_rails"
  gem "shoulda-matchers", "~> 6.0"
  gem "webmock", "~> 3.0"
  gem "debug", platforms: %i[mri windows]
  gem "rubocop-rails-omakase", require: false
  gem "mcp", "~> 1.6"
  gem "regexp_parser", "< 2.13"
  gem "steep", "2.0.0", require: false
  gem "rbs", "< 4.2", require: false
  gem "rbs_rails", "0.13.1", require: false
end
