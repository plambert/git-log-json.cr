require "./log_entry"

module Git::Formatter
  enum OutputFormat
    Lines
    Array
    Object
  end

  def self.new(type : OutputFormat, output_file, pretty : Bool)
    case type
    in OutputFormat::Lines
      JSONLinesFormatter.new(output_file, pretty)
    in OutputFormat::Array
      JSONArrayFormatter.new(output_file, pretty)
    in OutputFormat::Object
      JSONObjectFormatter.new(output_file, pretty)
    end
  end

  abstract class Base
    property io : IO do
      if file = @output_file
        File.open file, "w"
      else
        STDOUT
      end
    end

    property output_file : String | Path | Nil = nil
    property? pretty : Bool

    def initialize(@output_file = nil, @pretty = STDOUT.tty?)
    end

    def indent
      @pretty ? 2 : -1
    end

    abstract def start : Nil
    abstract def finish : Nil
    abstract def write(entry : LogEntry) : Nil
    abstract def add_entry(entry : LogEntry) : Nil
    abstract def write(entries : Array(LogEntry)) : Nil
  end

  class JSONLinesFormatter < Base
    @entries : Array(LogEntry) = [] of LogEntry

    def start : Nil
    end

    def finish : Nil
    end

    def write(entry : LogEntry) : Nil
      JSON.build(self.io, indent: self.indent) do |json|
        entry.to_json(json)
      end

      self.io << '\n'
    end

    def add_entry(entry : LogEntry) : Nil
      entries << entry
    end

    def write(entries : Array(LogEntry)) : Nil
      entries.each do |entry|
        write(entry)
      end
    end
  end

  class JSONArrayFormatter < Base
    @entries : Array(LogEntry) = [] of LogEntry
    property json : JSON::Builder do
      _json = JSON::Builder.new(self.io)
      _json.indent = self.indent
      _json
    end

    def start : Nil
      json.start_document
      json.start_array
    end

    def finish : Nil
      json.end_array
      json.end_document
    end

    def write(entry : LogEntry) : Nil
      entry.to_json(json)
    end

    def add_entry(entry : LogEntry) : Nil
      entries << entry
    end

    def write(entries : Array(LogEntry)) : Nil
      JSON.build(self.io, indent: self.indent) do |json|
        json.array do
          entries.each do |entry|
            entry.to_json(json)
          end
        end
      end
      # entries.to_json(self.io, indent: self.indent)
    end
  end

  class JSONObjectFormatter < Base
    @entries : Hash(String, LogEntry) = {} of String => LogEntry
    property json : JSON::Builder do
      _json = JSON::Builder.new(self.io)
      _json.indent = self.indent
      _json
    end

    def start : Nil
      json.start_document
      json.start_object
    end

    def finish : Nil
      json.end_object
      json.end_document
    end

    def write(entry : LogEntry) : Nil
      json.field entry.commit, entry
    end

    def add_entry(entry : LogEntry) : Nil
      entries[entry.commit] = entry
    end

    def write(entries : Array(LogEntry)) : Nil
      JSON.build(self.io, indent: self.indent) do |json|
        json.object do
          entries.each do |entry|
            json.field entry.commit, entry
          end
        end
      end
    end
  end
end
