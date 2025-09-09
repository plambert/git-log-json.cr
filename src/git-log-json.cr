require "json"
require "./log_entry"

class Git::JSONLog
  enum OutputFormat
    Stream
    Array
    Object
  end

  VERSION    = "0.1.0"
  GIT_ARGS   = %w{log --date-order --full-history --name-status --log-size}
  GIT_FIELDS = [
    {name: "commit", field: "%H"},
    {name: "author_name", field: "%aN"},
    {name: "author_email", field: "%aE"},
    {name: "author_time", field: "%at"},
    # {name: "author_date_relative", field: "%ar"},
    # {name: "author_date_iso8601", field: "%aI"},
    # {name: "author_date_rfc2822", field: "%aD"},
    {name: "committer_name", field: "%cN"},
    {name: "committer_email", field: "%cE"},
    {name: "committer_time", field: "%ct"},
    # {name: "committer_date_relative", field: "%cr"},
    # {name: "committer_date_iso8601", field: "%cI"},
    # {name: "committer_date_rfc2822", field: "%cD"},
    {name: "ref_names", field: "%D"},
    {name: "parents", field: "%P"},
    {name: "sanitized_filename_from_subject", field: "%f"},
    {name: "subject", field: "%s"},
    {name: "notes", field: "%N"},
    {name: "body", field: "%b"},
  ]
  GIT_OUTPUT_DELIMITER = "---+++---"

  property gitbin : String = "git"
  property gitdir : Path = Path[Dir.current]
  property format : OutputFormat = OutputFormat::Stream
  property output_file : String? = nil
  property? verbose : Bool = false
  property limit : Int32? = nil

  def initialize(opts = ARGV.dup)
    while opt = opts.shift?
      case opt
      when "--help", "-h"
        raise ArgumentError.new "#{opt}: help not defined"
      when "-n", "--limit", "--max-count"
        @limit = opts.shift?.try(&.to_i?) || raise ArgumentError.new "#{opt}: expected an integer argument"
      when %r{^-(\d+)$}
        @limit = $1.to_i
      when "--git"
        @gitbin = opts.shift? || raise ArgumentError.new "#{opt}: expected an argument"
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

  private def parse_time(str)
    Time.unix str.to_i64
  rescue e : Time::Format::Error
    raise RuntimeError.new "#{str.inspect}: could not parse time: #{e}"
  end

  def run
    # my $format=join("%n---%n", map { $_->{field} } (@$fields));
    fmt = GIT_FIELDS.map(&.[:field]).join("%n" + GIT_OUTPUT_DELIMITER + "%n")
    args = ["-C", @gitdir.to_s] + GIT_ARGS
    args << "--pretty=tformat:#{fmt}"
    args += ["--max-count", @limit.to_s] if @limit

    # puts "+ #{@gitbin} #{args.join(" ")}"
    entries = [] of LogEntry
    Process.run @gitbin, args: args, error: STDERR, input: Process::Redirect::Close do |git|
      entry : LogEntry? = nil
      while line = git.output.gets(chomp: true)
        case line
        when /^\s*$/
          # do nothing
        when /^log size (\d+)/
          entries << entry if entry
          entry = LogEntry.new
          buffer = Bytes.new $1.to_i
          git.output.read_fully buffer
          String.new(buffer).split("\n" + GIT_OUTPUT_DELIMITER + "\n").map_with_index do |text, idx|
            case GIT_FIELDS[idx][:name]
            when "commit"
              entry.commit = text
            when "author_name"
              entry.author.name = text
            when "author_email"
              entry.author.email = text
            when "author_time"
              entry.author.time = parse_time(text)
              # when "author_date_relative"
              # when "author_date_iso8601"
              # when "author_date_rfc2822"
            when "committer_name"
              entry.committer.name = text
            when "committer_email"
              entry.committer.email = text
            when "committer_time"
              entry.committer.time = parse_time(text)
              # when "committer_date_relative"
              # when "committer_date_iso8601"
              # when "committer_date_rfc2822"
            when "ref_names"
              entry.ref_names = text
            when "parents"
              entry.parents = text
            when "sanitized_filename_from_subject"
              entry.sanitized_filename_from_subject = text
            when "subject"
              entry.subject = text
            when "notes"
              entry.notes = text
            when "body"
              entry.body = text
            else
              raise RuntimeError.new "#{GIT_FIELDS[idx][:name]}: unknown entry field"
            end
          end
        when %r{^([ABDMTUXBCR])(\d*)\t(.*?)(?:\t(.*))?$}
          raise RuntimeError.new "found file status entry before log size" unless entry
          op = FileStatus.from_char($1)
          pct = $2.try(&.to_i?)
          file = $3
          target = $4?
          entry.files[file] = FileEntry.new op: op, pct: pct, file: file, target: target
        end
      end
      entries << entry if entry
    end

    io = if file = @output_file
           File.open file, "w"
         else
           STDOUT
         end

    case @format
    in OutputFormat::Stream
      entries.each do |entry|
        entry.to_json(io)
        io << '\n'
      end
    in OutputFormat::Object
      io << "{"
      entries.each_with_index do |entry, idx|
        io << "," if idx > 0
        io << entry.commit.inspect
        io << ":"
        entry.to_json(io)
      end
      io << "}"
    in OutputFormat::Array
      io << "["
      entries.each_with_index do |entry, idx|
        io << "," if idx > 0
        entry.to_json(io)
      end
      io << "]"
    end
    io << '\n' if io == STDOUT
    io.close unless io == STDOUT
  end
end

cli = Git::JSONLog.new
cli.run
