# frozen_string_literal: true

FactoryBot.define do
  factory :tag_video_relation do
    tag
    sequence(:video_title) { |n| "video#{n}" }
  end
end
