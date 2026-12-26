# frozen_string_literal: true

module SpecTables
  class MethodGroup
    ITEMS = { 'describe' => String, 'ケース' => Array }.freeze

    attr_reader :name, :target

    def initialize(items)
      check_presence(items)
      @name = items['describe']
      @target = Target.new(MethodRef.parse(@name))
      @cases = items['ケース'].map { |spec_case| located(spec_case) { SpecCase.new(spec_case, @target) } }
      check_cases
    end

    def source
      first = @cases.first
      subject = "subject(:result) { #{located { @target.call(first.argument_names, block: first.block?) }} }"
      "describe '#{@target.label}' do\n#{[subject, *case_sources].join("\n\n").indent(2)}\nend"
    end

    private

    def check_presence(items)
      SpecTables.check_items(items, ITEMS)
      missing = ITEMS.keys.reject { |item| items[item].present? }
      raise InvalidSpec, "#{missing.join('、')}が無い: #{items.inspect.truncate(60)}" if missing.any?
    end

    def case_sources
      @cases.map do |spec_case|
        source = located('条件' => spec_case.condition) { spec_case.source }
        "context #{ValueSource.new(nil).value(spec_case.condition)} do\n#{source.indent(2)}\nend"
      end
    end

    def check_cases
      conditions = @cases.map(&:condition)
      raise InvalidSpec, "#{@name}: 条件が重なる" if conditions.uniq.size < conditions.size
      return if @cases.map { |spec_case| [spec_case.argument_names.sort, spec_case.block?] }.uniq.one?

      raise InvalidSpec, "#{@name}: 引数の名前とブロックの有無を、すべてのケースで揃える"
    end

    def located(items = nil)
      yield
    rescue InvalidSpec => e
      condition = items['条件'] if items.is_a?(Hash)
      raise InvalidSpec, [@name, condition, e.message].compact.join(': ')
    end
  end
end
