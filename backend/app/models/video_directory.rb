# public/videos の直下にある、動画 1 つ分のファイルを置くディレクトリ
class VideoDirectory
  class NotFound < StandardError; end
  class Invalid < StandardError; end

  SOURCE_NAME = 'source.mp4'.freeze
  THUMBNAIL_NAME = 'thumbnail.jpg'.freeze
  HLS_DIR = 'hls'.freeze
  PLAYLIST_NAME = 'index.m3u8'.freeze
  UPLOAD_DIR = '.upload'.freeze

  class << self
    def root
      Rails.public_path.join('videos')
    end

    # 1 つも無いときは、root のマウントが外れているおそれがあるため、空の配列ではなく例外にする
    def titles
      directories = root.directory? ? root.children.select(&:directory?) : []
      titles = directories.map { |path| path.basename.to_s }.reject { |title| title.start_with?('.') }
      raise NotFound, 'No video directories found' if titles.empty?

      titles
    end

    # 受け取った動画を rename で root の下へ移せるように、root と同じ filesystem に作る
    def upload_tempfile
      FileUtils.mkdir_p(root.join(UPLOAD_DIR))
      Tempfile.new('upload', root.join(UPLOAD_DIR))
    end
  end

  # 検証を通っていない title がコードから渡っても、読み書きや削除が root やその外に及ばないように、ここで確かめる
  def initialize(title)
    @path = self.class.root.join(title)
    return if @path.parent == self.class.root

    raise ArgumentError, "not a directory directly under videos: #{title.inspect}"
  end

  def file?(*names)
    @path.join(*names).file?
  end

  def source_path
    @path.join(SOURCE_NAME).to_s
  end

  def store(source_file, thumbnail_file)
    raise Invalid, "#{@path.basename} already exists" if @path.exist?

    check_extension(source_file, SOURCE_NAME)
    check_extension(thumbnail_file, THUMBNAIL_NAME)
    move_files(SOURCE_NAME => source_file, THUMBNAIL_NAME => thumbnail_file)
  end

  # プレイリストの有無で配信できるかを判定しているため、ブロックには別のディレクトリを渡し、書き終えてから hls に rename する
  def store_hls
    hls_dir = @path.join(HLS_DIR)
    work_dir = @path.join(".#{HLS_DIR}")
    FileUtils.rm_rf(work_dir)
    FileUtils.mkdir(work_dir)

    yield work_dir.to_s

    FileUtils.rm_rf(hls_dir)
    File.rename(work_dir, hls_dir)
  ensure
    FileUtils.rm_rf(work_dir)
  end

  def remove
    FileUtils.rm_rf(@path)
  end

  private

  def check_extension(file, name)
    extension = File.extname(name)
    return if File.extname(file.original_filename).casecmp?(extension)

    raise Invalid, "#{file.original_filename} is not a #{extension} file"
  end

  def move_files(files)
    FileUtils.mkdir_p(@path)
    files.each do |name, file|
      FileUtils.mv(file.path, @path.join(name))
      # Tempfile は所有者だけが読める権限で作られるため、umask どおりの権限に直す
      File.chmod(0o666 & ~File.umask, @path.join(name))
    end
  rescue StandardError
    remove
    raise
  end
end
