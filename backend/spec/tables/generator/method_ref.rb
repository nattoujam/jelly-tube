# frozen_string_literal: true

module SpecTables
  MethodRef = Data.define(:owner, :separator, :name) do
    def self.parse(text)
      match = /\A([A-Z][\w:]*)([.#])([^\s.#]+)\z/.match(text.to_s)
      raise InvalidSpec, "「クラス.メソッド」か「クラス#メソッド」で書く: #{text}" unless match

      new(owner: SpecTables.constant(match[1]), separator: match[2], name: match[3].to_sym).tap(&:definition)
    end

    def instance? = separator == '#'

    def definition
      return owner.method(name) unless instance?

      define_model_attributes
      owner.instance_method(name)
    rescue NameError
      raise InvalidSpec, "メソッドが無い: #{owner}#{separator}#{name}"
    end

    private

    def define_model_attributes
      return if owner.method_defined?(name) || owner.private_method_defined?(name)

      owner.define_attribute_methods if owner <= ActiveRecord::Base
    end
  end
end
