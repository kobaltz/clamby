require "open3"

module Clamby
  # Interface with the system. Builds and runs the command.
  class Command
    EXECUTABLES = %w(clamscan clamdscan freshclam)

    # Array containing the complete command line.
    attr_accessor :command

    # Process::Status of the last #run_and_capture (nil if it could not start).
    attr_reader :status

    # Returns the appropriate scan executable, based on clamd being used.
    def self.scan_executable
      return 'clamdscan' if Clamby.config[:daemonize]
      return 'clamscan'
    end

    # $CHILD_STATUS maybe nil if the execution itself (not the client process)
    def self.scan_status
      $CHILD_STATUS && $CHILD_STATUS.exitstatus
    end

    # Perform a ClamAV scan on the given path.
    def self.scan(path)
      return nil unless file_exists?(path)

      # Always pass an absolute path: a relative name such as "--version" or
      # "--remove" would otherwise be parsed by ClamAV as an option.
      args = [File.expand_path(path), '--no-summary']

      if Clamby.config[:daemonize]
        args << '--fdpass' if Clamby.config[:fdpass]
        args << '--stream' if Clamby.config[:stream]
        args << '--reload' if Clamby.config[:reload]
      end

      args << "--database=#{Clamby.config[:datadir]}" if Clamby.config[:datadir]

      runner = new
      virus_type = nil

      if Clamby.config[:include_virus_type]
        # Opt-in: read clamscan's output to find the signature name. Open3 does
        # not set $CHILD_STATUS, so the status comes from the runner instead.
        output = runner.run_and_capture(scan_executable, *args)
        virus_type = parse_virus_type(output)
        status = runner.status && runner.status.exitstatus
      else
        runner.run scan_executable, *args
        status = scan_status
      end

      case status
      when 0
        return false
      when 1
        return true unless Clamby.config[:error_file_virus]

        raise Clamby::VirusDetected.new("VIRUS DETECTED on #{Time.now}: #{path}", path: path, virus_type: virus_type)
      else
        # 2 is a ClamAV error; anything else (127 = executable not found,
        # nil = killed by a signal) means the scan did not run either.
        if Clamby.config[:error_clamscan_client_error] && Clamby.config[:daemonize]
          raise Clamby::ClamscanClientError.new("Clamscan client error")
        end

        # Fail closed: an unscanned file is reported as a virus (legacy behavior).
        return true
      end
    end

    # Update the virus definitions.
    def self.freshclam
      args = []
      args << "--datadir=#{Clamby.config[:datadir]}" if Clamby.config[:datadir]
      # freshclam has its own config format; clamd.conf (config_file) breaks it.
      args << "--config-file=#{Clamby.config[:freshclam_config_file]}" if Clamby.config[:freshclam_config_file]
      new.run 'freshclam', *args
    end

    # Show the ClamAV version. Also acts as a quick check if ClamAV functions.
    def self.clamscan_version
      new.run scan_executable, '--version'
    end

    # Run the given commands via a system call, without a shell, so that
    # paths and config values are never interpreted by /bin/sh.
    # The executable must be one of the permitted ClamAV executables.
    # The arguments will be combined with default arguments if needed.
    # The arguments are sorted alphabetically before being passed to the system.
    #
    # Examples:
    #   run('clamscan', file, '--verbose')
    #   run('clamscan', '-V')
    def run(executable, *args)
      executable_full = build_command(executable, args)

      # The [cmd, argv0] form guarantees no shell even when there are no args.
      system([executable_full, executable_full], *command.drop(1), system_options)
    end

    # Like #run, but captures the output so it can be inspected, then echoes it
    # (stdout unless output_level is 'off', like #run). Returns the standard
    # output; the exit status is available from #status afterwards.
    def run_and_capture(executable, *args)
      executable_full = build_command(executable, args)

      begin
        # capture3 waits for both streams to close, so no output is lost.
        out, err, @status = Open3.capture3([executable_full, executable_full], *command.drop(1))
      rescue SystemCallError
        # The executable could not be started (e.g. not found). #run returns
        # nil in this case; a nil status is handled the same way by .scan.
        @status = nil
        return ''
      end

      $stdout.write(out) unless Clamby.config[:output_level] == 'off'
      $stderr.write(err)
      out
    end

    private

    # Sets #command (executable path, then sorted args) and returns the path.
    def build_command(executable, args)
      executable_full = executable_path(executable)
      self.command = (args | default_args(executable)).sort.unshift(executable_full)
      executable_full
    end

    def default_args(executable)
      args = []
      # config_file is a clamd.conf, which only clamdscan understands.
      args << "--config-file=#{Clamby.config[:config_file]}" if executable == "clamdscan" && Clamby.config[:config_file]
      args << '--quiet' if Clamby.config[:output_level] == 'low'
      args << '--verbose' if Clamby.config[:output_level] == 'high'
      args
    end

    # This applies to the `system` call itself; does not end up in the command.
    def system_options
      if Clamby.config[:output_level] == 'off'
        { out: File::NULL }
      else
        {}
      end
    end

    def executable_path(executable)
      raise "`#{executable}` is not permitted" unless EXECUTABLES.include?(executable)
      Clamby.config[:"executable_path_#{executable}"]
    end

    # Signature name from a "<path>: <signature> FOUND" line of clamscan or
    # clamdscan output, e.g. "Eicar-Test-Signature". Signature names have no
    # spaces, and the path may contain ": ", so match from the end of the line.
    def self.parse_virus_type(output)
      output[/ (\S+) FOUND$/, 1]
    end

    def self.file_exists?(path)
      return true if File.file?(path)

      if Clamby.config[:error_file_missing]
        raise Clamby::FileNotFound.new("File not found: #{path}")
      else
        puts "FILE NOT FOUND on #{Time.now}: #{path}"
        return false
      end
    end
  end
end
