require 'test_helper'

class Clamby::CommandTest < Clamby::TestCase
  # --- Real ClamAV ---

  def test_clamscan_version_succeeds
    assert_equal true, Clamby::Command.clamscan_version
  end

  def test_scans_special_filenames
    assert_equal false, Clamby::Command.scan(special_path)
  end

  # --- Missing files ---

  def test_raises_when_file_is_missing
    assert_raises(Clamby::FileNotFound) { Clamby::Command.scan(missing_path) }
  end

  def test_returns_nil_when_file_is_missing_and_configured
    Clamby.configure(error_file_missing: false)

    assert_output(/FILE NOT FOUND/) { assert_nil Clamby::Command.scan(missing_path) }
  end

  # --- Command line (fake executable records what it was given) ---

  def test_scan_command_by_default
    use_fake_clamav
    Clamby::Command.scan(good_path)

    assert_equal 'clamscan', fake_executable
    assert_equal ['--no-summary', good_path], fake_args
  end

  def test_scan_uses_clamdscan_when_daemonized
    use_fake_clamav
    Clamby.configure(daemonize: true)
    Clamby::Command.scan(good_path)

    assert_equal 'clamdscan', fake_executable
  end

  %w[fdpass stream reload].each do |option|
    define_method("test_#{option}_omitted_by_default") do
      use_fake_clamav
      Clamby.configure(daemonize: true)
      Clamby::Command.scan(good_path)

      refute_includes fake_args, "--#{option}"
    end

    define_method("test_#{option}_omitted_without_daemonize") do
      use_fake_clamav
      Clamby.configure(option.to_sym => true)
      Clamby::Command.scan(good_path)

      refute_includes fake_args, "--#{option}"
    end

    define_method("test_#{option}_passed_with_daemonize") do
      use_fake_clamav
      Clamby.configure(option.to_sym => true, daemonize: true)
      Clamby::Command.scan(good_path)

      assert_equal 'clamdscan', fake_executable
      assert_equal ["--#{option}", "--no-summary", good_path].sort, fake_args
    end
  end

  def test_config_file_omitted_by_default
    use_fake_clamav
    Clamby.configure(daemonize: true)
    Clamby::Command.scan(good_path)

    assert_empty fake_args.grep(/--config-file/)
  end

  def test_config_file_omitted_without_daemonize
    use_fake_clamav
    Clamby.configure(config_file: 'clamd.conf')
    Clamby::Command.scan(good_path)

    assert_empty fake_args.grep(/--config-file/)
  end

  def test_config_file_passed_with_daemonize
    use_fake_clamav
    Clamby.configure(config_file: 'clamd.conf', daemonize: true)
    Clamby::Command.scan(good_path)

    assert_includes fake_args, '--config-file=clamd.conf'
  end

  def test_output_level_low_passes_quiet
    use_fake_clamav
    Clamby.configure(output_level: 'low')
    Clamby::Command.scan(good_path)

    assert_includes fake_args, '--quiet'
  end

  def test_output_level_high_passes_verbose
    use_fake_clamav
    Clamby.configure(output_level: 'high')
    Clamby::Command.scan(good_path)

    assert_includes fake_args, '--verbose'
  end

  def test_datadir_passed_to_scan
    use_fake_clamav
    Clamby.configure(datadir: '/var/lib/clamav')
    Clamby::Command.scan(good_path)

    assert_includes fake_args, '--database=/var/lib/clamav'
  end

  def test_freshclam_command
    use_fake_clamav
    Clamby.update

    assert_equal 'freshclam', fake_executable
    assert_empty fake_args
  end

  def test_freshclam_passes_datadir
    use_fake_clamav
    Clamby.configure(datadir: '/var/lib/clamav')
    Clamby.update

    assert_equal ['--datadir=/var/lib/clamav'], fake_args
  end

  def test_clamdscan_version_check_passes_config_file
    use_fake_clamav
    Clamby.configure(config_file: 'clamd.conf', daemonize: true)
    Clamby::Command.clamscan_version

    assert_equal 'clamdscan', fake_executable
    assert_includes fake_args, '--config-file=clamd.conf'
  end

  # Issue #46: config_file is a clamd.conf; freshclam rejects its options.
  def test_freshclam_ignores_clamd_config_file
    use_fake_clamav
    Clamby.configure(config_file: 'clamd.conf', daemonize: true)
    Clamby.update

    assert_equal 'freshclam', fake_executable
    assert_empty fake_args
  end

  def test_freshclam_passes_freshclam_config_file
    use_fake_clamav
    Clamby.configure(config_file: 'clamd.conf', freshclam_config_file: 'freshclam.conf', daemonize: true)
    Clamby.update

    assert_equal ['--config-file=freshclam.conf'], fake_args
  end

  def test_freshclam_config_file_not_passed_to_scan
    use_fake_clamav
    Clamby.configure(freshclam_config_file: 'freshclam.conf', daemonize: true)
    Clamby::Command.scan(good_path)

    assert_empty fake_args.grep(/--config-file/)
  end

  def test_relative_path_is_passed_as_absolute
    use_fake_clamav
    Dir.chdir(File.dirname(good_path)) { Clamby::Command.scan('safe.txt') }

    assert_equal ['--no-summary', good_path], fake_args
  end

  def test_rejects_executables_that_are_not_clamav
    error = assert_raises(RuntimeError) { Clamby::Command.new.run('rm', '-rf', '/') }

    assert_match(/not permitted/, error.message)
  end

  # --- No shell: paths and config values reach ClamAV verbatim ---

  def test_shell_metacharacters_in_path_are_not_interpreted
    use_fake_clamav
    Dir.mktmpdir do |dir|
      marker = File.join(dir, 'pwned')
      path = File.join(dir, "a b'c\"$(touch pwned);`touch pwned`.txt")
      File.write(path, 'clean')

      # Run from inside +dir+ so a shell, if one were used, would create +marker+.
      Dir.chdir(dir) { Clamby::Command.scan(path) }

      assert_equal ['--no-summary', path], fake_args
      refute File.exist?(marker), 'shell command in the path was executed'
    end
  end

  def test_shell_metacharacters_in_config_are_not_interpreted
    use_fake_clamav
    Dir.mktmpdir do |dir|
      marker = File.join(dir, 'pwned')
      Clamby.configure(datadir: "/x; touch #{marker}", config_file: "$(touch #{marker})", daemonize: true)

      Clamby::Command.scan(good_path)

      assert_includes fake_args, "--database=/x; touch #{marker}"
      refute File.exist?(marker), 'shell command in the config was executed'
    end
  end

  # --- Exit statuses ---

  def test_exit_0_is_clean
    use_fake_clamav(exit_code: 0)

    assert_equal false, Clamby::Command.scan(good_path)
  end

  def test_exit_1_is_a_virus
    use_fake_clamav(exit_code: 1)

    assert_equal true, Clamby::Command.scan(good_path)
  end

  def test_exit_1_raises_when_configured
    use_fake_clamav(exit_code: 1)
    Clamby.configure(error_file_virus: true)

    assert_raises(Clamby::VirusDetected) { Clamby::Command.scan(good_path) }
  end

  def test_exit_2_fails_closed
    use_fake_clamav(exit_code: 2)

    assert_equal true, Clamby::Command.scan(good_path)
  end

  def test_exit_2_does_not_raise_virus_detected
    use_fake_clamav(exit_code: 2)
    Clamby.configure(error_file_virus: true)

    assert_equal true, Clamby::Command.scan(good_path)
  end

  def test_exit_2_raises_client_error_when_daemonized_and_configured
    use_fake_clamav(exit_code: 2)
    Clamby.configure(error_clamscan_client_error: true, daemonize: true)

    assert_raises(Clamby::ClamscanClientError) { Clamby::Command.scan(good_path) }
  end

  def test_exit_2_ignores_client_error_option_without_daemonize
    use_fake_clamav(exit_code: 2)
    Clamby.configure(error_clamscan_client_error: true)

    assert_equal true, Clamby::Command.scan(good_path)
  end

  # A scanner that could not run at all is an error, not a detection.
  def test_missing_executable_is_not_reported_as_virus_detected
    Clamby.configure(check: false, executable_path_clamscan: '/nonexistent/clamscan', error_file_virus: true)

    assert_equal true, Clamby::Command.scan(good_path)
  end

  def test_missing_executable_raises_client_error_when_daemonized_and_configured
    Clamby.configure(
      check: false,
      daemonize: true,
      error_clamscan_client_error: true,
      executable_path_clamdscan: '/nonexistent/clamdscan'
    )

    assert_raises(Clamby::ClamscanClientError) { Clamby::Command.scan(good_path) }
  end
end
