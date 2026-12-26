# frozen_string_literal: true

require 'open3'

module SpecTables
  class InvalidSpec < StandardError; end

  module_function

  def generate(root)
    sources = root.glob('spec/tables/**/*.yml').sort.to_h do |path|
      file = SpecFile.new(path.relative_path_from(root.join('spec/tables')), path.read)
      [root.join(file.output_path), file.source]
    end

    sources.each do |path, source|
      path.dirname.mkpath
      path.write(source)
    end
    autocorrect(root, sources.keys)
  end

  def autocorrect(root, paths)
    output, status = Open3.capture2e('bundle', 'exec', 'rubocop', '-A', '--fail-level', 'error',
                                     *paths.map(&:to_s), chdir: root.to_s)
    raise "rubocop が失敗した\n#{output}" unless status.success?
  end

  def constant(name)
    name.to_s.safe_constantize || raise(InvalidSpec, "クラスかモジュールが無い: #{name}")
  end

  def exception_name(name)
    klass = constant(name)
    raise InvalidSpec, "例外のクラスではない: #{name}" unless klass.is_a?(Class) && klass <= Exception

    klass.name
  end

  def factory(name)
    raise InvalidSpec, "factory が無い: #{name}" unless FactoryBot.factories.registered?(name)

    FactoryBot.factories.find(name)
  end

  def variable_name(klass)
    klass.name.underscore.tr('/', '_')
  end

  def nested_hashes(value)
    case value
    when Hash then [value, *value.values.flat_map { |child| nested_hashes(child) }]
    when Array then value.flat_map { |child| nested_hashes(child) }
    else []
    end
  end

  def mock_instances(value)
    names = nested_hashes(value).select { |hash| hash.keys == ['mock'] }.pluck('mock')
    names.grep(String).uniq.map { |name| constant(name) }
  end

  def let(name, expression)
    return "let(:#{name}) { #{expression} }" unless expression.include?("\n")

    "let(:#{name}) do\n#{expression.indent(2)}\nend"
  end

  def before(lines)
    return if lines.empty?

    source = lines.join("\n")
    source.include?("\n") ? "before do\n#{source.indent(2)}\nend" : "before { #{source} }"
  end

  def check_items(items, types)
    raise InvalidSpec, "マップで書く: #{items.inspect}" unless items.is_a?(Hash)

    unknown = items.keys - types.keys
    raise InvalidSpec, "使えない項目: #{unknown.join('、')}" if unknown.any?

    items.each { |name, value| check_type(name, value, types[name]) }
  end

  def check_type(name, value, type)
    raise InvalidSpec, "#{name} の書き方が違う: #{value.inspect}" if [value].grep(type).empty?
  end
end

require_relative 'generator/method_ref'
require_relative 'generator/value_source'
require_relative 'generator/function_call'
require_relative 'generator/mock'
require_relative 'generator/block'
require_relative 'generator/target'
require_relative 'generator/expectations'
require_relative 'generator/spec_case'
require_relative 'generator/method_group'
require_relative 'generator/spec_file'
