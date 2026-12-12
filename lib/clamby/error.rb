module Clamby
  class Error < StandardError; end

  class VirusDetected < Error
    # The scanned path, and the ClamAV signature name (e.g.
    # "Eicar-Test-Signature"). virus_type is only set when the
    # :include_virus_type option is enabled; otherwise it is nil.
    attr_reader :path, :virus_type

    def initialize(message = nil, path: nil, virus_type: nil)
      @path = path
      @virus_type = virus_type
      super(message)
    end
  end
  class ClamscanMissing < Error; end
  class ClamscanClientError < Error; end
  class FileNotFound < Error; end
end
