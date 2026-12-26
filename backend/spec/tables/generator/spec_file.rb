# frozen_string_literal: true

module SpecTables
  class SpecFile
    ITEMS = { '共通' => Hash, 'テスト' => Array }.freeze
    TYPES = { 'models' => :model, 'jobs' => :job }.freeze
    UNSUPPORTED = %w[controllers/ graphql/mutations/ graphql/types/].freeze

    def initialize(path, yaml)
      @path = path.to_s
      @yaml = yaml
    end

    def output_path = "spec/#{@path.delete_suffix('.yml')}_spec.rb"

    def source
      raise InvalidSpec, 'このクラスの仕様は生成できない' if @path.start_with?(*UNSUPPORTED)

      document = load
      groups = document.fetch('テスト', []).map { |items| MethodGroup.new(items) }
      check_groups(groups)
      render(document, groups)
    rescue InvalidSpec, Psych::Exception => e
      raise InvalidSpec, "spec/tables/#{@path}: #{e.message}"
    end

    private

    def load
      document = Psych.parse(@yaml) || raise(InvalidSpec, 'テストが無い')
      document.grep(Psych::Nodes::Mapping).each { |mapping| check_duplicated_keys(mapping) }
      Psych.safe_load(@yaml).tap { |document| SpecTables.check_items(document, ITEMS) }
    end

    def check_duplicated_keys(mapping)
      keys = mapping.children.each_slice(2).map { |key, _| key.value }
      duplicated = keys.tally.select { |_, count| count > 1 }.keys
      return if duplicated.empty?

      raise InvalidSpec, "#{mapping.start_line + 1} 行目からのマップに同じ名前が 2 つある: #{duplicated.join('、')}"
    end

    def check_groups(groups)
      raise InvalidSpec, 'テストが無い' if groups.empty?

      duplicated = groups.map(&:name).tally.select { |_, count| count > 1 }.keys
      raise InvalidSpec, "同じ describe が 2 つある:#{duplicated.join('、')}" if duplicated.any?
      return if groups.map { |group| group.target.described_class }.uniq.one?

      raise InvalidSpec, 'describe のクラスを 1 つに揃える'
    end

    def render(document, groups)
      tmpdir = SpecTables.nested_hashes(document).any? { |hash| hash.key?('tmpdir') }
      target = groups.first.target
      blocks = [*common(document, target, tmpdir), *groups.map(&:source)]

      <<~HEADER + "#{describe_line(target)}\n#{blocks.join("\n\n").indent(2)}\nend\n"
        # frozen_string_literal: true

        # GENERATED FROM spec/tables/#{@path} - DO NOT EDIT
        require 'rails_helper'
        #{"require 'tmpdir'\n" if tmpdir}
      HEADER
    end

    def describe_line(target)
      type = TYPES[@path.split('/').first]
      "RSpec.describe #{target.described_class}, :aggregate_failures#{", type: :#{type}" if type} do"
    end

    def common(document, target, tmpdir)
      [
        ('let(:tmpdir) { Pathname(Dir.mktmpdir) }' if tmpdir),
        SpecTables.before(common_mocks(document.fetch('共通', {}), target)),
        ('after { FileUtils.remove_entry(tmpdir) }' if tmpdir)
      ].compact
    end

    def common_mocks(items, target)
      SpecTables.check_items(items, { 'mock' => Array })
      values = ValueSource.new(nil)
      items.fetch('mock', []).map do |entry|
        mock = Mock.new(entry, target, values)
        if mock.instance? || SpecTables.mock_instances(entry).any?
          raise InvalidSpec, "共通に書けるのは、クラスかモジュールの関数の mock だけ: #{mock.name}"
        end

        mock.setup
      end
    end
  end
end
