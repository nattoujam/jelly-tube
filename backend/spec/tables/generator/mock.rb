# frozen_string_literal: true

module SpecTables
  class Mock
    ITEMS = FunctionCall::ITEMS.merge('戻り値' => Object, '例外' => String, 'ブロックに渡す' => Object).freeze

    def initialize(items, target, values)
      SpecTables.check_items(items, ITEMS)
      @call = FunctionCall.new(items, target, values)
      raise InvalidSpec, "#{name} の戻り値と例外は一緒に書けない" if items.key?('戻り値') && items.key?('例外')

      own = @call.owner == target.described_class && !@call.chained?
      raise InvalidSpec, "テストするクラス自身の関数は置き換えられない: #{name}" if own

      @items = items
      @values = values
    end

    def name = @call.name

    def instance? = @call.instance?

    def mocked_class = @call.mocked_class

    def setup
      "allow(#{@call.receiver}).to receive(:#{@call.method_name})#{@call.with}#{and_yield}#{and_return}"
    end

    private

    def and_yield
      ".and_yield(#{@values.value(@items['ブロックに渡す'])})" if @items.key?('ブロックに渡す')
    end

    def and_return
      if @items.key?('例外')
        ".and_raise(#{SpecTables.exception_name(@items['例外'])})"
      elsif @items.key?('戻り値')
        ".and_return(#{@values.value(@items['戻り値'])})"
      end
    end
  end
end
