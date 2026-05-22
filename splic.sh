#!/usr/bin/env bash

set -euo pipefail

readonly FFMPEG_PATH="./ffmpeg.exe"
readonly OUTPUT_PATH="E:/tmp/output.png"
readonly FFMPEG_URL="https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-linux64-gpl.tar.xz"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

log_info() {
  echo -e "${GREEN}[INFO]${NC} $1"
}

log_error() {
  echo -e "${RED}[ERROR]${NC} $1"
}

log_warn() {
  echo -e "${YELLOW}[WARN]${NC} $1"
}

build_splic_command() {
  local method="$1"
  shift
  local images=("$@")
  local num_images=${#images[@]}

  if [ "$num_images" -lt 2 ]; then
    log_error "at least 2 images required! (provided: $num_images)"
    return 1
  fi

  for img in "${images[@]}"; do
    if [ ! -f "$img" ]; then
      log_error "image not found: $img"
    fi
  done

  local inputs=""
  for img in "${images[@]}"; do
    inputs="$inputs -i \"$img\""
  done

  local filter=""
  case "$method" in
    h|horizontal)
      filter="hstack=inputs=$num_images"
      log_info "horizontal splicing $num_images images..."
      ;;
    v|vertical)
      filter="vstack=inputs=$num_images"
      log_info "vertical splicing $num_images images..."
      ;;
    *)
      log_error "invalid method: $method"
      return 1
      ;;
  esac

  log_info "running ffmpeg to splic images..."
  eval "$FFMPEG_PATH" "$inputs" -filter_complex "$filter" -c:v png -update 1 "$OUTPUT_PATH" 2>&1 | grep -E "(error|warning|Input|Output)" || true

  if [ "${PIPESTATUS[0]}" -eq 0 ]; then
    log_info "image saved to: $OUTPUT_PATH"
    return 0
  else
    log_error "splicing failed!"
    return 1
  fi
}

show_help() {
    cat <<EOF
Usage: $0 <Option> <image1> <image2> [image3...]

Options:
  h, horizontal        Horizontal splicing
  v, vertical          Vertical splicing

Examples:
  $0 h img1.png img2.png

  $0 v img1.jpg img2.jpg img3.jpg

  $0 horizontal *.png

Notes:
  - Supports PNG, JPG, BMP, WebP formats
  - All input images should have same dimensions for best results
  - Output is saved as PNG (lossless) by default
EOF
}

checkout_ffmpeg() {
  if [ ! -f "$FFMPEG_PATH" ]; then
    log_warn "ffmpeg not found at: $FFMPEG_PATH"
    log_info "downloading ffmpeg from github releases..."
    if curl -fsSL "$FFMPEG_URL" | xz -dc | tar -xf -; then
      log_info "ffmpeg downloaded successfully!"
      mv ffmpeg-master-latest-linux64-gpl/bin/ffmpeg "$FFMPEG_PATH"
      log_info "cleaning up downloaded files"
      rm -rf ffmpeg-master-latest-linux64-gpl*
    else
      log_error "ffmpeg download failed! Please manually download from: $FFMPEG_URL"
      exit 1
    fi
  fi
}

main() {
  # if [[ "$1" = "-h" || "$1" = "--help" ]]; then
  if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
    show_help
    exit 0
  fi

  if [ $# -lt 3 ]; then
    log_error "insufficient arguments!"
    echo ""
    show_help
    exit 1
  fi

  # checkout_ffmpeg
  if [ ! -f "$FFMPEG_PATH" ]; then
    log_error "ffmpeg not found at: $FFMPEG_PATH"
    exit 1
  fi

  build_splic_command "$@"
}

main "$@"
