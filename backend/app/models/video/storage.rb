class Video
  # public/videos の下での置き場所と、HLS に変換するときの作業ディレクトリを扱う
  module Storage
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
      FileUtils.rm_rf(work_dir)
    end

    private

    # インスタンスからのファイルの読み書きと削除は、すべてこのパスの下で行う。
    # 検証を通っていない title がコードから渡っても、root やその外に及ばないように、ここでも確かめる
    def dir
      path = self.class.root.join(title)
      unless path.parent == self.class.root
        raise ArgumentError, "not a directory directly under videos: #{title.inspect}"
      end

      path
    end

    def existing_public_path(*names)
      public_path(*names) if dir.join(*names).file?
    end

    def public_path(*names)
      segments = [self.class.root.relative_path_from(Rails.public_path).to_s, title, *names]
      "/#{segments.map { |segment| ERB::Util.url_encode(segment) }.join('/')}"
    end
  end
end
