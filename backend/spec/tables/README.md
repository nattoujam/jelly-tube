# テストの仕様

`app/` と `lib/` のクラスの仕様を、このディレクトリに YAML で書く。`spec/` の下の RSpec のファイルは、この仕様から生成する。

仕様に書くのは、条件と、値と、クラスや関数の名前だけで、Ruby の式は書かない。

- [ファイルの置き場所と生成](#ファイルの置き場所と生成)
- [仕様と RSpec の対応](#仕様と-rspec-の対応)
- [タグの一覧](#タグの一覧)
- [ファイルのタグ](#ファイルのタグ)
- [ケースのタグ](#ケースのタグ)
- [事前](#事前)
- [mock](#mock)
- [期待](#期待)
- [値の書き方](#値の書き方)
- [書けないもの](#書けないもの)
- [コミット時の検査とレビュー](#コミット時の検査とレビュー)

## ファイルの置き場所と生成

| 対象 | 仕様 | 生成される RSpec |
|---|---|---|
| `app/models/tag.rb` | `spec/tables/models/tag.yml` | `spec/models/tag_spec.rb` |
| `lib/error/graphql_error.rb` | `spec/tables/lib/error/graphql_error.yml` | `spec/lib/error/graphql_error_spec.rb` |

`backend/` で次を実行すると、すべての仕様から RSpec が生成される。

```bash
RAILS_ENV=test bin/rails spec:generate
```

`config/database.yml` が読む環境変数（`DB_HOST`、`DB_USERNAME`、`DB_PASSWORD`）を設定しておく。DB への接続が要るのは、ActiveRecord の model の属性を `describe` か `関数` に書いたときだけ。

- 仕様に誤りがあると、ファイルと関数と条件を示して失敗し、どのファイルも書き換えない
- 生成された RSpec には `# GENERATED FROM <仕様のパス> - DO NOT EDIT` の行が入る。手で編集しない
- 仕様ファイルを消したときは、生成された RSpec のファイルも手で消す

## 仕様と RSpec の対応

次の仕様は、

```yaml
テスト:
  - describe: Tag#save
    ケース:
      - 条件: 同じ name の tag があるとき
        対象: { name: music }
        事前:
          - DB: tag
            属性: { name: music }
        期待:
          - 戻り値: false
          - エラー: { name: taken }
```

次の RSpec になる。

```ruby
RSpec.describe Tag, :aggregate_failures, type: :model do
  describe '#save' do
    subject(:result) { tag.save }

    context '同じ name の tag があるとき' do
      let(:tag) { build(:tag, name: 'music') }

      before { create(:tag, name: 'music') }

      specify do
        expect(result).to be(false)
        expect(tag.errors).to be_of_kind(:name, :taken)
      end
    end
  end
end
```

| 仕様 | RSpec |
|---|---|
| `describe` | `describe` と `subject(:result)` |
| `条件` | `context` |
| `対象`、`引数`、`ブロック` | `let` |
| `事前`、`mock` | `before` |
| `期待` | `expect` |

生成物は [RSpec Style Guide](https://rspec.rubystyle.guide/) の形に従い、rubocop の自動修正（`rubocop -A`）を通した形になる。1 ケースの期待は 1 つの example に並び、1 行なら `it { ... }`、複数行なら `specify do ... end` になる。

## タグの一覧

| タグ | 意味 | 書く値 | 書く場所 |
|---|---|---|---|
| [`共通`](#共通) | すべてのケースに入る mock | マップ | ファイルの一番上 |
| [`テスト`](#テストdescribeケース条件) | テストする関数の並び | 配列 | ファイルの一番上 |
| [`describe`](#テストdescribeケース条件) | テストする関数 | 関数の名前 | `テスト` |
| [`ケース`](#テストdescribeケース条件) | その関数のケースの並び | 配列 | `テスト` |
| [`条件`](#テストdescribeケース条件) | ケースの前提を表す文 | 「とき」で終わる文字列 | `ケース` |
| [`引数`](#引数) | テストする関数に渡す値 | マップ（引数名: 値） | `ケース` |
| [`対象`](#対象) | 関数を呼ぶ相手のインスタンス | マップ（属性: 値）か `DB` | `ケース` |
| [`ブロック`](#ブロック) | テストする関数に渡すブロック | 配列 | `ケース` |
| [`事前`](#事前) | 呼ぶ前に整えておくこと | 配列 | `ケース` |
| [`mock`](#mock) | 置き換える関数 | 配列 | `共通`、`ケース` |
| [`期待`](#期待) | 確かめること | 配列 | `ケース` |

`事前`・`mock`・`ブロック`・`期待` の中に並べるものは、次のタグで始める。タグは、書いたものが何であるかを表す。準備なのか確かめることなのかは、並べる場所で決まる。

| タグ | 意味 | 一緒に書くタグ | 書く場所 |
|---|---|---|---|
| `関数` | 関数 | `引数`（値の配列）、`キーワード引数`（名前: 値） | `事前`、`mock`、`ブロック`、`期待` |
| `DB` | DB のレコード。factory の名前を書く | `属性`（属性: 値） | `対象`、`事前`、`期待` |

関数の名前は、`describe` でも `関数` でも次のように書く。継承した関数（`Tag#save` など）も書ける。

| 書き方 | 指すもの |
|---|---|
| `Video.find` | クラスかモジュールの関数 |
| `Video#destroy` | インスタンスの関数 |
| `Rails.cache.read` | 引数なしで呼んだ結果に、続けて呼ぶ関数。何段でも続けられる。`関数` にだけ書ける |

`引数` は、最後の関数に渡る。

一覧に無いタグや、存在しないクラス・関数・factory の名前を書くと、生成が失敗する。続けて呼ぶ関数の 2 つ目以降（`Rails.cache.read` の `read`）の間違いは、生成では見つからず、テストを流すと落ちる。

## ファイルのタグ

### `テスト`、`describe`、`ケース`、`条件`

`テスト` に、テストする関数（`describe`）とその `ケース` を並べる。`ケース` の 1 つ 1 つには、`条件` と `期待` が必須。

```yaml
- describe: Video.find
  ケース:
    - 条件: title のディレクトリが無いとき
      引数: { title: foo }
      期待:
        - 例外: ActiveRecord::RecordNotFound
```

```ruby
describe '.find' do
  subject(:result) { described_class.find(title) }

  context 'title のディレクトリが無いとき' do
    let(:title) { 'foo' }

    it { expect { result }.to raise_error(ActiveRecord::RecordNotFound) }
  end
end
```

- 1 つのファイルの `describe` は、すべて同じクラスにする。同じ関数の `describe` は 1 つにまとめる
- `条件` は、同じ `describe` の中で重ねない

### `共通`

`mock` を書くと、ファイルのすべてのケースに入る。書けるのは、クラスかモジュールの関数の mock だけ。

```yaml
共通:
  mock:
    - 関数: Rails.public_path
      戻り値: { tmpdir: . }
```

```ruby
let(:tmpdir) { Pathname(Dir.mktmpdir) }

before { allow(Rails).to receive(:public_path).and_return(tmpdir) }

after { FileUtils.remove_entry(tmpdir) }
```

`let(:tmpdir)` と `after` は、ファイルのどこかに `{ tmpdir: ... }` を書くと入る。

## ケースのタグ

### `引数`

テストする関数に渡す値を、定義の引数名で書く。書く順番は問わない。

```yaml
- describe: M3u8ConverterJob#perform
  ケース:
    - 条件: hls_time を渡したとき
      引数: { title: foo, hls_time: 5 }
```

```ruby
subject(:result) { m3u8_converter_job.perform(title, hls_time) }

context 'hls_time を渡したとき' do
  let(:m3u8_converter_job) { described_class.new }
  let(:title) { 'foo' }
  let(:hls_time) { 5 }
```

- キーワード引数は `title: title` の形で、可変長引数は配列で書いて `*names` の形で渡る
- 同じ `describe` のすべてのケースで、同じ引数名を書く

### `対象`

インスタンスの関数を呼ぶ相手を、属性で書く。DB に保存されたレコードのときは、`DB` で書く。省くと、属性なしで作られる。

| `describe` | YAML | RSpec |
|---|---|---|
| `Tag#save` | `対象: { name: music }` | `let(:tag) { build(:tag, name: 'music') }` |
| `Tag#save` | `対象: { DB: tag }` | `let(:tag) { create(:tag) }` |
| `Tag#save` | `対象: { DB: tag, 属性: { name: music } }` | `let(:tag) { create(:tag, name: 'music') }` |
| `Video#destroy` | `対象: { title: foo }` | `let(:video) { described_class.new('foo') }` |

- ActiveRecord の model は factory で作られる。`DB` を付けないと、DB には保存されない
- ほかのクラスでは、属性が `initialize` の引数になる
- `DB` には、テストするクラスの factory を書く

### `ブロック`

テストする関数に渡すブロックの中ですることを並べる。`関数` か `例外` を書く。使うときは、同じ `describe` のすべてのケースに書く。

| YAML | RSpec |
|---|---|
| `- { 関数: FileUtils.touch, 引数: [{ 参照: ブロックの引数, パス: index.m3u8 }] }` | `let(:block) { ->(argument) { FileUtils.touch(File.join(argument, 'index.m3u8')) } }` |
| `- 例外: RuntimeError` | `let(:block) { ->(*) { raise RuntimeError } }` |

ブロックは `subject` で `video.store_hls!(&block)` のように渡る。

## `事前`

テストする関数を呼ぶ前に整えておくことを並べる。書いた順に、`mock` より先に用意される。

```yaml
事前:
  - DB: tag_video_relation
    属性: { video_title: foo }
  - 関数: FileUtils.mkdir_p
    引数: [{ tmpdir: videos/foo }]
```

```ruby
before do
  create(:tag_video_relation, video_title: 'foo')
  FileUtils.mkdir_p(tmpdir.join('videos/foo'))
end
```

| 書くもの | YAML | RSpec |
|---|---|---|
| DB にあるレコード | `- DB: tag` | `create(:tag)` |
| 属性を決めたレコード | `- { DB: tag, 属性: { name: music } }` | `create(:tag, name: 'music')` |
| 先に呼んでおく関数 | `- { 関数: FileUtils.touch, 引数: [{ tmpdir: note.txt }] }` | `FileUtils.touch(tmpdir.join('note.txt'))` |

複雑なレコードは factory の trait として用意し、`属性: { trait: popular, name: music }` のように書く。`create(:tag, :popular, name: 'music')` になる。factory（`spec/factories/`）は生成しない。仕様と同じく、人が用意して保守する。

## `mock`

置き換える関数を並べる。

| 決めること | YAML | RSpec |
|---|---|---|
| 置き換えるだけ（`nil` を返す） | `- 関数: Video.titles` | `allow(Video).to receive(:titles)` |
| 返す値 | `- { 関数: Video.titles, 戻り値: [foo] }` | `allow(Video).to receive(:titles).and_return(['foo'])` |
| 受け取るはずの引数 | `- { 関数: Video.find, 引数: [foo] }` | `allow(Video).to receive(:find).with('foo')` |
| 受け取るはずのキーワード引数 | `- { 関数: Video.create!, キーワード引数: { title: foo } }` | `allow(Video).to receive(:create!).with(title: 'foo')` |
| 引数なしで呼ばれるはず | `- { 関数: Video.titles, 引数: [] }` | `allow(Video).to receive(:titles).with(no_args)` |
| 投げる例外 | `- { 関数: Video.find, 例外: ActiveRecord::RecordNotFound }` | `allow(Video).to receive(:find).and_raise(ActiveRecord::RecordNotFound)` |
| 続けて呼ぶ関数 | `- { 関数: Rails.cache.read, 引数: [foo], 戻り値: bar }` | `allow(Rails.cache).to receive(:read).with('foo').and_return('bar')` |
| 渡されたブロックを 1 回呼ぶ | `- { 関数: Video#store_hls!, ブロックに渡す: work }` | `allow(video).to receive(:store_hls!).and_yield('work')` |

`引数` を書くと、違う引数で呼ばれたときにテストが落ちる。省くと、どの引数でも受け取る。

置き換わる相手は、関数の書き方で決まる。

| 書き方 | 置き換わる相手 |
|---|---|
| `Video.find` | クラスかモジュール |
| `Video#store_hls!` | `{ mock: Video }` が指すインスタンス |
| `Kernel#system` | テストする関数を呼ぶ相手。テストするクラスが継承か include をしている関数のとき |
| `Rails.cache.read` | `Rails.cache` が返すオブジェクト。呼ぶたびに同じオブジェクトが返る関数のときだけ使える |

インスタンスの関数を置き換えるときは、`{ mock: <クラス> }` を別の mock の `戻り値` か、ケースの `引数` に書いて、コードに渡す。

```yaml
mock:
  - 関数: Video.find
    引数: [foo]
    戻り値: { mock: Video }
  - 関数: Video#source_path
    戻り値: foo/source.mp4
```

```ruby
let(:video) { instance_double(Video) }

before do
  allow(Video).to receive(:find).with('foo').and_return(video)
  allow(video).to receive(:source_path).and_return('foo/source.mp4')
end
```

`M3u8ConverterJob.set(wait: 60).perform_later(title)` のように、途中の関数に引数を渡すコードや、途中の関数が呼ぶたびに別のオブジェクトを返すコードも、同じように書く。

```yaml
mock:
  - 関数: M3u8ConverterJob.set
    キーワード引数: { wait: 60 }
    戻り値: { mock: ActiveJob::ConfiguredJob }
期待:
  - 関数: ActiveJob::ConfiguredJob#perform_later
    引数: [foo]
    回数: 1
```

```ruby
let(:active_job_configured_job) { instance_double(ActiveJob::ConfiguredJob) }

before do
  allow(M3u8ConverterJob).to receive(:set).with(wait: 60).and_return(active_job_configured_job)
  allow(active_job_configured_job).to receive(:perform_later)
end

specify do
  result
  expect(active_job_configured_job).to have_received(:perform_later).with('foo').once
end
```

テストするクラス自身の関数は置き換えられない。

## `期待`

確かめることを並べる。テストする関数の結果を最初に確かめ、`関数` と `DB` は書いた順に確かめる。

### テストする関数の結果

`関数` も `DB` も付けずに書く。

| 確かめること | YAML | RSpec |
|---|---|---|
| 返した値 | `- 戻り値: foo` | `expect(result).to eq('foo')` |
| 返した真偽値 | `- 戻り値: true` | `expect(result).to be(true)` |
| `nil` を返した | `- 戻り値: null` | `expect(result).to be_nil` |
| 返した配列 | `- 戻り値: [bar, foo]` | `expect(result.size).to eq(2)`<br>`expect(result[0]).to eq('bar')`<br>`expect(result[1]).to eq('foo')` |
| 返したオブジェクトの属性 | `- 戻り値: { 属性: { title: foo } }` | `expect(result).to have_attributes(title: 'foo')` |
| 返した配列の、要素の属性 | `- 戻り値: [{ 属性: { title: bar } }, { 属性: { title: foo } }]` | `expect(result.size).to eq(2)`<br>`expect(result[0]).to have_attributes(title: 'bar')`<br>`expect(result[1]).to have_attributes(title: 'foo')` |
| 投げた例外のクラス | `- 例外: ActiveRecord::RecordNotFound` | `expect { result }.to raise_error(ActiveRecord::RecordNotFound)` |
| validation のエラーが付いた | `- エラー: { name: taken }` | `expect(tag.errors).to be_of_kind(:name, :taken)` |
| validation のエラーが無い | `- エラー: {}` | `expect(tag.errors).to be_empty` |

- `例外` は、`戻り値` とは一緒に書けない
- `エラー` は、インスタンスの関数にだけ使える
- 結果を何も書かないときは、先に `result` の行が入り、関数が呼ばれる

### 呼んだ後の状態（`関数`）

テストする関数を呼んだ後に、書いた関数を呼んで、その結果を確かめる。

| 確かめること | YAML | RSpec |
|---|---|---|
| 関数が返す値 | `- { 関数: File.exist?, 引数: [{ tmpdir: videos/foo }], 戻り値: false }` | `expect(File.exist?(tmpdir.join('videos/foo'))).to be(false)` |
| 続けて呼ぶ関数が返す値 | `- { 関数: Rails.cache.exist?, 引数: [foo], 戻り値: true }` | `expect(Rails.cache.exist?('foo')).to be(true)` |
| 対象の関数が返す値 | `- { 関数: Video#can_streaming, 戻り値: true }` | `expect(video.can_streaming).to be(true)` |
| 関数が投げる例外 | `- { 関数: Video.find, 引数: [foo], 例外: ActiveRecord::RecordNotFound }` | `expect { described_class.find('foo') }.to raise_error(ActiveRecord::RecordNotFound)` |

### 呼ばれた回数（`関数` と `回数`）

テストする関数が、書いた関数を何回呼んだかを確かめる。

| 確かめること | YAML | RSpec |
|---|---|---|
| 書いた引数で 1 回呼んだ | `- { 関数: M3u8ConverterJob.perform_later, 引数: [foo], 回数: 1 }` | `expect(M3u8ConverterJob).to have_received(:perform_later).with('foo').once` |
| 引数を問わず 3 回呼んだ | `- { 関数: M3u8ConverterJob.perform_later, 回数: 3 }` | `expect(M3u8ConverterJob).to have_received(:perform_later).exactly(3).times` |
| 呼ばなかった | `- { 関数: M3u8ConverterJob.perform_later, 回数: 0 }` | `expect(M3u8ConverterJob).not_to have_received(:perform_later)` |

- `回数` を書いた関数は、`mock` に書かなくても、`nil` を返す mock に置き換わる
- 数えるのは、書いた引数での呼び出しだけ。違う引数での呼び出しも落としたいときは、`mock` にも `引数` を書く
- `回数` は、`戻り値`・`例外` とは一緒に書けない

### DB のレコード（`DB` と `件数`）

テストする関数を呼んだ後に、条件に合うレコードが何件あるかを確かめる。`件数` は必須。

| 確かめること | YAML | RSpec |
|---|---|---|
| 条件に合うレコードの件数 | `- { DB: tag_video_relation, 属性: { video_title: foo }, 件数: 1 }` | `expect(TagVideoRelation.where(video_title: 'foo').count).to eq(1)` |
| すべてのレコードの件数 | `- { DB: tag, 件数: 0 }` | `expect(Tag.count).to eq(0)` |

`属性` には、カラムか関連の名前を書く。factory の trait は使えない。

## 値の書き方

| 書くもの | YAML | Ruby |
|---|---|---|
| 文字列 | `foo` | `'foo'` |
| 数字の文字列 | `"9"` | `'9'` |
| 数値 | `9` | `9` |
| 真偽値 | `true` | `true` |
| `nil` | `null` | `nil` |
| 配列 | `[foo, 1]` | `['foo', 1]` |
| Hash。キーは Symbol になる | `{ name: foo }` | `{ name: 'foo' }` |
| そのケースの `対象` | `{ 参照: 対象 }` | `tag` |
| ブロックが受け取った値 | `{ 参照: ブロックの引数 }` | `argument` |
| ブロックが受け取ったディレクトリの下のパス | `{ 参照: ブロックの引数, パス: index.m3u8 }` | `File.join(argument, 'index.m3u8')` |
| クラスのインスタンスの mock | `{ mock: Video }` | `video` |
| ケースごとに作られる空のディレクトリ | `{ tmpdir: . }` | `tmpdir` |
| そのディレクトリの下のパス | `{ tmpdir: videos/foo }` | `tmpdir.join('videos/foo')` |

- `{ 参照: ブロックの引数 }` は、`ブロック` の中でだけ書ける
- `{ mock: <クラス> }` は、同じケースの中では同じものを指す

## 書けないもの

- graphql の mutation と type、controller のクラスの仕様
- `事前`・`ブロック`・`期待` で、途中の関数に引数を渡して続けて呼ぶもの（`Tag.where(name: 'music').order(:id)` など）
- 値としての Symbol と、日付や時刻のオブジェクト
- `mock` のブロックに 2 つ以上の値を渡すこと

## コミット時の検査とレビュー

- `backend/` の変更をコミットすると、pre-commit hook がコミットする仕様から RSpec を生成し直し、コミットする RSpec と差分があれば止める。生成が失敗したときも止める。リポジトリのルートで `git config core.hooksPath .githooks` を実行すると有効になる
- PR では、レビュアーは仕様ファイルの差分を読み、ケースが足りているかを判断する。仕様ファイルを置かないクラスがあってよいかも、レビュアーが判断する。生成された RSpec のファイルはレビューしない
