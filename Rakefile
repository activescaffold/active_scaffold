# frozen_string_literal: true

require 'rake'
require 'bundler'
begin
  Bundler.setup(:default, :development)
rescue Bundler::BundlerError => e
  warn e.message
  warn 'Run `bundle install` to install missing gems'
  exit e.status_code
end
Bundler::GemHelper.install_tasks
require 'rake/testtask'
require 'rdoc/task'

INSTALLED_BRIDGE_TESTS = 'test/bridges/installed/**/*_test.rb'
INSTALLED_BRIDGES_RUNNER = 'test/bridges/installed/runner.rb'

begin
  load 'rails/perftest/railties/testing.tasks'
rescue LoadError => e # it's failing in Gitlab CI
  warn e.message
end

desc 'Test ActiveScaffold.'
Rake::TestTask.new(:test) do |t|
  t.libs << 'lib' << 'test'
  t.test_files =
    FileList['test/**/*_test.rb']
      .exclude('test/performance/**/*')
      .exclude(INSTALLED_BRIDGE_TESTS)
  t.warning = false
end

Rake::Task[:test].enhance(['mock_app:assets'])

namespace :test do
  desc 'Run JavaScript browser tests with jQuery UJS and rails-ujs.'
  task javascript: 'mock_app:assets' do
    files = FileList['test/javascript/**/*_test.rb', 'test/test_support/javascript_test_case_test.rb']
    %w[jquery_ujs rails-ujs].each do |ujs|
      sh({'ACTIVE_SCAFFOLD_TEST_UJS' => ujs}, RbConfig.ruby, '-Ilib:test', '-e',
         'ARGV.each { |file| require File.expand_path(file) }', *files)
    end
  end

  desc 'Test bridges against their installed gems.'
  task :installed_bridges do # rubocop:disable Rails/RakeEnvironment -- runner boots an isolated environment
    expected_gemfile = File.expand_path('gemfiles/Gemfile.bridges', __dir__)
    current_gemfile = File.expand_path(Bundler.default_gemfile.to_s)
    abort "Run with BUNDLE_GEMFILE=#{expected_gemfile}" unless current_gemfile == expected_gemfile

    abort "No installed bridge tests found in #{INSTALLED_BRIDGE_TESTS}" if FileList[INSTALLED_BRIDGE_TESTS].empty?

    ruby '-Ilib:test', INSTALLED_BRIDGES_RUNNER
  end # rubocop:enable Rails/RakeEnvironment
end

desc 'Generate documentation for ActiveScaffold.'
Rake::RDocTask.new(:rdoc) do |rdoc|
  rdoc.rdoc_dir = 'rdoc'
  rdoc.title    = "ActiveScaffold #{ActiveScaffold::Version::STRING}"
  rdoc.options << '--line-numbers' << '--inline-source'
  rdoc.rdoc_files.include('README*')
  rdoc.rdoc_files.include('lib/**/*.rb')
end

Dir.glob('lib/tasks/*.rake').each { |r| import r }

task default: :test
