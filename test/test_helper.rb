$LOAD_PATH.unshift File.expand_path('../lib', __dir__)

require 'clamby'
require 'minitest/autorun'
require 'fileutils'
require 'tempfile'
require 'tmpdir'

module Clamby
  class TestCase < Minitest::Test
    FIXTURES = File.expand_path('fixtures', __dir__)
    FAKE_CLAMAV = File.join(FIXTURES, 'fake_clamav')

    def setup
      Clamby.configure(Clamby::DEFAULT_CONFIG)
      Clamby.configure(output_level: 'off')
    end

    def teardown
      Clamby.configure(Clamby::DEFAULT_CONFIG)
      ENV.delete('CLAMBY_FAKE_LOG')
      ENV.delete('CLAMBY_FAKE_EXIT')
      ENV.delete('CLAMBY_FAKE_STDOUT')
      FileUtils.rm_rf(@fake_dir) if @fake_dir
    end

    def good_path
      File.join(FIXTURES, 'safe.txt')
    end

    def special_path
      File.join(FIXTURES, 'safe (special).txt')
    end

    def missing_path
      File.join(FIXTURES, "not-here-#{rand(10e6).to_i}.txt")
    end

    # The EICAR antivirus test file: a harmless, industry-standard string that
    # every scanner detects. Built at runtime so no network access is needed and
    # the repository itself never contains a "detectable" file.
    EICAR = 'X5O!P%@AP[4\PZX54(P^)7CC)7}$' + 'EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*'

    def eicar_file
      file = Tempfile.new('eicar')
      file.binmode
      file.write(EICAR)
      file.close
      file
    end

    # Point each ClamAV executable at a symlink to test/fixtures/fake_clamav,
    # which records the executable name and arguments, prints +stdout+ (if
    # given) and exits with +exit_code+. Lets the tests check the exact command
    # line, output and every exit status without mocks or a real scan.
    def use_fake_clamav(exit_code: 0, stdout: nil)
      @fake_dir ||= Dir.mktmpdir('clamby')
      ENV['CLAMBY_FAKE_LOG'] = File.join(@fake_dir, 'calls')
      ENV['CLAMBY_FAKE_EXIT'] = exit_code.to_s
      ENV['CLAMBY_FAKE_STDOUT'] = stdout

      paths = Clamby::Command::EXECUTABLES.to_h do |name|
        link = File.join(@fake_dir, name)
        File.symlink(FAKE_CLAMAV, link) unless File.exist?(link)
        [:"executable_path_#{name}", link]
      end
      Clamby.configure(check: false, **paths)
    end

    # The executable name the fake ran as on its last run.
    def fake_executable
      fake_log.first
    end

    # The arguments the fake received on its last run.
    def fake_args
      fake_log.drop(1)
    end

    def fake_log
      File.readlines(ENV.fetch('CLAMBY_FAKE_LOG'), chomp: true)
    end
  end
end
