# coding: utf-8
lib = File.expand_path('../lib', __FILE__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'clamby/version'

Gem::Specification.new do |spec|
  spec.name          = "clamby"
  spec.version       = Clamby::VERSION
  spec.authors       = ["kobaltz"]
  spec.email         = ["dave@k-innovations.net"]
  spec.summary       = "Scan file uploads with ClamAV"
  spec.description   = "Clamby allows users to scan files uploaded with Paperclip or Carrierwave. If a file has a virus, then you can delete this file and discard it without causing harm to other users."
  spec.homepage      = "https://github.com/kobaltz/clamby"
  spec.license       = "MIT"

  spec.metadata = {
    "source_code_uri" => "https://github.com/kobaltz/clamby",
    "changelog_uri" => "https://github.com/kobaltz/clamby/blob/master/CHANGELOG.md",
    "rubygems_mfa_required" => "true",
  }

  # Ship only what is needed at runtime (no tests, CI config or logo image).
  spec.files         = Dir["lib/**/*.rb", "README.md", "LICENSE.txt", "CHANGELOG.md"]
  spec.require_paths = ["lib"]

  spec.add_development_dependency "minitest", ">= 5.20"
  spec.add_development_dependency "rake"
end
