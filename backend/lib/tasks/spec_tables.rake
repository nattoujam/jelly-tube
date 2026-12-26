# frozen_string_literal: true

namespace :spec do
  desc 'spec/tables の仕様から RSpec を生成する'
  task generate: :environment do
    require Rails.root.join('spec/tables/generator')

    SpecTables.generate(Rails.root)
  rescue SpecTables::InvalidSpec => e
    abort e.message
  end
end
