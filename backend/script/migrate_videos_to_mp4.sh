#!/usr/bin/env bash
# 使い捨ての移行スクリプト。
# <動画ディレクトリ>/<タイトル>/ の source.* と thumbnail.* から source.mp4 と thumbnail.jpg を作る。
# 詰め替えで落ちる字幕などを失わないように、元のファイルは消さない。
#
# backend と worker を止めてから、リポジトリのルートで実行する:
#   docker compose run --build --rm backend script/migrate_videos_to_mp4.sh public/videos

set -u
shopt -s nullglob
unset CDPATH

if [[ $# -ne 1 || ! -d $1 ]]; then
  echo "使い方: $0 <動画ディレクトリ>" >&2
  exit 2
fi

base=${1%/}
root=$(cd -- "$1" && pwd) || exit 2

tmp_source=.migrate-source.mp4
tmp_thumbnail=.migrate-thumbnail.jpg

# 作業中のタイトルのディレクトリに cd しているので、相対パスで消せる
cleanup() {
  [[ $PWD == "$root" ]] || rm -f -- "$tmp_source" "$tmp_thumbnail"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

migrated=()
failed=()
removable=()

# $1 で始まる通常ファイルを found に入れる
find_files() {
  local file
  found=()
  for file in "$1".*; do
    [[ -f $file ]] && found+=("$file")
  done
}

# 失敗したら理由を reason に入れる。
# タイトル中の % や : を ffmpeg がパターンやプロトコルと解釈しないように、パスは相対で渡す
run_ffmpeg() {
  local output
  output=$(ffmpeg -nostdin -hide_banner -loglevel error -y "$@" 2>&1) && return 0
  reason="ffmpeg が失敗: ${output##*$'\n'}"
  return 1
}

# カレントディレクトリの動画を移行する。
# 失敗した動画のディレクトリを変えないように、両方の一時ファイルができてから mv する
migrate() {
  local video='' thumbnail=''
  reason=''

  if [[ ! -f source.mp4 ]]; then
    find_files source
    if [[ ${#found[@]} -ne 1 ]]; then
      reason="source.* が ${#found[@]} 個ある"
      return 1
    fi
    video=${found[0]}
  fi

  if [[ ! -f thumbnail.jpg ]]; then
    find_files thumbnail
    if [[ ${#found[@]} -gt 1 ]]; then
      reason="thumbnail.* が ${#found[@]} 個ある"
      return 1
    fi
    thumbnail=${found[0]-}
  fi

  if [[ -n $video ]]; then
    # 0:V は添付のカバー画像を除いた映像
    run_ffmpeg -i "./$video" -map 0:V -map '0:a?' -c copy -f mp4 "$tmp_source" || return 1
  fi

  if [[ -n $thumbnail ]]; then
    case ${thumbnail##*.} in
      [jJ][pP][gG] | [jJ][pP][eE][gG])
        cp -- "$thumbnail" "$tmp_thumbnail" || { reason='サムネイルのコピーに失敗'; return 1; }
        ;;
      *)
        run_ffmpeg -i "./$thumbnail" -frames:v 1 -c:v mjpeg -f image2 -update 1 "$tmp_thumbnail" || return 1
        ;;
    esac
  fi

  if [[ -n $video ]]; then
    mv -f -- "$tmp_source" source.mp4 || { reason='source.mp4 への mv に失敗'; return 1; }
  fi
  if [[ -n $thumbnail ]]; then
    mv -f -- "$tmp_thumbnail" thumbnail.jpg || { reason='thumbnail.jpg への mv に失敗'; return 1; }
  fi

  [[ -z $video && -z $thumbnail ]] && return 0
  migrated+=("$title")
  [[ -n $video ]] && removable+=("$base/$title/$video")
  [[ -n $thumbnail ]] && removable+=("$base/$title/$thumbnail")
  return 0
}

cd -- "$root" || exit 2
for title in */; do
  title=${title%/}
  if ! cd -- "./$title"; then
    failed+=("$title: ディレクトリに入れない")
    continue
  fi
  if ! migrate; then
    failed+=("$title: $reason")
    cleanup
  fi
  cd -- "$root" || exit 2
done

print_list() {
  local heading=$1
  shift
  echo "$heading ($# 件)"
  [[ $# -eq 0 ]] || printf '  %s\n' "$@"
}

print_list '移行した動画' "${migrated[@]}"
print_list '失敗した動画' "${failed[@]}"
print_list '確認後に消してよい元ファイル' "${removable[@]}"

[[ ${#failed[@]} -eq 0 ]]
