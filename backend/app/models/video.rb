# == Schema Information
#
# Table name: videos
#
#  id         :bigint           not null, primary key
#  title      :string(255)      not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
# Indexes
#
#  index_videos_on_title  (title) UNIQUE
#
class Video < ApplicationRecord
  has_many :tag_video_relations, dependent: :destroy
  has_many :tags, through: :tag_video_relations

  # title はディレクトリ名でもあるため、変えるとファイルを見失う
  attr_readonly :title

  # title をそのままディレクトリ名に使うため、root の外や root 直下の作業用ディレクトリを指す title を受け付けないようにしている
  validates :title, presence: true, uniqueness: true
  validates :title, format: { without: %r{/} }
  validates :title, format: { without: /\A\./ }

  # 手で置いたディレクトリを登録し、手で消したディレクトリの動画を消す
  def self.import
    titles = VideoDirectory.titles

    where.not(title: titles).destroy_all
    titles.each { |title| find_or_create_by!(title: title) }
  end

  def directory
    VideoDirectory.new(title)
  end

  def video_path
    existing_file_path(VideoDirectory::SOURCE_NAME)
  end

  def m3u8_path
    existing_file_path(VideoDirectory::HLS_DIR, VideoDirectory::PLAYLIST_NAME)
  end

  def thumbnail_path
    existing_file_path(VideoDirectory::THUMBNAIL_NAME)
  end

  private

  def existing_file_path(*names)
    return unless directory.file?(*names)

    Rails.application.routes.url_helpers.video_file_path(File.join(title, *names))
  end
end
