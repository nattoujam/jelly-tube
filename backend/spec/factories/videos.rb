# frozen_string_literal: true

FactoryBot.define do
  factory :video do
    sequence(:title) { |n| "video#{n}" }

    trait :tagged do
      tags { [association(:tag)] }
    end
  end
end
