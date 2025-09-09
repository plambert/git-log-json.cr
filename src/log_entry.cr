require "json"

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

  property! commit : String
  property! text : String
  property author : PersonEntry = PersonEntry.new
  property committer : PersonEntry = PersonEntry.new
  # property! author_name : String
  # property! author_email : String
  # property! author_time : Time
  # property! committer_name : String
  # property! committer_email : String
  # property! committer_time : Time
  property! ref_names : String
  property! parents : String
  property! sanitized_filename_from_subject : String
  property! subject : String
  property! notes : String
  property! body : String
  property files = {} of String => FileEntry

  def initialize
  end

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
end
