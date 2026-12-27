require 'fileutils'
require 'tempfile'

class Video
  include ActiveModel::Model
  include ActiveModel::Attributes
  include Video::Storage

  SOURCE_NAME = 'source.mp4'.freeze
  THUMBNAIL_NAME = 'thumbnail.jpg'.freeze
  HLS_DIR = 'hls'.freeze
  PLAYLIST_NAME = 'index.m3u8'.freeze
  UPLOAD_DIR = '.upload'.freeze

  attribute :title, :string
  attr_writer :source_file, :thumbnail_file

  # title をそのままディレクトリ名に使うため、root の外や root 直下の作業用ディレクトリを指す title を受け付けないようにしている
  validates :title, presence: true
  validates :title, format: { without: %r{/} }
  validates :title, format: { without: /\A\./ }
  # utf8mb4_bin は比較で末尾の空白を無視するため、"foo " を作ると "foo" の tag の関連まで消えてしまう。
  # 手で置いた既存のディレクトリが一覧から消えないように、作成するときだけ断る
  validates :title, format: { without: / \z/ }, on: :create
  validate :title_must_not_be_taken, on: :create
  validate :files_must_have_saved_extensions, on: :create

  class << self
    def root
      Rails.public_path.join('videos')
    end

    def all
      titles.map { |title| new(title: title) }
    end

    def find(title)
      video = new(title: title)
      raise ActiveRecord::RecordNotFound, "video not found: #{title}" unless video.valid? && video.persisted?

      video
    end

    def titles
      return [] unless root.directory?

      names = root.children.select(&:directory?).map { |dir| dir.basename.to_s }
      names.select { |title| new(title: title).valid? }.sort
    end

    # 受け取った動画を rename で root の下へ移せるように、root と同じ filesystem に作る
    def upload_tempfile
      FileUtils.mkdir_p(root.join(UPLOAD_DIR))
      Tempfile.new('upload', root.join(UPLOAD_DIR))
    end

    def create!(title:, source_file:, thumbnail_file:, tags:)
      new(title: title, source_file: source_file, thumbnail_file: thumbnail_file).validate!(:create)

      dir = root.join(title)
      TagVideoRelation.transaction do
        replace_relations(title, tags)
        move_files(dir, SOURCE_NAME => source_file, THUMBNAIL_NAME => thumbnail_file)
      rescue StandardError
        FileUtils.rm_rf(dir)
        raise
      end

      new(title: title)
    end

    # 動画のディレクトリを手で消すと関連だけが残り、同じ title で作り直すと一意制約で失敗するか古い tag が付くため
    def replace_relations(title, tags)
      TagVideoRelation.where(video_title: title).delete_all
      tags.each { |tag| TagVideoRelation.create!(tag: tag, video_title: title) }
    end

    def move_files(dir, files)
      FileUtils.mkdir_p(dir)
      files.each do |name, file|
        path = dir.join(name)
        FileUtils.mv(file.path, path)
        # Tempfile は所有者だけが読める権限で作られるため、umask どおりの権限に直す
        File.chmod(0o666 & ~File.umask, path)
      end
    end
  end

  def persisted?
    dir.directory?
  end

  def id
    title
  end

  def tags
    Tag.joins(:tag_video_relations).where(tag_video_relations: { video_title: title })
  end

  def destroy
    FileUtils.rm_rf(dir)
    TagVideoRelation.where(video_title: title).delete_all
  end

  private

  attr_reader :source_file, :thumbnail_file

  # title がほかの検証で不正なときは、root の外を見ないように調べない
  def title_must_not_be_taken
    return if errors.include?(:title)

    errors.add(:title, :taken) if dir.exist?
  end

  def files_must_have_saved_extensions
    checks = [[:source_file, source_file, SOURCE_NAME], [:thumbnail_file, thumbnail_file, THUMBNAIL_NAME]]
    checks.each do |attribute, file, name|
      extension = File.extname(name)
      next if File.extname(file.original_filename).casecmp?(extension)

      errors.add(attribute, "must be a #{extension} file")
    end
  end
end
