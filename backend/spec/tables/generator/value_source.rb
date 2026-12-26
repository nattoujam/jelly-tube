# frozen_string_literal: true

module SpecTables
  class ValueSource
    def initialize(target_variable, block_argument: nil)
      @target_variable = target_variable
      @block_argument = block_argument
      @block_argument_used = false
    end

    def block_argument_used? = @block_argument_used

    def value(value)
      case value
      when Hash then reference(value) || "{ #{pairs(value)} }"
      when Array then "[#{value.map { |element| value(element) }.join(', ')}]"
      when String then string(value)
      else value.inspect
      end
    end

    def pairs(hash)
      hash.map { |key, value| "#{key(key.to_s)}: #{value(value)}" }.join(', ')
    end

    def factory(strategy, name, attributes)
      SpecTables.factory(name)
      traits = Array(attributes['trait']).map { |trait| ":#{trait}" }
      attributes = attributes.except('trait')
      "#{strategy}(#{[":#{name}", *traits, pairs(attributes).presence].compact.join(', ')})"
    end

    private

    def reference(hash)
      case hash.to_a
      in [['参照', String => name], *rest] then variable(name, rest)
      in [['mock', String => name]] then SpecTables.variable_name(SpecTables.constant(name))
      in [['tmpdir', String => path]] then path == '.' ? 'tmpdir' : "tmpdir.join(#{relative_path(path)})"
      in [*, ['属性', _], *]
        raise InvalidSpec, "{ 属性: ... } は、期待の戻り値とその配列の要素にだけ、1 つ以上の属性で書ける: #{hash}"
      in [['参照' | 'mock' | 'tmpdir', _], *] then raise InvalidSpec, "参照の書き方が違う: #{hash}"
      else nil
      end
    end

    def variable(name, rest)
      case [name, rest]
      in ['対象', []] then @target_variable || raise(InvalidSpec, '参照できる対象が無い')
      in ['ブロックの引数', []] then block_argument
      in ['ブロックの引数', [['パス', String => path]]] then "File.join(#{block_argument}, #{relative_path(path)})"
      else raise InvalidSpec, "参照の書き方が違う: #{[name, *rest].join('、')}"
      end
    end

    def block_argument
      raise InvalidSpec, 'ブロックの引数は、ブロックの中でだけ参照できる' unless @block_argument

      @block_argument_used = true
      @block_argument
    end

    def relative_path(path)
      raise InvalidSpec, "ディレクトリの外は指せない: #{path}" if path.start_with?('/') || path.split('/').include?('..')

      string(path)
    end

    def key(name)
      name.match?(/\A[a-zA-Z_]\w*\z/) ? name : string(name)
    end

    def string(text)
      text.match?(/['\\[:cntrl:]]/) ? text.inspect : "'#{text}'"
    end
  end
end
