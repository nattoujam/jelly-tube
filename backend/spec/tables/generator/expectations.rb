# frozen_string_literal: true

module SpecTables
  class Expectations
    OUTCOME_ITEMS = { '戻り値' => Object, '例外' => String }.freeze
    TARGET_ITEMS = OUTCOME_ITEMS.merge('エラー' => Hash).freeze
    FUNCTION_ITEMS = FunctionCall::ITEMS.merge(OUTCOME_ITEMS, '回数' => Integer).freeze
    RECORD_ITEMS = { 'DB' => String, '属性' => Hash, '件数' => Integer }.freeze
    SUBJECT_ITEMS = [*FunctionCall::ITEMS.keys, 'DB', '属性'].freeze
    EXCLUSIVE_ITEMS = [%w[例外 戻り値], %w[回数 戻り値], %w[回数 例外]].freeze

    def initialize(entries, target, values)
      raise InvalidSpec, '期待が無い' if entries.empty?

      entries.each { |entry| check(entry) }
      target_entries, @effects = entries.partition { |entry| items_for(entry) == TARGET_ITEMS }
      @outcome = merge(target_entries)
      @target = target
      @values = values
    end

    def counted_functions
      @effects.select { |entry| entry.key?('回数') }.pluck('関数').uniq
    end

    def lines
      effects = @effects.flat_map { |entry| entry.key?('DB') ? record(entry) : function(entry) }
      [*(outcome('result', @outcome).presence || 'result'), *errors, *effects]
    end

    private

    def items_for(entry)
      return RECORD_ITEMS if entry.try(:key?, 'DB')

      entry.try(:key?, '関数') ? FUNCTION_ITEMS : TARGET_ITEMS
    end

    def check(entry)
      SpecTables.check_items(entry, items_for(entry))
      raise InvalidSpec, "期待する値が無い: #{entry.inspect}" if (entry.keys - SUBJECT_ITEMS).empty?

      check_exclusive(entry)
    end

    def check_exclusive(entry)
      conflict = EXCLUSIVE_ITEMS.find { |items| (items - entry.keys).empty? }
      raise InvalidSpec, "一緒に書けない: #{conflict.join('、')}" if conflict
    end

    def merge(entries)
      merged = entries.reduce({}) do |result, entry|
        result.merge(entry) { |item, *| raise InvalidSpec, "期待に #{item} が 2 つある" }
      end
      check_exclusive(merged)
      merged
    end

    def outcome(expression, entry)
      return ["expect { #{expression} }.to raise_error(#{SpecTables.exception_name(entry['例外'])})"] if entry.key?('例外')

      entry.key?('戻り値') ? equality(expression, entry['戻り値']) : []
    end

    def equality(expression, value)
      return ["expect(#{expression}).to #{matcher(value)}"] unless value.is_a?(Array)

      ["expect(#{expression}.size).to eq(#{value.size})",
       *value.each_with_index.flat_map { |element, index| equality("#{expression}[#{index}]", element) }]
    end

    def matcher(value)
      case value
      when nil then 'be_nil'
      when true, false then "be(#{value})"
      else attributes?(value) ? "have_attributes(#{@values.pairs(value['属性'])})" : "eq(#{@values.value(value)})"
      end
    end

    def attributes?(value)
      value.is_a?(Hash) && value.keys == ['属性'] && value['属性'].is_a?(Hash) && value['属性'].any?
    end

    def errors
      return unless @outcome.key?('エラー')
      raise InvalidSpec, 'クラスメソッドには使えない項目: エラー' unless @target.variable

      errors = "expect(#{@target.variable}.errors)"
      return "#{errors}.to be_empty" if @outcome['エラー'].empty?

      @outcome['エラー'].flat_map do |attribute, types|
        Array(types).map { |type| "#{errors}.to be_of_kind(:#{attribute}, :#{type})" }
      end
    end

    def record(entry)
      attributes = entry.fetch('属性', {})
      raise InvalidSpec, "期待の属性に trait は使えない: #{entry['DB']}" if attributes.key?('trait')

      relation = ".where(#{@values.pairs(attributes)})" if attributes.any?
      "expect(#{SpecTables.factory(entry['DB']).build_class}#{relation}.count).to eq(#{entry['件数']})"
    end

    def function(entry)
      call = FunctionCall.new(entry, @target, @values)
      return outcome(call.source, entry) unless entry.key?('回数')

      count = entry['回数']
      received = "have_received(:#{call.method_name})#{call.with}"
      return "expect(#{call.receiver}).not_to #{received}" if count.zero?

      times = { 1 => 'once', 2 => 'twice' }.fetch(count, "exactly(#{count}).times")
      "expect(#{call.receiver}).to #{received}.#{times}"
    end
  end
end
