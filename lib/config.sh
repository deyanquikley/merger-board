# ============= LOGGING & REPORTS =============
BASE_DIR="/mnt/c/Users/ANDREYAN DWIYANTO/Downloads/STORYBOARD"
LOG_DIR="$BASE_DIR/logs"
mkdir -p "$LOG_DIR"

TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
LOG_FILE="$LOG_DIR/batch_processing_${TIMESTAMP}.log"
REPORT_FILE="$LOG_DIR/processing_report_${TIMESTAMP}.txt"

# Settings video
WIDTH=3840
HEIGHT=2160
QUALITY=20
PARALLEL_JOBS=6

# Format yang didukung
SUPPORTED_IMAGE_EXTENSIONS=("png" "jpg" "jpeg" "webp" "bmp" "tiff" "gif")
AUDIO_EXTENSION="wav"
AUDIO_PADDING=0.3 # Durasi jeda napas silen di akhir dubbing (detik)

# ===== FITUR VISUAL (ZOOM & MOVEMENT) =====
# Mode: "static", "zoom", "ken_burns"
VISUAL_MODE_DEFAULT="zoom"
ENABLE_ZOOM=true
ZOOM_FACTOR=1.2
ZOOM_SPEED="medium"

# Ken Burns Settings
KEN_BURNS_SPEED=0.0005
KEN_BURNS_PAN_DIRECTION="random" # random, left-to-right, right-to-left, top-to-bottom, bottom-to-top

case $ZOOM_SPEED in
    "slow") ZOOM_CURVE="0.5" ;;
    "medium") ZOOM_CURVE="1.0" ;;
    "fast") ZOOM_CURVE="2.0" ;;
    *) ZOOM_CURVE="1.0" ;;
esac

# ===== FITUR TRANSISI & MERGE =====
ENABLE_MERGE_DEFAULT=true
ENABLE_TRANSITIONS_DEFAULT=false
TRANSITION_DURATION=0.5
TRANSITION_STREAMS=("fade" "wipeleft" "wiperight" "slideup" "slidedown" "circleopen" "pixelize" "hblur")
XFADE_CHUNK_SIZE=10

# ===== FITUR BGM & DUCKING =====
MUSIC_DIR="$BASE_DIR/music"
BGM_VOLUME_NORMAL="0.25"    # Volume musik saat tidak ada suara narasi
BGM_DUCK_THRESHOLD="0.05"  # Sensitivitas (semakin kecil semakin sensitif menekan musik)
BGM_DUCK_RATIO="20"        # Kekuatan penekanan musik (Maksimum 20 di FFmpeg)
BGM_DUCK_ATTACK="0.1"      # Kecepatan musik mengecil (detik)
BGM_DUCK_RELEASE="1.5"     # Kecepatan musik kembali normal (detik)
SUPPORTED_MUSIC_EXTENSIONS=("mp3" "wav" "m4a")

# ===== FITUR CROP =====
ENABLE_CROP=true
CROP_MODE="height-based"
CROP_DIR="cropped_16x9"

# ===== FITUR NARRATOR (GREEN SCREEN) =====
ENABLE_NARRATOR_DEFAULT=false
NARRATOR_DIR="$BASE_DIR/narrators"
CHROMAKEY_COLOR="0x417F3E"  # Warna exact latar belakang dari hasil sampling (Dark Green)
CHROMAKEY_SIM="0.04"    # Sedikit dilonggarkan dari 0.01 ke 0.04 untuk memakan 'halo' hijau di sekitar rambut
CHROMAKEY_BLEND="0.02"  # Dihidupkan kembali (0.02) agar transisi potongan rambut tidak kasar, namun aman untuk baju
NARRATOR_OFFSET_LEFT="-400"  # Minus berarti digeser semakin mentok ke Kiri (keluar layar sedikit)
NARRATOR_OFFSET_RIGHT="400"  # Plus berarti digeser semakin mentok ke Kanan (keluar layar sedikit)

# ===== FITUR UPSCALE (MENGGUNAKAN UPSCAYL) =====
ENABLE_UPSCALE=true
UPSCALE_MODEL_PATH="/mnt/c/Program Files/Upscayl/resources/models"
UPSCALE_BIN="/mnt/c/Program Files/Upscayl/resources/bin/upscayl-bin.exe"
UPSCALE_MODEL="upscayl-standard-4x"
UPSCALE_SCALE="4"
UPSCALE_FORMAT="png"
UPSCALE_PARALLEL_JOBS=2 # Reduced to prevent GPU overload

# ===== FITUR HAPUS FILE =====
DELETE_SOURCE_FILES=true
DELETE_LOG_FILE="deleted_files_$(date +%Y%m%d_%H%M%S).log"

# ===== FITUR RENAME =====
ENABLE_RENAME=true

# ===== FITUR RESUME =====
ENABLE_RESUME=true
MAX_RETRY=3

# ===== FITUR DURASI =====
ENABLE_ESTIMATION=true
SHOW_DETAILED_TIME=true

# ===== FITUR LAPORAN =====
ENABLE_VERIFICATION=true
VERIFICATION_FILE="verification_report.txt"

# Warna untuk output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m'
