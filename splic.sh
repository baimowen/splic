#!/usr/bin/env bash
# author: baimowen
# date: 2026-08-02T17:49:03+08:00
# dependencies: ffmpeg, ffprobe

set -euo pipefail
# set -x

readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[0;33m'
readonly NC='\033[0m' # No Color

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }

parse_args() {
  IS_HORIZONTAL=false
  IS_VERTICAL=false
  IS_SCALE=false
  IS_FILL=false
  OUTPUT_PATH="$(dirname $0)/output.png"

  [ $# -lt 1 ] && { log_error "No option specified"; show_help; exit 1; }
  # [ "$1" == "--help" ] && { show_help; exit 0; }

  IMAGES=()
  local options=()
  # options=()

  while [ $# -gt 0 ]; do
    case "$1" in
      -o)
        options+=("$1")
        [ $# -lt 2 ] && { log_error "Option -o requires an argument."; show_help; exit 1; }
        [[ $2 =~ ^- ]] && { log_error "Option -o requires an argument, but got another option: $2"; show_help; exit 1; }
        options+=("$2")
        shift 2
        ;;
      -[hvsf]*) options+=("$1"); shift;;
      --help) show_help; exit 0;;
      -*) log_error "Invalid option: $1"; show_help; exit 1;;
      *) IMAGES+=("$1"); shift;;
    esac
  done

  set -- "${options[@]}"  # reset the position parameters

  [ "${#IMAGES[@]}" -lt 2 ] && { log_error "At least two inputs are required."; show_help; exit 1; }

  OPTIND=1
  while getopts "hvsfo:" opt >/dev/null 2>&1; do
    case "$opt" in
      h) IS_HORIZONTAL=true;;
      v) IS_VERTICAL=true;;
      s) IS_SCALE=true;;
      f) IS_FILL=true;;
      o)
        [ -z "$OPTARG" ] && { log_error "Option -o requires an argument."; show_help; exit 1; }
        OUTPUT_PATH="$OPTARG"
        ;;
      :) log_error "Option -$OPTARG requires an argument."; show_help; exit 1;;
      \?) log_error "Invalid option: -$OPTARG"; show_help; exit 1;;
    esac
  done

  shift $((OPTIND-1))

  if [[ "$IS_HORIZONTAL" == false && "$IS_VERTICAL" == false ]]; then
    log_error "Must specify the stitching direction, use -h/-v"
    show_help
    exit 1
  fi

  if [[ "$IS_HORIZONTAL" == true && "$IS_VERTICAL" == true ]]; then
    log_error "Only one stitching direction can be specified."
    show_help
    exit 1
  fi

  if [[ "$IS_FILL" == true && "$IS_SCALE" == true ]]; then
    log_error "Only one fill mode can be specified."
    show_help
    exit 1
  fi

  if [[ "$IS_FILL" == false && "$IS_SCALE" == false ]]; then
    IS_FILL=true  # default fill mode
  fi
}

checkout_ffmpeg() {
  local FFMPEG_HOME="${HOME}/.local/share/ffmpeg"
  local FFMPEG_URL="https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-linux64-gpl.tar.xz"
  local FFMPEG_PATH="${FFMPEG_HOME}/ffmpeg"
  local FFPROBE_PATH="${FFMPEG_HOME}/ffprobe"

  if ! command -v ffmpeg >/dev/null 2>&1 && ! command -v ffprobe >/dev/null 2>&1; then
    log_warn "ffmpeg and ffprobe not found at: $FFMPEG_PATH $FFPROBE_PATH"
    log_info "downloading ffmpeg from github releases..."
    if curl -fsSL "$FFMPEG_URL" | xz -dc | tar -xf -; then
      log_info "ffmpeg downloaded successfully!"
      mkdir -p ${FFMPEG_HOME}
      mv ffmpeg-master-latest-linux64-gpl/bin/ff{mpeg,probe} ${FFMPEG_HOME}
      log_info "cleaning up downloaded files"
      rm -rf ffmpeg-master-latest-linux64-gpl*
      declare -x PATH="$FFMPEG_HOME:$PATH"
    else
      log_error "ffmpeg download failed! Please manually download from: $FFMPEG_URL"
      exit 1
    fi
  fi
}

