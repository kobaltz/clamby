require 'bundler/setup'
Bundler.setup

require 'tempfile'

require 'clamby' # and any other gems you need

RSpec.configure do |config|
  config.mock_with :rspec do |mocks|
    # so that Command can keep doing what it always does.
    mocks.verify_partial_doubles = true
  end

  # The EICAR antivirus test file: a harmless, industry-standard string that
  # every scanner detects. Built at runtime so no network access is needed and
  # the repository itself never contains a "detectable" file.
  def eicar_file
    file = Tempfile.new('eicar')
    file.binmode
    file.write('X5O!P%@AP[4\PZX54(P^)7CC)7}$' + 'EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*')
    file.close
    file
  end
end
