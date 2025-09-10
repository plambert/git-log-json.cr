require "json"
require "string_scanner"

record Git::FileEntry, op : Git::FileStatus, pct : Int32?, file : String, target : String? do
  include JSON::Serializable
end

enum Git::FileStatus
  Added
  Copied
  Deleted
  Modified
  Renamed
  TypeChanged
  Unmerged
  Unknown
  Broken

  def self.from_char(flag : String | Char) : self
    char = case flag
           in Char
             flag
           in String
             raise ArgumentError.new "#{flag.inspect}: expected file status flag to be a single character" if flag.size != 1
             flag[0]
           end
    case char
    when 'A' then Added
    when 'C' then Copied
    when 'D' then Deleted
    when 'M' then Modified
    when 'R' then Renamed
    when 'T' then TypeChanged
    when 'U' then Unmerged
    when 'X' then Unknown
    when 'B' then Broken
    else
      raise ArgumentError.new "#{char.inspect}: unknown file status flag"
    end
  end
end

class Git::PersonEntry
  include JSON::Serializable

  property name : String = ""
  property email : String = ""
  property time : Time = Time.unix(0)

  def initialize
  end

  def initialize(@name, @email, @time)
  end
end

# record Git::PersonEntry, name : String, email : String, time : Time

class Git::LogEntry
  include JSON::Serializable

  class ParseError < Exception
  end

  RawFields    = %w{commit author_name author_email author_time committer_name committer_email committer_time ref_names parents_list sanitized_filename_from_subject subject notes body}
  NormalFields = %w{commit author committer ref_names parents sanitized_filename_from_subject subject notes body}

  property! commit : String
  property! text : String
  property author : PersonEntry = PersonEntry.new
  property committer : PersonEntry = PersonEntry.new
  property! ref_names : String
  property parents : Array(String) = [] of String
  property! sanitized_filename_from_subject : String
  property! subject : String
  property! notes : String
  property! body : String
  property files = {} of String => FileEntry

  def initialize
  end

  {% begin %}
  def initialize(
    {% for field in NormalFields %}
      @{{field.id}},
    {% end %}
  )
  end
  {% end %}

  def filenames_by_op(op)
    @files.select do |file|
      file.op == op
    end
  end

  def filenames_added
    filenames_by_op "A"
  end

  def filenames
    @files.keys
  end

  def each_file(&)
    @files.each do |file|
      yield file.name
    end
  end

  def each_file_status(&)
    @files.each do |file|
      yield file
    end
  end

  def time
    author.time
  end

  def author_time
    author.time
  end

  def committer_time
    committer.time
  end

  def commit_time
    committer.time
  end

  def has_parent?(str)
    parents.includes? str
  end

  def parent?
    @parents[0]?
  end

  private def self.parse_time(str)
    Time.unix str.to_i64
  rescue e : ArgumentError
    if e.message =~ /Invalid Int64/
      raise ArgumentError.new "cannot parse time #{str.inspect}: #{e}"
    else
      raise e
    end
  rescue e : Time::Format::Error
    raise RuntimeError.new "#{str.inspect}: could not parse time: #{e}"
  end

  def self.from(buffer : Bytes, delim : String)
    self.from string: String.new(buffer), delim: delim
  end

  macro define_person(field)
    if {{field.id}}_name && {{field.id}}_email && {{field.id}}_time
      time = begin
        parse_time({{field.id}}_time)
      rescue e
        raise ParseError.new "could not parse time: #{e}"
      end
      {{field.id}} = PersonEntry.new name: {{field.id}}_name, email: {{field.id}}_email, time: time
    else
      raise RuntimeError.new "{{field.id}} doesn't have all variables defined"
    end
  end

  def self.from(string : String, delim : String)
    scan = StringScanner.new(string)
    scanned_fields = [] of {String, String}
    parents = [] of String

    # for each of the fields defined in the constant above, create a local variable
    # of type `String?`

    {% for field in RawFields %}
    {{field.id}} : String? = nil
    {% end %}

    # now scan through the text, looking for end of string, `"END"`, or any of the
    # above field names followed by a colon, and assign them to the same-named
    # variable when found
    {% begin %}
    loop do
      case scan
      when .eos?
        break
      # when .scan "END" + delim
      #   break
      {% for field in RawFields %}
      when .scan "{{field.id}}:"
        if scan.scan_until(delim)
          {{field.id}} = scan[0].chomp(delim)
          scanned_fields << { {{field.stringify}}, {{field.id}} }
        else
          raise RuntimeError.new "could not find delimiter #{delim.inspect} after \"{{field.id}}:\""
        end
      {% end %}
      else
        raise RuntimeError.new "unknown content at offset #{scan.offset}: #{scan.string[scan.offset, 20].inspect}"
      end
    end
    {% end %}

    missing = [] of String

    {% for field in RawFields %}
    missing << {{field.stringify}} unless {{field.id}}
    {% end %}

    unless missing.empty?
      count = if missing.size == 1
                "field"
              else
                "#{missing.size} fields"
              end
      raise RuntimeError.new "could not find #{count}: #{missing.join(", ")}"
    end

    begin
      define_person author
      define_person committer
    rescue e : ParseError
      raise ParseError.new "#{e}: #{scanned_fields}"
    end

    {% for field in RawFields %}
    {% if field.ends_with? "_list" %}
      {{ field.gsub(/_list$/, "").id }} = ({{field.id}} || "").split /\s+/
    {% end %}
    {% end %}
    # parents = if parents_list
    #             parents_list.split /\s+/
    #           else
    #             [] of String
    #           end
    # author = PersonEntry.new name: author_name, email: author_email, time: parse_time(author_time)
    # committer = PersonEntry.new name: committer_name, email: committer_email, time: parse_time(committer_time)

    {% begin %}
    self.new(
      {% for field in NormalFields %}
      {{field.id}},
      {% end %}
    )
    {% end %}
  end
end