# get_dim() {
#   local dim="$1"
#   local file="$2"
#   ffprobe -v error -show_entries stream="$dim" -of default=noprint_wrappers=1:nokey=1 "$file"
#   # ffprobe -v error -show_entries stream=width -of default=noprint_wrappers=1:nokey=1 ./pictures/*.png
# }
get_max_dim() {
  local max_value=0
  # local dim="${@: -1}"  # the last argument
  # local arr=("${@:1:$#-1}")  # all arguments except the last one
  local dim="$1"  # the first argument
  shift  # remove the first argument
  local arr=("$@")  # all remaining arguments

  if [[ ${#arr[@]} -eq 0 ]]; then
    log_warn "No images provided for dimension calculation, using 0 as default."
    echo "$max_value"
    return 0
  fi

  # [[ $? -eq 0 && -n "$width" && "$width" -gt "${max_width:-0}" ]] && max_width="$width"
  # [[ $? -eq 0 && -n "$height" && "$height" -gt "${max_height:-0}" ]] && max_height="$height"
  # printf '%s\0' "${IMAGES[@]}" | xargs -0 -I {} -P 4 -n 1 ffprobe -v error -show_entries stream=width -of default=noprint_wrappers=1:nokey=1 "{}" | sort -nr | head -n1
  # printf '%s\0' "${IMAGES[@]}" | xargs -0 -I {} -P 4 -n 1 ffprobe -v error -show_entries stream=height -of default=noprint_wrappers=1:nokey=1 "{}" | sort -nr | head -n1
  # max_value=$(printf '%s\0' "${IMAGES[@]}" | xargs -0 -I {} -P 4 -n 1 get_dim "$dim" {} 2>/dev/null | sort -nr | head -n1)
  max_value=$(printf '%s\0' "${IMAGES[@]}" | xargs -0 -I {} -P 4 -n 1 ffprobe -v error -show_entries stream="$dim" -of default=noprint_wrappers=1:nokey=1 "{}" | sort -nr | head -n1)
  # [[ ${PIPESTATUS[3]} -ne 0 ]] && { log_error "Failed to get $dim of $img"; exit 1; }
  printf "%s" "$max_value"
}
# some png images do not have a alpha channel, so they will only use #RRGGBB when filled.
# use the following method to check the image channels; if the format is rgba, it means there is a alpha channel.
# otherwise, force the conversion to RGBA in the filter. eg: [idx]format=rgba,...[lables];
# get_stream() {
#   local img="$1"
#   ffprobe -v error -show_entries stream=pix_fmt "$img"
# }

# ffmpeg "${input_imgs[@]}" -filter_complex "$(build_filter)" "$OUTPUT_PATH"
concatenated_input() {
  local input_imgs=()
  for img in "${IMAGES[@]}"; do
    [[ ! -f "$img" ]] && { log_warn "File not found: $img, skip"; continue; }
    input_imgs+=(-i "$img")
  done
  echo "${input_imgs[@]}"
}

build_filter() {
  local -A config=(
    ["true:false"]="height ${#IMAGES[@]}x1"
    ["false:true"]="width 1x${#IMAGES[@]}"
  )

  local key="${IS_HORIZONTAL}:${IS_VERTICAL}"
  local cfg="${config[$key]:-}"

  [[ -z "$cfg" ]] && { log_error "Invalid stitching direction."; exit 1; }

  local dim grid
  read -r dim grid <<< "$cfg"

  local target
  target="$(get_max_dim "$dim" "${IMAGES[@]}")"
  [[ -z "$target" || "$target" -eq 0 ]] && { log_error "Failed to get max $dim."; exit 1; }

  local -A transform=(
    ["horizontal:scale"]="scale=-1:${target}"
    ["horizontal:fill"]="pad=iw:${target}:0:0:color=#FFFFFF00"
    ["vertical:scale"]="scale=${target}:-1"
    ["vertical:fill"]="pad=${target}:ih:0:0:color=#FFFFFF00"
  )

  local direction mode
  if [[ "$IS_HORIZONTAL" == true ]]; then
    direction="horizontal"
  elif [[ "$IS_VERTICAL" == true ]]; then
    direction="vertical"
  else
    log_error "No match direction."
  fi
  if [[ "$IS_SCALE" == true ]]; then
    mode="scale"
  elif [[ "$IS_FILL" == true ]]; then
    mode="fill"
  else
    log_warn "No match stitching mode, use fill mode default."
    mode="fill"
  fi

  local transform_key="${direction}:${mode}"
  local transform_params="${transform[$transform_key]:-}"
  [[ -z "$transform_params" ]] && { log_error "Invalid transform configuration."; exit 1; }

  local -a filter_parts=()
  local -a label_parts=()
  local idx=0
  for img in "${IMAGES[@]}"; do
    [[ ! -f "$img" ]] && { log_warn "File not found: $img, skip"; continue; }
    filter_parts+=("[${idx}]format=rgba,${transform_params}[img${idx}]")
    label_parts+=("[img${idx}]")
    ((idx++))
  done

  [[ ${#filter_parts[@]} -eq 0 ]] && { log_error "No image found."; exit 1; }

  local filter_chain
  printf -v filter_chain '%s;' "${filter_parts[@]}"
  # filter_chain="${filter_chain%;}"

  local label_chain
  printf -v label_chain '%s' "${label_parts[@]}"

  local xstack="xstack=inputs=${idx}:grid=${grid}"
  if [[ "$IS_FILL" == true ]]; then
    xstack+=":fill=#FFFFFF00"
  fi

  # hstack/vstack can only combine two images
  # [0]scale=$max_value:-1[img1];[1]scale=$max_value:-1[img2];[img1][img2]hstack
  # [0]scale=$max_value:-1[img1];[1]scale=$max_value:-1[img2];[img1][img2]vstack
  # combine multiple images use xstack
  # [0]scale=$max_value:-1[img1];[1]scale=$max_value:-1[img2];[2]scale=$max_value:-1[img3];[img1][img2][img3]xstack=inputs=3:grid=3x1  # horizontal stitching
  # [0]scale=$max_value:-1[img1];[1]scale=$max_value:-1[img2];[2]scale=$max_value:-1[img3];[img1][img2][img3]xstack=inputs=3:grid=1x3  # vertical stitching
  # [0]pad=$max_value:ih:0:0:color=#FFFFFF00[img1];[0]pad=$max_value:ih:0:0:color=#FFFFFF00[img2];[0]pad=$max_value:ih:0:0:color=#FFFFFF00[img3];[img1][img2][img3]xstack=inputs=3:fill=#FFFFFF00:grid=3x1
  # [0]pad=iw:$max_value:0:0:color=#FFFFFF00[img1];[0]pad=iw:$max_value:0:0:color=#FFFFFF00[img2];[0]pad=iw:$max_value:0:0:color=#FFFFFF00[img3];[img1][img2][img3]xstack=inputs=3:fill=#FFFFFF00:grid=1x3

  # printf '%s;%s%s' "$filter_chain" "$label_chain" "$xstack"
  printf '%s%s%s' "$filter_chain" "$label_chain" "$xstack"
}

splic_images() {
  [ "${#IMAGES[@]}" -eq 0 ] && return 1
  local inputs=($(concatenated_input))
  local filter=$(build_filter)
  ffmpeg "${inputs[@]}" -filter_complex "${filter}" -c:v png -update 1 "$OUTPUT_PATH"
  # >/dev/null 2>&1
}


show_help() {
  echo ""
    cat <<EOF
Usage: $(basename "$0") <Option> <image1> <image2> [image3...]

Options:
  -h               Horizontal splicing
  -v               Vertical splicing
  -s               Scale proportionally
  -f               Fill with transparent background (Default)
  -o <path>        Specify output path (If not specified, it will be output to output.png in the current directory)
  --help           Display this help and exit

Examples:
  $(basename "$0") -h img1.png img2.png

  $(basename "$0") -hs img1.png img2.png img3.png -o output.png

  $(basename "$0") -o output.png -h -s img1.png img2.png img3.png

Notes:
  - Supports PNG, JPG, BMP, WebP formats
  - Output is saved as PNG by default
EOF
}

main() {
  parse_args "$@"
  checkout_ffmpeg
  splic_images
}

main "$@"
