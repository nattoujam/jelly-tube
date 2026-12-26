# frozen_string_literal: true

module SpecTables
  class FunctionCall
    ITEMS = { '関数' => String, '引数' => Array, 'キーワード引数' => Hash }.freeze
    CHAIN = /\A([A-Z][\w:]*[.#][^\s.#]+)((?:\.[^\s.#]+)+)\z/
    LINE_WIDTH = 85

    attr_reader :name

    def initialize(items, target, values)
      raise InvalidSpec, "関数が無い: #{items.inspect}" unless items.key?('関数')

      @name = items['関数']
      first, rest = CHAIN.match(@name)&.captures || [@name, '']
      @method_ref = MethodRef.parse(first)
      @chain = "#{@method_ref.name}#{rest}".split('.')
      @items = items
      @target = target
      @values = values
      check_chain
    end

    def owner = @method_ref.owner

    def method_name = @chain.last

    def instance? = @method_ref.instance?

    def chained? = @chain.many?

    def mocked_class
      owner if instance? && !@target.inherits?(owner)
    end

    def receiver = [first_receiver, *@chain[..-2]].join('.')

    def source
      raise InvalidSpec, "呼び出す相手が無い: #{@name}" if mocked_class

      "#{receiver}.#{method_name}#{"(#{arguments.join(', ')})" if arguments.any?}"
    end

    def with
      return unless @items.key?('引数') || @items.key?('キーワード引数')

      lines = wrap(arguments.presence || ['no_args'])
      lines.one? ? ".with(#{lines.first})" : ".with(\n#{lines.join(",\n").indent(2)}\n)"
    end

    private

    def check_chain
      raise InvalidSpec, "mock のインスタンスからは続けて呼べない: #{@name}" if mocked_class && chained?
    end

    def first_receiver
      return owner.name unless instance?

      mocked_class ? SpecTables.variable_name(mocked_class) : @target.receiver
    end

    def arguments
      arguments = @items.fetch('引数', []).map { |argument| @values.value(argument) }
      keywords = @items.fetch('キーワード引数', {})
      keywords.empty? ? arguments : [*arguments, @values.pairs(keywords)]
    end

    def wrap(arguments)
      lines = arguments.each_with_object([[]]) do |argument, rows|
        rows << [] if rows.last.any? && [*rows.last, argument].join(', ').size > LINE_WIDTH
        rows.last << argument
      end
      lines.map { |row| row.join(', ') }
    end
  end
end
