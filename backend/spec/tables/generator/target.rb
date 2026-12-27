# frozen_string_literal: true

module SpecTables
  class Target
    def initialize(method_ref)
      @method_ref = method_ref
    end

    def described_class = @method_ref.owner

    def label = "#{@method_ref.separator}#{@method_ref.name}"

    def variable
      SpecTables.variable_name(described_class) if @method_ref.instance?
    end

    def receiver = variable || 'described_class'

    def model? = described_class <= ActiveRecord::Base

    def inherits?(owner)
      (@method_ref.instance? ? described_class : described_class.singleton_class).ancestors.include?(owner)
    end

    def call(argument_names, block:)
      arguments = arguments(@method_ref.definition, argument_names.to_h { |name| [name, name] })
      arguments << '&block' if block
      "#{receiver}.#{@method_ref.name}#{"(#{arguments.join(', ')})" if arguments.any?}"
    end

    def build(attributes, values)
      return values.factory('build', described_class.model_name.singular, attributes) if model?
      # ActiveModel の initialize は引数の定義に属性の名前が出ないため、属性をそのままキーワードで渡す
      if described_class <= ActiveModel::API
        return "described_class.new#{"(#{values.pairs(attributes)})" if attributes.any?}"
      end

      expressions = attributes.transform_values { |value| values.value(value) }
      arguments = arguments(described_class.instance_method(:initialize), expressions)
      "described_class.new#{"(#{arguments.join(', ')})" if arguments.any?}"
    end

    private

    def arguments(definition, expressions)
      parameters = definition.parameters.map { |type, name| [type, name.to_s] }
      check_unknown(parameters, expressions.keys)
      check_missing(parameters, expressions.keys)

      types = parameters.to_h(&:reverse).merge(expressions.transform_values { :key }) { |_, declared, _| declared }
      types.filter_map { |name, type| argument(type, name, expressions[name]) if expressions.key?(name) }
    end

    def argument(type, name, expression)
      case type
      when :rest then "*#{expression}"
      when :key, :keyreq then "#{name}: #{expression}"
      else expression
      end
    end

    def check_unknown(parameters, names)
      return if parameters.any? { |type, _| type == :keyrest }

      unknown = names - names_of(parameters, :req, :opt, :rest, :key, :keyreq)
      raise InvalidSpec, "引数が無い: #{unknown.join('、')}" if unknown.any?
    end

    def check_missing(parameters, names)
      missing = names_of(parameters, :req, :keyreq) - names
      raise InvalidSpec, "引数が足りない: #{missing.join('、')}" if missing.any?

      omitted = names_of(parameters, :opt, :rest).drop_while { |name| names.include?(name) }
      raise InvalidSpec, "前の引数 #{omitted.first} を省けない" if omitted.intersect?(names)
    end

    def names_of(parameters, *types)
      parameters.select { |type, _| types.include?(type) }.map(&:last)
    end
  end
end
