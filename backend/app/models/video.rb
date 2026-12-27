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
  SOURCE_NAME = 'source.mp4'.freeze
  THUMBNAIL_NAME = 'thumbnail.jpg'.freeze
  HLS_DIR = 'hls'.freeze
  PLAYLIST_NAME = 'index.m3u8'.freeze
  UPLOAD_DIR = '.upload'.freeze

  has_many :tag_video_relations, dependent: :destroy
  has_many :tags, through: :tag_video_relations

  # アップロードされたファイル。手で置いたディレクトリを登録するときは渡さない
  attr_accessor :source_file, :thumbnail_file

  # title はディレクトリ名でもあるため、変えるとファイルを見失う
  attr_readonly :title

  # title をそのままディレクトリ名に使うため、root の外や root 直下の作業用ディレクトリを指す title を受け付けないようにしている
  validates :title, presence: true, uniqueness: true
  validates :title, format: { without: %r{/} }
  validates :title, format: { without: /\A\./ }
  validate :directory_must_not_exist, :files_must_have_saved_extensions, if: :source_file

  after_create :store_files, if: :source_file
  after_destroy_commit :remove_files

  class << self
    def root
      Rails.public_path.join('videos')
    end

    # 受け取った動画を rename で root の下へ移せるように、root と同じ filesystem に作る
    def upload_tempfile
      FileUtils.mkdir_p(root.join(UPLOAD_DIR))
      Tempfile.new('upload', root.join(UPLOAD_DIR))
    end

    # 手で置いたディレクトリを登録し、手で消したディレクトリの動画を消す
    def import
      titles = directory_titles
      # root のマウントが外れているときに、すべての動画と tag の関連を消さないため
      raise ActiveRecord::RecordNotFound, 'no video directories found' if titles.empty?

      find_each { |video| video.destroy! unless video.directory? }
      titles.each { |title| find_or_create_by!(title: title) }
    end

    private

    def directory_titles
      return [] unless root.directory?

      root.children.select(&:directory?).map { |dir| dir.basename.to_s }.reject { |title| title.start_with?('.') }
    end
  end

  def directory?
    dir.directory?
  end

  def source_path
    dir.join(SOURCE_NAME).to_s
  end

  def video_path
    existing_public_path(SOURCE_NAME)
  end

  def m3u8_path
    existing_public_path(HLS_DIR, PLAYLIST_NAME)
  end

  def thumbnail_path
    existing_public_path(THUMBNAIL_NAME)
  end

  # プレイリストの有無で配信できるかを判定しているため、ブロックには別のディレクトリを渡し、書き終えてから hls に rename する
  def store_hls!
    hls_dir = dir.join(HLS_DIR)
    work_dir = dir.join(".#{HLS_DIR}")
    FileUtils.rm_rf(work_dir)
    FileUtils.mkdir(work_dir)

    yield work_dir.to_s

    FileUtils.rm_rf(hls_dir)
    File.rename(work_dir, hls_dir)
  ensure
    FileUtils.rm_rf(work_dir) if work_dir
  end

  private

  # ファイルの読み書きと削除は、すべてこのパスの下で行う。
  # 検証を通っていない title がコードから渡っても、root やその外に及ばないように、ここでも確かめる
  def dir
    path = self.class.root.join(title)
    return path if path.parent == self.class.root

    raise ArgumentError, "not a directory directly under videos: #{title.inspect}"
  end

  def existing_public_path(*names)
    return unless dir.join(*names).file?

    segments = [self.class.root.relative_path_from(Rails.public_path).to_s, title, *names]
    "/#{segments.map { |segment| ERB::Util.url_encode(segment) }.join('/')}"
  end

  # title がほかの検証で不正なときは、root の外を見ないように調べない
  def directory_must_not_exist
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

  def store_files
    FileUtils.mkdir_p(dir)
    move_file(source_file, SOURCE_NAME)
    move_file(thumbnail_file, THUMBNAIL_NAME)
  rescue StandardError
    remove_files
    raise
  end

  def move_file(file, name)
    path = dir.join(name)
    FileUtils.mv(file.path, path)
    # Tempfile は所有者だけが読める権限で作られるため、umask どおりの権限に直す
    File.chmod(0o666 & ~File.umask, path)
  end

  def remove_files
    FileUtils.rm_rf(dir)
  end
end
