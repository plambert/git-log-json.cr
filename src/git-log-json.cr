require "json"

require "./formatter"
require "./log_entry"

class Git::JSONLog
  alias OutputFormat = Formatter::OutputFormat

  VERSION        = {{ `grep '^version:' shard.yml | awk '{print $2}'`.stringify }}
  GIT_SUBCOMMAND = "log"
  GIT_ARGS       = %w{--full-history --simplify-merges --log-size}
  GIT_FIELDS     = [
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
    {name: "parents_list", field: "%P"},
    {name: "sanitized_filename_from_subject", field: "%f"},
    {name: "subject", field: "%s"},
    {name: "notes", field: "%N"},
    {name: "body", field: "%b"},
  ]

  property gitbin : String = "git"
  property working_directory : String? = nil
  property git_dir : String? = nil
  property format : OutputFormat = OutputFormat::Lines
  property output_file : String? = nil
  property limit : Int32? = nil
  property? verbose = false
  property? pretty = STDOUT.tty?
  property? streaming = true
  property? reverse_order = false
  property? include_file_name_status = true
  property delimiter : String do
    generate_random_delimiter
  end
  property show_format_string : Bool | String = false
  property show_git_command : Bool | String = false
  property git_order_argument : String = "--date-order"
  property git_arguments : Array(String) = GIT_ARGS

  # property user_arguments : Array(String) = [] of String

  def initialize(opts = ARGV.dup)
    while opt = opts.shift?
      case opt
      when "--help", "-h"
        raise ArgumentError.new "#{opt}: help not defined"
      when "--version"
        STDOUT.puts "#{PROGRAM_NAME} version #{VERSION}"
        exit
      when "--name-status", "--with-files"
        @include_file_name_status = true
      when "--no-name-status", "--without-files"
        @include_file_name_status = false
      when "--all"
        @git_arguments << opt
      when "--date-order", "--author-date-order", "--topo-order"
        @git_order_argument = opt
      when "--reverse"
        @reverse_order = true
      when "--no-reverse"
        @reverse_order = false
      when "--delimiter"
        @delimiter = "\n" + opts.shift + "\n"
      when "--delimiter-raw"
        @delimiter = opts.shift
      when "--show-format-string", "--format-string"
        @show_format_string = true
        raise ArgumentError.new "cannot have both #{opt} and --show-git-command" if @show_git_command
      when %r{^--show-format-string=(.*)}, %r{^--format-string=(.*)}
        @show_format_string = true
        @delimiter = $1
        raise ArgumentError.new "cannot have both #{opt} and --show-git-command" if @show_git_command
      when "--show-git-command"
        @show_git_command = true
        raise ArgumentError.new "cannot have both #{opt} and --show-format-string" if @show_format_string
      when "--pretty"
        @pretty = true
      when "--no-pretty"
        @pretty = false
      when "-n", "--limit", "--max-count"
        @limit = opts.shift?.try(&.to_i?) || raise ArgumentError.new "#{opt}: expected an integer argument"
      when %r{^-(\d+)$}
        @limit = $1.to_i
      when "--git"
        @gitbin = opts.shift? || raise ArgumentError.new "#{opt}: expected an argument"
      when "--streaming"
        @streaming = true
      when "--no-streaming"
        @streaming = false
      when "--lines", "-L"
        @format = OutputFormat::Lines
      when "--array", "-A"
        @format = OutputFormat::Array
      when "--object", "-O"
        @format = OutputFormat::Object
      when "--output", "-o"
        @output_file = opts.shift? || raise ArgumentError.new "#{opt}: expected an argument"
        @output_file = nil if @output_file == "-"
      when "--verbose", "-v"
        @verbose = true
      when "-C"
        @working_directory = opts.shift
      when "--git-dir"
        @git_dir = opts.shift
      when "--quiet", "-q"
        @verbose = false
      when "--"
        @git_arguments = opts.dup
        opts.clear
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

  private def log_format_string(delimiter)
    String.build do |str|
      GIT_FIELDS.each do |field_definition|
        str << field_definition[:name]
        str << ':'
        str << field_definition[:field]
        str << delimiter.gsub("\n", "%n")
      end
    end
  end

  private def generate_random_delimiter : String
    "\n" + Random.new.urlsafe_base64(32) + "\n" # 32 random bytes, base64 encoded
  end

  def git_command_arguments : Array(String)
    fmt = log_format_string delimiter
    args = [] of String
    if wd = @working_directory
      args << "-C"
      args << wd
    end
    if gd = @git_dir
      args << "--git-dir"
      args << gd
    end
    args << GIT_SUBCOMMAND
    args += @git_arguments
    args << @git_order_argument
    args << "--name-status" if @include_file_name_status
    args << "--reverse" if @reverse_order
    args += ["--max-count", @limit.to_s] if @limit
    args << "--pretty=tformat:#{fmt}"
    args
  end

  def git_log(&)
    args = git_command_arguments

    Process.run @gitbin, args: args, error: STDERR, input: Process::Redirect::Close do |git|
      entry : LogEntry? = nil
      while line = git.output.gets(chomp: true)
        case line
        when %r{^\s*$}
          # do nothing
        when %r{^log size (\d+)}
          yield entry if entry
          buffer = Bytes.new $1.to_i
          git.output.read_fully buffer
          entry = LogEntry.from buffer, delimiter
        when %r{^([ABDMTUXBCR])(\d*)\t(.*?)(?:\t(.*))?$}
          raise RuntimeError.new "found file status entry before log size" unless entry
          op = FileStatus.from_char($1)
          pct = $2.try(&.to_i?)
          file = $3
          target = $4?
          entry.files[file] = FileEntry.new op: op, pct: pct, file: file, target: target
        end
      end
      yield entry if entry
      # entries << entry if entry
    end
  end

  def git_log
    entries = [] of LogEntry
    git_log do |entry|
      entries << entry
    end
    entries
  end

  def run
    if @show_format_string
      format_string = log_format_string delimiter
      puts format_string.inspect
      exit
    end
    if @show_git_command
      STDOUT << @gitbin
      git_command_arguments.each do |arg|
        STDOUT << ' '
        if arg =~ %r{^[A-Za-z0-9_=\-:+.,]+$}
          STDOUT << arg
        else
          STDOUT << arg.inspect
        end
      end
      STDOUT << '\n'
      exit
    end
    formatter = Git::Formatter.new(@format, @output_file, @pretty)
    if @streaming
      formatter.start
      git_log do |entry|
        STDERR << '.' if @verbose
        formatter.write entry
      end
      formatter.finish
      STDERR << '\n' if @verbose
    else
      entries = git_log
      formatter.write entries
    end
  end
end

cli = Git::JSONLog.new
cli.run
