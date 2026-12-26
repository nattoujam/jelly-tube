# frozen_string_literal: true

module SpecTables
  class Block
    ARGUMENT = 'argument'

    def initialize(entries, target)
      @entries = entries
      @target = target
      @values = ValueSource.new(target.variable, block_argument: ARGUMENT)
    end

    def source
      lines = @entries.map { |entry| line(entry) }
      parameter = @values.block_argument_used? ? ARGUMENT : '*'
      return "->(#{parameter}) { #{lines.join} }" if lines.size < 2

      "lambda do |#{parameter}|\n#{lines.join("\n").indent(2)}\nend"
    end

    private

    def line(entry)
      return "raise #{SpecTables.exception_name(entry['例外'])}" if entry.is_a?(Hash) && entry.keys == ['例外']

      SpecTables.check_items(entry, FunctionCall::ITEMS)
      FunctionCall.new(entry, @target, @values).source
    end
  end
end
