require "json"

class Git::JSONLog
  enum OutputFormat
    Stream
    Array
    Object
  end

  VERSION     = "0.1.0"
  GIT_COMMAND = %w{git log --date-order --full-history --name-status --log-size}
  GIT_FIELDS  = [
    {name: "commit", field: "%H"},
    {name: "author_name", field: "%aN"},
    {name: "author_email", field: "%aE"},
    {name: "author_time", field: "%at"},
    {name: "author_date_relative", field: "%ar"},
    {name: "author_date_iso8601", field: "%aI"},
    {name: "author_date_rfc2822", field: "%aD"},
    {name: "committer_name", field: "%cN"},
    {name: "committer_email", field: "%cE"},
    {name: "committer_time", field: "%ct"},
    {name: "committer_date_relative", field: "%cr"},
    {name: "committer_date_iso8601", field: "%cI"},
    {name: "committer_date_rfc2822", field: "%cD"},
    {name: "ref_names", field: "%D"},
    {name: "parents", field: "%P"},
    {name: "sanitized_filename_from_subject", field: "%f"},
    {name: "subject", field: "%s"},
    {name: "notes", field: "%N"},
    {name: "body", field: "%b"},
  ]
  GIT_STATUS_FLAGS = {
    "A" => "added",
    "C" => "copied",
    "D" => "deleted",
    "M" => "modified",
    "R" => "renamed",
    "T" => "type changed",
    "U" => "unmerged",
    "X" => "unknown",
    "B" => "broken",
  }
  GIT_OUTPUT_DELIMITER = "%n---+++---%n"

  property git : String = "git"
  property gitdir : Path = Path[Dir.current]
  property format : OutputFormat = OutputFormat::Stream
  property output_file : String? = nil
  property? verbose : Bool = false

  def initialize(opts = ARGV.dup)
    while opt = opts.shift?
      case opt
      when "--help", "-h"
        raise ArgumentError.new "#{opt}: help not defined"
      when "--git"
        @git = opts.shift? || raise ArgumentError.new "#{opt}: expected an argument"
      when "--stream", "--lines", "-S"
        @format = OutputFormat::Stream
      when "--array", "-A"
        @format = OutputFormat::Array
      when "--object", "-O"
        @format = OutputFormat::Object
      when "--output", "-o"
        @output_file = opts.shift? || raise ArgumentError.new "#{opt}: expected an argument"
        @output_file = nil if @output_file == "-"
      when "--verbose", "-v"
        @verbose = true
      when "--dir", "-C"
        @gitdir = Path[opts.shift]
      when "--quiet", "-q"
        @verbose = false
      else
        raise ArgumentError.new "#{opt}: unknown option"
      end
    end
  end

  def run
    # io = if @output_file
    #        File.open @output_file, "w"
    #      else
    #        STDOUT
    #      end

    # my $format=join("%n---%n", map { $_->{field} } (@$fields));
    fmt = GIT_FIELDS.map(&.[:field]).join(GIT_OUTPUT_DELIMITER)
    cmd = GIT_COMMAND[0]
    args = ["-C", @gitdir.to_s] + GIT_COMMAND[1..]
    args << "--pretty=tformat:#{fmt}"

    puts "+ #{cmd} #{args.join(" ")}"
    # Process.run @git, args: args
  end
end

cli = Git::JSONLog.new
cli.run
