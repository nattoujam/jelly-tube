# frozen_string_literal: true

module SpecTables
  class SpecCase
    ITEMS = {
      '条件' => /とき\z/, '対象' => Hash, '事前' => Array, 'mock' => Array,
      '引数' => Hash, 'ブロック' => Array, '期待' => Array
    }.freeze
    RECORD_ITEMS = { 'DB' => String, '属性' => Hash }.freeze
    RESERVED_NAMES = %w[result tmpdir].freeze

    def initialize(items, target)
      SpecTables.check_items(items, ITEMS)
      @items = items
      @target = target
      @values = ValueSource.new(target.variable)
      @expectations = Expectations.new(items.fetch('期待', []), target, @values)
      @mocks = mocks
      check_combination
    end

    def condition = @items['条件']

    def argument_names = @items.fetch('引数', {}).keys

    def block? = @items.key?('ブロック')

    def source
      before = SpecTables.before([*setups, *@mocks.map(&:setup)])
      [lets.join("\n"), before, example].compact_blank.join("\n\n")
    end

    private

    def mocks
      written = @items.fetch('mock', []).map { |entry| Mock.new(entry, @target, @values) }
      counted = @expectations.counted_functions - written.map(&:name)
      written + counted.map { |name| Mock.new({ '関数' => name }, @target, @values) }
    end

    def check_combination
      raise InvalidSpec, '条件が無い' unless condition
      raise InvalidSpec, 'クラスメソッドには使えない項目: 対象' if @items.key?('対象') && !@target.variable
    end

    def lets
      definitions = [*target_let, *argument_lets, *block_let, *mock_lets]
      names = definitions.map(&:first)
      duplicated = names.select { |name| names.count(name) > 1 || RESERVED_NAMES.include?(name) }.uniq
      raise InvalidSpec, "名前が重なる: #{duplicated.join('、')}" if duplicated.any?

      definitions.map { |name, expression| SpecTables.let(name, expression) }
    end

    def target_let
      return [] unless @target.variable

      items = @items.fetch('対象', {})
      [[@target.variable, items.key?('DB') ? saved_target(items) : @target.build(items, @values)]]
    end

    def saved_target(items)
      record(items).tap do
        next if SpecTables.factory(items['DB']).build_class <= @target.described_class

        raise InvalidSpec, "対象の DB が #{@target.described_class} の factory ではない: #{items['DB']}"
      end
    end

    def argument_lets
      arguments = @items.fetch('引数', {}).map { |name, value| [name, @values.value(value)] }
      # { mock: Video } を引数 video に渡すときは、mock の let をそのまま渡せる
      arguments.reject { |name, expression| name == expression }
    end

    def block_let
      block? ? [['block', Block.new(@items['ブロック'], @target).source]] : []
    end

    def mock_lets
      passed = SpecTables.mock_instances(@items)
      unused = @mocks.filter_map(&:mocked_class) - passed
      raise InvalidSpec, "{ mock: #{unused.first} } が対象に渡っていない" if unused.any?

      passed.map { |klass| [SpecTables.variable_name(klass), "instance_double(#{klass})"] }
    end

    def setups
      @items.fetch('事前', []).map do |entry|
        next record(entry) if entry.try(:key?, 'DB')

        SpecTables.check_items(entry, FunctionCall::ITEMS)
        FunctionCall.new(entry, @target, @values).source
      end
    end

    def record(entry)
      SpecTables.check_items(entry, RECORD_ITEMS)
      @values.factory('create', entry['DB'], entry.fetch('属性', {}))
    end

    def example
      lines = @expectations.lines
      lines.one? ? "it { #{lines.first} }" : "specify do\n#{lines.join("\n").indent(2)}\nend"
    end
  end
end
