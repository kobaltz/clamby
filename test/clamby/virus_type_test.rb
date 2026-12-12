require 'test_helper'

# Issue #41: the ClamAV signature name on VirusDetected, behind the opt-in
# :include_virus_type option.
class Clamby::VirusTypeTest < Clamby::TestCase
  FOUND = "/uploads/a: b.txt: Win.Test.EICAR_HDB-1 FOUND"

  def test_disabled_by_default
    assert_equal false, Clamby.config[:include_virus_type]
  end

  # --- Default (opt-out): unchanged behavior ---

  def test_virus_type_is_nil_when_not_enabled
    use_fake_clamav(exit_code: 1, stdout: FOUND)
    Clamby.configure(error_file_virus: true)

    error = assert_raises(Clamby::VirusDetected) { Clamby::Command.scan(good_path) }

    assert_nil error.virus_type
    assert_equal good_path, error.path
    assert_match(/\AVIRUS DETECTED on .*: #{Regexp.escape(good_path)}\z/, error.message)
  end

  def test_virus_detected_still_accepts_just_a_message
    error = Clamby::VirusDetected.new('custom message')

    assert_equal 'custom message', error.message
    assert_nil error.path
    assert_nil error.virus_type
    assert_raises(Clamby::VirusDetected) { raise Clamby::VirusDetected, 'custom message' }
  end

  # --- Opt-in ---

  def test_includes_virus_type_when_enabled
    use_fake_clamav(exit_code: 1, stdout: FOUND)
    Clamby.configure(error_file_virus: true, include_virus_type: true)

    error = assert_raises(Clamby::VirusDetected) { Clamby::Command.scan(good_path) }

    assert_equal 'Win.Test.EICAR_HDB-1', error.virus_type
    assert_equal good_path, error.path
    assert_match(/\AVIRUS DETECTED on .*: #{Regexp.escape(good_path)}\z/, error.message)
  end

  def test_enabled_returns_true_for_a_virus_without_error_file_virus
    use_fake_clamav(exit_code: 1, stdout: FOUND)
    Clamby.configure(include_virus_type: true)

    assert_equal true, Clamby::Command.scan(good_path)
  end

  def test_enabled_returns_false_for_a_clean_file
    use_fake_clamav(exit_code: 0, stdout: "#{good_path}: OK")
    Clamby.configure(include_virus_type: true)

    assert_equal false, Clamby::Command.scan(good_path)
  end

  def test_enabled_passes_the_same_command_line
    use_fake_clamav
    Clamby.configure(include_virus_type: true, daemonize: true, fdpass: true)
    Clamby::Command.scan(good_path)

    assert_equal 'clamdscan', fake_executable
    assert_equal ['--fdpass', '--no-summary', good_path], fake_args
  end

  def test_enabled_echoes_output
    use_fake_clamav(exit_code: 1, stdout: FOUND)
    Clamby.configure(include_virus_type: true, output_level: 'medium')

    assert_output("#{FOUND}\n") { Clamby::Command.scan(good_path) }
  end

  def test_enabled_hides_output_when_off
    use_fake_clamav(exit_code: 1, stdout: FOUND)
    Clamby.configure(include_virus_type: true, output_level: 'off')

    assert_output('') { Clamby::Command.scan(good_path) }
  end

  def test_enabled_exit_2_fails_closed
    use_fake_clamav(exit_code: 2)
    Clamby.configure(include_virus_type: true, error_file_virus: true)

    assert_equal true, Clamby::Command.scan(good_path)
  end

  def test_enabled_exit_2_raises_client_error_when_daemonized_and_configured
    use_fake_clamav(exit_code: 2)
    Clamby.configure(include_virus_type: true, error_clamscan_client_error: true, daemonize: true)

    assert_raises(Clamby::ClamscanClientError) { Clamby::Command.scan(good_path) }
  end

  def test_enabled_missing_executable_fails_closed
    Clamby.configure(
      include_virus_type: true,
      check: false,
      error_file_virus: true,
      executable_path_clamscan: '/nonexistent/clamscan'
    )

    assert_equal true, Clamby::Command.scan(good_path)
  end

  def test_parse_virus_type
    assert_equal 'Eicar-Test-Signature', Clamby::Command.parse_virus_type("/tmp/x: Eicar-Test-Signature FOUND\n")
    assert_equal 'Sanesecurity.Foxhole.Zip_fs1018.UNOFFICIAL',
                 Clamby::Command.parse_virus_type("stream: Sanesecurity.Foxhole.Zip_fs1018.UNOFFICIAL FOUND")
    assert_equal 'Win.Test.EICAR_HDB-1', Clamby::Command.parse_virus_type("Scanning...\n#{FOUND}\n")
    assert_nil Clamby::Command.parse_virus_type("/tmp/x: OK\n")
    assert_nil Clamby::Command.parse_virus_type('')
  end

  # --- Real ClamAV ---

  def test_real_scan_reports_eicar_signature
    Clamby.configure(include_virus_type: true, error_file_virus: true)

    error = assert_raises(Clamby::VirusDetected) { Clamby.virus?(eicar_file.path) }

    # The exact name depends on the definitions version, so don't pin it.
    assert_match(/eicar/i, error.virus_type)
  end
end
