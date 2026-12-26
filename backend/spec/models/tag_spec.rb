# frozen_string_literal: true

# GENERATED FROM spec/tables/models/tag.yml - DO NOT EDIT
require 'rails_helper'

RSpec.describe Tag, :aggregate_failures, type: :model do
  describe '#save' do
    subject(:result) { tag.save }

    context '新しい name のとき' do
      let(:tag) { build(:tag, name: 'music') }

      specify do
        expect(result).to be(true)
        expect(tag.errors).to be_empty
      end
    end

    context '同じ name の tag があるとき' do
      let(:tag) { build(:tag, name: 'music') }

      before { create(:tag, name: 'music') }

      specify do
        expect(result).to be(false)
        expect(tag.errors).to be_of_kind(:name, :taken)
      end
    end
  end

  describe '#destroy' do
    subject(:result) { tag.destroy }

    context '動画との関連があるとき' do
      let(:tag) { create(:tag) }

      before do
        create(:tag_video_relation, tag: tag)
        create(:tag_video_relation, video_title: 'other')
      end

      specify do
        result
        expect(TagVideoRelation.where(tag: tag).count).to eq(0)
        expect(TagVideoRelation.where(video_title: 'other').count).to eq(1)
      end
    end
  end
end
