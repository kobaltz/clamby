require 'test_helper'

class ClambyTest < Clamby::TestCase
  # --- Real ClamAV: these need clamscan installed and freshclam run. ---

  def test_finds_clamscan
    assert_equal true, Clamby.scanner_exists?
  end

  def test_scans_clean_file_as_safe
    assert_equal true, Clamby.safe?(good_path)
    assert_equal false, Clamby.virus?(good_path)
  end

  def test_scans_eicar_file_as_dangerous
    dangerous = eicar_file.path

    Clamby.configure(error_file_virus: true)
    assert_raises(Clamby::VirusDetected) { Clamby.safe?(dangerous) }
    assert_raises(Clamby::VirusDetected) { Clamby.virus?(dangerous) }

    Clamby.configure(error_file_virus: false)
    assert_equal false, Clamby.safe?(dangerous)
    assert_equal true, Clamby.virus?(dangerous)
  end

  # Regression: a relative filename that looks like an option used to be read
  # by clamscan as one, so "--version" printed the version, exited 0, and an
  # infected file was reported as safe.
  def test_detects_virus_in_file_named_like_an_option
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, '--version'), EICAR)

      Dir.chdir(dir) do
        assert_equal false, Clamby.safe?('--version')
      end
    end
  end

  # --- No scanner needed. ---

  def test_missing_file_returns_nil_when_configured
    Clamby.configure(error_file_missing: false)

    assert_output(/FILE NOT FOUND/) do
      assert_nil Clamby.safe?(missing_path)
      assert_nil Clamby.virus?(missing_path)
    end
  end

  def test_missing_scanner_raises_by_default
    Clamby.configure(executable_path_clamscan: '/nonexistent/clamscan')

    assert_raises(Clamby::ClamscanMissing) { Clamby.virus?(good_path) }
  end

  def test_missing_scanner_returns_nil_when_configured
    Clamby.configure(executable_path_clamscan: '/nonexistent/clamscan', error_clamscan_missing: false)

    assert_nil Clamby.virus?(good_path)
    assert_nil Clamby.safe?(good_path)
  end

  def test_configure_does_not_mutate_its_argument
    opts = { silence_output: true }.freeze

    _, err = capture_io { Clamby.configure(opts) }

    assert_match(/deprecated/, err)
    assert_equal 'off', Clamby.config[:output_level]
  end

  def test_configure_ignores_unknown_keys
    Clamby.configure(not_a_real_option: true)

    refute Clamby.config.key?(:not_a_real_option)
  end

  {
    fdpass: false,
    stream: false,
    reload: false,
    freshclam_config_file: nil,
    error_clamscan_client_error: false,
    executable_path_clamscan: 'clamscan',
    executable_path_clamdscan: 'clamdscan',
    executable_path_freshclam: 'freshclam',
  }.each do |key, default|
    define_method("test_#{key}_defaults_to_#{default.inspect}") do
      default.nil? ? assert_nil(Clamby.config[key]) : assert_equal(default, Clamby.config[key])
    end

    define_method("test_#{key}_is_configurable") do
      value = default == false ? true : "/custom/path/#{default || 'file.conf'}"
      Clamby.configure(key => value)

      assert_equal value, Clamby.config[key]
    end
  end
end
