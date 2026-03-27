#!/bin/bash

echo "=== BATCH PROCESSING UNTUK SEMUA SUBFOLDER ==="
echo ""

# ============= KONFIGURASI =============
BASE_DIR="/mnt/c/Users/ANDREYAN DWIYANTO/Downloads/STORYBOARD"
LOG_FILE="batch_processing_all_$(date +%Y%m%d_%H%M%S).log"
REPORT_FILE="processing_report_$(date +%Y%m%d_%H%M%S).txt"

# Settings video
WIDTH=3840
HEIGHT=2160
QUALITY=20
PARALLEL_JOBS=8

# Format yang didukung
SUPPORTED_IMAGE_EXTENSIONS=("png" "jpg" "jpeg" "webp" "bmp" "tiff" "gif")
AUDIO_EXTENSION="wav"

# ===== FITUR ZOOM =====
ENABLE_ZOOM=true
ZOOM_FACTOR=1.2
ZOOM_SPEED="medium"

case $ZOOM_SPEED in
    "slow") ZOOM_CURVE="0.5" ;;
    "medium") ZOOM_CURVE="1.0" ;;
    "fast") ZOOM_CURVE="2.0" ;;
    *) ZOOM_CURVE="1.0" ;;
esac
# ======================

# ===== FITUR CROP =====
ENABLE_CROP=true
CROP_MODE="height-based"
CROP_DIR="cropped_16x9"
# ======================

# ===== FITUR UPSCALE (MENGGUNAKAN UPSCAYL) =====
ENABLE_UPSCALE=true                  # Aktifkan/nonaktifkan upscale
UPSCALE_MODEL_PATH="/mnt/c/Program Files/Upscayl/resources/models" # Sesuaikan path ini!
UPSCALE_BIN="/mnt/c/Program Files/Upscayl/resources/bin/upscayl-bin.exe" # Sesuaikan path ini!
UPSCALE_MODEL="upscayl-standard-4x"  # Pilihan: upscayl-standard-4x, remacri-4x, ultrasharp-4x, dll.
UPSCALE_SCALE="4"                    # Faktor skala (biasanya 4)
UPSCALE_FORMAT="png"                 # Format output upscale (png disarankan untuk kualitas)
# ===============================================

# ===== FITUR HAPUS FILE =====
DELETE_SOURCE_FILES=true
DELETE_LOG_FILE="deleted_files_$(date +%Y%m%d_%H%M%S).log"
# ============================

# ===== FITUR RENAME =====
ENABLE_RENAME=true
# ========================

# ===== FITUR RESUME =====
ENABLE_RESUME=true
MAX_RETRY=3
# ========================

# ===== FITUR DURASI =====
ENABLE_ESTIMATION=true
SHOW_DETAILED_TIME=true
# ========================

# ===== FITUR LAPORAN =====
ENABLE_VERIFICATION=true
VERIFICATION_FILE="verification_report.txt"
# ========================

# Warna untuk output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m'

# ============= FUNGSI LOGGING =============
log_message() { echo -e "$1" | tee -a "$LOG_FILE"; }
log_success() { echo -e "${GREEN}✅ $1${NC}" | tee -a "$LOG_FILE"; }
log_error() { echo -e "${RED}❌ $1${NC}" | tee -a "$LOG_FILE"; }
log_info() { echo -e "${CYAN}ℹ️ $1${NC}" | tee -a "$LOG_FILE"; }
log_warning() { echo -e "${YELLOW}⚠️ $1${NC}" | tee -a "$LOG_FILE"; }
log_progress() { echo -e "${BLUE}➡️ $1${NC}" | tee -a "$LOG_FILE"; }
log_delete() { echo -e "${PURPLE}🗑️ $1${NC}" | tee -a "$LOG_FILE" "$DELETE_LOG_FILE"; }

# ============= FUNGSI FORMAT WAKTU =============
format_time() {
    local seconds=$1
    local hours=$((seconds / 3600))
    local minutes=$(( (seconds % 3600) / 60 ))
    local secs=$((seconds % 60))
    
    if [ $hours -gt 0 ]; then
        printf "%dh %dm %ds" $hours $minutes $secs
    elif [ $minutes -gt 0 ]; then
        printf "%dm %ds" $minutes $secs
    else
        printf "%ds" $secs
    fi
}

# ============= FUNGSI FORMAT DURASI =============
format_duration() {
    local seconds=$1
    local minutes=$((seconds / 60))
    local remaining_seconds=$((seconds % 60))
    
    if [ $minutes -gt 0 ]; then
        echo "${minutes}m ${remaining_seconds}s"
    else
        echo "${remaining_seconds}s"
    fi
}

# ============= FUNGSI UPSCALE DENGAN UPSCAYL =============
upscale_images_parallel() {
    local folder="$1"
    local current_dir=$(pwd)

    cd "$folder" || return 1

    log_progress "🔼 Upscaling images in $(basename "$folder") with $PARALLEL_JOBS parallel jobs..."

    # Buat direktori untuk hasil upscale
    local upscale_dir="upscaled"
    mkdir -p "$upscale_dir"

    # Kumpulkan semua file gambar yang akan di-upscale (hanya yang sudah di-rename)
    local image_files=()
    for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
        shopt -s nullglob
        # Cari file dengan pola scene_* (hasil rename)
        for file in scene_*.${ext}; do
            # Skip jika file sudah ada di folder upscale? (untuk resume)
            local base_name=$(basename "$file")
            local name_no_ext="${base_name%.*}"
            if [ ! -f "$upscale_dir/${name_no_ext}.${UPSCALE_FORMAT}" ]; then
                image_files+=("$file")
            fi
        done
        shopt -u nullglob
    done

    local total=${#image_files[@]}
    log_info "Found $total images to upscale"

    if [ $total -eq 0 ]; then
        log_info "No new images to upscale."
        cd "$current_dir"
        return 0
    fi

    local start_time=$(date +%s)
    local success=0
    local fail=0

    # Fungsi untuk memproses satu gambar
    upscale_one_image() {
        local file="$1"
        local folder="$2"
        local upscale_dir="$3"
        local base_name=$(basename "$file")
        local name_no_ext="${base_name%.*}"
        local output_file="$upscale_dir/${name_no_ext}.${UPSCALE_FORMAT}"

        # Konversi path Windows untuk upscayl-bin.exe
        # Ganti /mnt/c/ menjadi C:/ dan ubah slash
        local win_input_file=$(echo "$folder/$file" | sed 's|^/mnt/c/|C:/|' | tr '/' '\\')
        local win_output_file=$(echo "$folder/$output_file" | sed 's|^/mnt/c/|C:/|' | tr '/' '\\')
        local win_model_path=$(echo "$UPSCALE_MODEL_PATH" | sed 's|^/mnt/c/|C:/|' | tr '/' '\\')

        # Jalankan upscayl-bin.exe melalui cmd.exe /c
        # Gunakan startupinfo untuk menyembunyikan jendela cmd (opsional, bersihkan tampilan)
        if cmd.exe /c "\"$UPSCALE_BIN\" -i \"$win_input_file\" -o \"$win_output_file\" -s $UPSCALE_SCALE -m \"$win_model_path\" -n $UPSCALE_MODEL -f $UPSCALE_FORMAT" > /dev/null 2>&1; then
            echo "success:$file" >> "$folder/upscale_results.txt"
        else
            echo "fail:$file" >> "$folder/upscale_results.txt"
        fi
    }

    export -f upscale_one_image
    export UPSCALE_BIN UPSCALE_MODEL_PATH UPSCALE_MODEL UPSCALE_SCALE UPSCALE_FORMAT

    # Hapus file hasil sementara jika ada
    rm -f "$folder/upscale_results.txt"

    # Proses paralel
    printf "%s\n" "${image_files[@]}" | parallel -j "$PARALLEL_JOBS" \
        upscale_one_image {} "$folder" "$upscale_dir"

    # Baca hasil
    if [ -f "$folder/upscale_results.txt" ]; then
        while IFS=: read -r status file; do
            if [ "$status" = "success" ]; then
                success=$((success + 1))
                # Hapus file asli? Opsional, bisa diaktifkan jika ingin
                # rm -f "$folder/$file"
            else
                fail=$((fail + 1))
                log_error "Failed to upscale: $file"
            fi
        done < "$folder/upscale_results.txt"
        rm -f "$folder/upscale_results.txt"
    fi

    local end_time=$(date +%s)
    local elapsed=$((end_time - start_time))

    log_info "Upscale completed: $success succeeded, $fail failed in $(format_duration $elapsed)"

    cd "$current_dir"
    return 0
}
# ==========================================================

# ============= FUNGSI HITUNG DURASI AUDIO =============
get_audio_duration() {
    local audio_file="$1"
    local duration=$(ffprobe -v error -show_entries format=duration \
        -of default=noprint_wrappers=1:nokey=1 "$audio_file" 2>/dev/null || echo "0")
    printf "%.0f" "$duration"
}

# ============= FUNGSI HITUNG TOTAL DURASI FOLDER =============
calculate_folder_duration() {
    local folder="$1"
    local total_duration=0
    local audio_count=0
    
    shopt -s nullglob
    for audio in "$folder"/scene_*.${AUDIO_EXTENSION}; do
        if [ -f "$audio" ]; then
            duration=$(get_audio_duration "$audio")
            total_duration=$((total_duration + duration))
            audio_count=$((audio_count + 1))
        fi
    done
    shopt -u nullglob
    
    echo "$total_duration $audio_count"
}

# ============= FUNGSI VERIFIKASI VIDEO =============
verify_video_completion() {
    local folder="$1"
    local output_dir="$folder/4k_gpu_fast"
    local report_file="$folder/verification_report.txt"
    
    # Kumpulkan semua scene numbers dari file audio
    local audio_scenes=()
    shopt -s nullglob
    for audio in "$folder"/scene_*.${AUDIO_EXTENSION}; do
        if [[ $audio =~ scene_([0-9]+)\.${AUDIO_EXTENSION}$ ]]; then
            audio_scenes+=("${BASH_REMATCH[1]}")
        fi
    done
    shopt -u nullglob
    
    # Kumpulkan semua scene numbers dari video yang berhasil
    local video_scenes=()
    if [ -d "$output_dir" ]; then
        shopt -s nullglob
        for video in "$output_dir"/scene_*.mp4; do
            if [[ $video =~ scene_([0-9]+)\.mp4$ ]]; then
                video_scenes+=("${BASH_REMATCH[1]}")
            fi
        done
        shopt -u nullglob
    fi
    
    # Sort arrays
    IFS=$'\n' audio_scenes=($(sort -n <<<"${audio_scenes[*]}"))
    IFS=$'\n' video_scenes=($(sort -n <<<"${video_scenes[*]}"))
    
    # Buat associative array untuk video yang ada
    declare -A video_map
    for scene in "${video_scenes[@]}"; do
        video_map["$scene"]=1
    done
    
    # Cari scene yang missing
    local missing_scenes=()
    for scene in "${audio_scenes[@]}"; do
        if [ -z "${video_map[$scene]}" ]; then
            missing_scenes+=("$scene")
        fi
    done
    
    # Buat laporan
    {
        echo "========================================="
        echo "VERIFICATION REPORT - $(date '+%Y-%m-%d %H:%M:%S')"
        echo "Folder: $(basename "$folder")"
        echo "========================================="
        echo ""
        echo "Total audio files: ${#audio_scenes[@]}"
        echo "Total video files: ${#video_scenes[@]}"
        echo ""
        
        if [ ${#missing_scenes[@]} -eq 0 ]; then
            echo "✅ VERIFICATION PASSED - All scenes completed successfully"
            echo "   All ${#audio_scenes[@]} scenes have been processed"
        else
            echo "❌ VERIFICATION FAILED - Missing scenes detected"
            echo "   Missing scenes: ${#missing_scenes[@]}"
            echo ""
            echo "Missing scene numbers:"
            printf "   %s\n" "${missing_scenes[@]}"
            echo ""
            echo "Completed scene numbers:"
            printf "   %s\n" "${video_scenes[@]}"
        fi
        
        echo ""
        echo "========================================="
        
    } > "$report_file"
    
    # Tampilkan ringkasan ke console
    if [ ${#missing_scenes[@]} -eq 0 ]; then
        log_success "Verification passed: All ${#audio_scenes[@]} scenes completed"
    else
        log_warning "Verification failed: ${#missing_scenes[@]} scenes missing (see $report_file)"
    fi
    
    # Kembalikan status dan data untuk laporan global
    echo "${#audio_scenes[@]}:${#video_scenes[@]}:${#missing_scenes[@]}"
}

# ============= FUNGSI ESTIMASI WAKTU PROSES =============
estimate_processing_time() {
    local total_scenes=$1
    local avg_duration_per_scene=$2
    local parallel_jobs=$3
    
    # Faktor encoding (asumsi: 1 detik audio butuh 0.8 detik proses)
    # Gunakan bc untuk kalkulasi floating point
    local encoding_factor="0.8"
    
    # Total waktu encoding = total durasi audio * encoding_factor / parallel_jobs
    local total_encoding_time=$(echo "scale=0; $total_scenes * $avg_duration_per_scene * $encoding_factor / $parallel_jobs" | bc)
    
    # Tambahkan overhead (I/O, crop, dll) ~ 20%
    local overhead=$(echo "scale=0; $total_encoding_time * 20 / 100" | bc)
    local estimated_time=$((total_encoding_time + overhead))
    
    echo $estimated_time
}

# ============= FUNGSI PROGRESS DENGAN ESTIMASI =============
show_progress_with_estimate() {
    local current=$1
    local total=$2
    local elapsed=$3
    local estimated_total=$4
    local folder_name=$5
    
    local percent=$((current * 100 / total))
    local remaining=$((estimated_total - elapsed))
    local width=40
    
    local completed=$((current * width / total))
    local remaining_width=$((width - completed))
    
    printf "\r  📁 %-20s [" "$folder_name"
    printf "%${completed}s" | tr ' ' '='
    printf "%${remaining_width}s" | tr ' ' ' '
    printf "] %3d%% | " "$percent"
    printf "⏱️  %s" "$(format_duration $elapsed)"
    
    if [ $remaining -gt 0 ]; then
        printf " | ⏳ sisa %s" "$(format_duration $remaining)"
    fi
}

# ============= FUNGSI RENAME =============
rename_images_bash() {
    local folder="$1"
    local current_dir=$(pwd)
    
    cd "$folder" || return 1
    log_progress "Renaming images in $(basename "$folder")..."
    
    local renamed=0
    local failed=0
    local skipped=0
    
    for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
        shopt -s nullglob
        for file in *.${ext}; do
            [ ! -f "$file" ] && continue
            [[ "$file" =~ ^scene_[0-9]+\.${ext}$ ]] && continue
            [[ "$file" == "rename.bat" ]] || [[ "$file" == "nomerge.sh" ]] && continue
            
            local filename="${file%.*}"
            local angka=$(echo "$filename" | cut -d'_' -f1)
            
            if [[ "$angka" =~ ^[0-9]+$ ]]; then
                local ext_lower=$(echo "$ext" | tr '[:upper:]' '[:lower:]')
                local new_name="scene_${angka}.${ext_lower}"
                
                if [ -f "$new_name" ] && [ "$new_name" != "$file" ]; then
                    log_warning "Target $new_name already exists, skipping $file"
                    skipped=$((skipped + 1))
                else
                    mv "$file" "$new_name" 2>/dev/null
                    if [ $? -eq 0 ]; then
                        log_success "Renamed: $file -> $new_name"
                        renamed=$((renamed + 1))
                    else
                        log_error "Failed to rename: $file"
                        failed=$((failed + 1))
                    fi
                fi
            else
                log_info "Skip $file - not starting with number"
                skipped=$((skipped + 1))
            fi
        done
        shopt -u nullglob
    done
    
    log_info "Rename completed: $renamed renamed, $failed failed, $skipped skipped"
    cd "$current_dir"
    return 0
}

# ============= FUNGSI RENAME BATCH =============
create_rename_batch() {
    local folder="$1"
    local current_dir=$(pwd)
    
    cd "$folder" || return 1
    
    cat > "rename.bat" << 'EOF'
@echo off
setlocal enabledelayedexpansion
echo Renaming images in %CD%...
echo.
for %%i in (*.jpg *.jpeg *.png *.bmp *.gif *.webp) do (
    if not "%%i"=="rename.bat" (
        set "namafile=%%i"
        for /f "delims=_" %%a in ("!namafile!") do (
            set "angkanya=%%a"
            echo !angkanya!| findstr /r "^[0-9][0-9]*$" >nul
            if !errorlevel!==0 (
                ren "%%i" "scene_!angkanya!%%~xi"
                if !errorlevel!==0 ( echo [SUKSES] %%i -^> scene_!angkanya!%%~xi
                ) else ( echo [GAGAL] %%i )
            ) else ( echo [SKIP] %%i - tidak diawali angka )
        )
    )
)
echo.
echo Selesai!
pause
EOF
    
    log_info "Created rename.bat in $(basename "$folder")"
    cd "$current_dir"
    return 0
}

# ============= FUNGSI CROP SATU GAMBAR =============
crop_one_image() {
    local file="$1"
    local folder="$2"
    local crop_dir="$3"
    local crop_mode="$4"
    local log_file="$5"
    
    cd "$folder" 2>/dev/null || return 1
    
    local width=$(identify -format "%w" "$file" 2>/dev/null)
    local height=$(identify -format "%h" "$file" 2>/dev/null)
    
    if [ -z "$width" ] || [ -z "$height" ]; then
        echo "  Crop $file: ✗ (failed to get dimensions)" >> "$log_file"
        return 1
    fi
    
    local new_width
    local new_height
    
    case $crop_mode in
        "height-based")
            new_width=$((height * 16 / 9))
            new_height=$height
            ;;
        "center")
            if [ $((width * 9)) -gt $((height * 16)) ]; then
                new_width=$((height * 16 / 9))
                new_height=$height
            else
                new_width=$width
                new_height=$((width * 9 / 16))
            fi
            ;;
        *)
            new_width=$((height * 16 / 9))
            new_height=$height
            ;;
    esac
    
    local output_file="${crop_dir}/${file}"
    
    if convert "$file" -gravity center -crop ${new_width}x${new_height}+0+0 +repage "$output_file" 2>/dev/null; then
        echo "  Crop $file: ✓ (${new_width}x${new_height})" >> "$log_file"
        return 0
    else
        echo "  Crop $file: ✗ (crop failed)" >> "$log_file"
        return 1
    fi
}

# ============= FUNGSI CROP PARALLEL =============
crop_images_parallel() {
    local folder="$1"
    local current_dir=$(pwd)
    
    cd "$folder" || return 1
    
    log_progress "Cropping images in $(basename "$folder") with $PARALLEL_JOBS parallel jobs..."
    
    mkdir -p "$CROP_DIR"
    
    if ! command -v identify &> /dev/null || ! command -v convert &> /dev/null; then
        log_error "ImageMagick not found!"
        cd "$current_dir"
        return 1
    fi
    
    local image_files=()
    for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
        shopt -s nullglob
        for file in scene_*.${ext}; do
            image_files+=("$file")
        done
        shopt -u nullglob
    done
    
    local total=${#image_files[@]}
    log_info "Found $total images to crop"
    
    [ $total -eq 0 ] && { cd "$current_dir"; return 0; }
    
    local crop_log="${folder}/crop_log.txt"
    > "$crop_log"
    
    local start_time=$(date +%s)
    local success=0
    
    if command -v parallel &> /dev/null; then
        export -f crop_one_image
        printf "%s\n" "${image_files[@]}" | parallel -j "$PARALLEL_JOBS" \
            crop_one_image {} "$folder" "$CROP_DIR" "$CROP_MODE" "$crop_log"
    else
        for file in "${image_files[@]}"; do
            crop_one_image "$file" "$folder" "$CROP_DIR" "$CROP_MODE" "$crop_log" &
            if [[ $(jobs -r -p | wc -l) -ge $PARALLEL_JOBS ]]; then
                wait -n
            fi
        done
        wait
    fi
    
    # Baca hasil
    if [ -f "$crop_log" ]; then
        success=$(grep -c "✓" "$crop_log")
        local fail=$(grep -c "✗" "$crop_log")
        cat "$crop_log" >> "$LOG_FILE"
        rm -f "$crop_log"
    fi
    
    local end_time=$(date +%s)
    local elapsed=$((end_time - start_time))
    
    log_info "Crop completed: $success succeeded in $(format_duration $elapsed)"
    
    cd "$current_dir"
    return 0
}

# ============= FUNGSI VALIDASI VIDEO =============
validate_video() {
    local video_file="$1"
    [ ! -f "$video_file" ] || [ ! -s "$video_file" ] && return 1
    
    local duration=$(ffprobe -v error -show_entries format=duration \
        -of default=noprint_wrappers=1:nokey=1 "$video_file" 2>/dev/null || echo "0")
    
    (( $(echo "$duration < 0.5" | bc -l 2>/dev/null) )) && return 1
    
    ffprobe -v error -select_streams v:0 -show_entries stream=codec_name \
        -of default=noprint_wrappers=1:nokey=1 "$video_file" >/dev/null 2>&1 || return 1
    
    return 0
}

# ============= FUNGSI PROSES SATU VIDEO =============
process_one_video() {
    local scene_num="$1"
    local folder="$2"
    local output_dir="$3"
    local crop_dir="$4"
    
    # Cari file gambar dengan prioritas yang lebih baik
    local image_file=""
    local search_paths=()

    # Logika baru: Tentukan prioritas pencarian berdasarkan apakah upscale dijalankan
    if [ "$ENABLE_UPSCALE" = true ]; then
        # Jika upscale aktif, prioritas utama adalah gambar di: folder/upscaled/crop_dir/
        # TAPI crop_dir sekarang bernilai "cropped_16x9" (nilai asli, bukan "upscaled")
        search_paths+=("$folder/upscaled/$crop_dir")
        # Prioritas kedua: folder/upscaled/ (gambar upscale mentah)
        search_paths+=("$folder/upscaled")
    fi
    
    # Prioritas berikutnya selalu: folder/crop_dir/ (perilaku asli)
    search_paths+=("$folder/$crop_dir")
    # Prioritas terakhir: folder/ (perilaku asli)
    search_paths+=("$folder")

    # Lakukan pencarian
    for path in "${search_paths[@]}"; do
        for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
            if [ -f "$path/scene_${scene_num}.${ext}" ]; then
                image_file="$path/scene_${scene_num}.${ext}"
                break 2 # Keluar dari kedua loop
            fi
        done
    done
    
    local audio_file="$folder/scene_${scene_num}.${AUDIO_EXTENSION}"
    local output_file="${output_dir}/scene_${scene_num}.mp4"
    
    if [ -z "$image_file" ] || [ ! -f "$audio_file" ]; then
        echo "❌ Scene $scene_num: Missing files" >> "$LOG_FILE"
        return 1
    fi
    
    local duration=$(ffprobe -v error -show_entries format=duration \
        -of default=noprint_wrappers=1:nokey=1 "$audio_file" 2>/dev/null || echo "0")
    
    local fps=25
    local vf_filter="scale=${WIDTH}:${HEIGHT}:flags=lanczos"
    
    if [ "$ENABLE_ZOOM" = true ]; then
        vf_filter="${vf_filter},zoompan=z='1+(${ZOOM_FACTOR}-1)*((on/(${duration}*${fps}))^${ZOOM_CURVE})':d=1:fps=$fps:s=${WIDTH}x${HEIGHT}:x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2'"
    fi
    
    local retry_count=0
    local success=false
    
    # Cek apakah GPU NVIDIA tersedia
    local use_gpu=false
    if command -v nvidia-smi &> /dev/null; then
        if ffmpeg -encoders 2>/dev/null | grep -q h264_nvenc; then
            use_gpu=true
        fi
    fi
    
    while [ $retry_count -lt $MAX_RETRY ] && [ "$success" = false ]; do
        if [ "$use_gpu" = true ]; then
            # GPU Encoding
            ffmpeg -loglevel error -y \
                -hwaccel cuda -hwaccel_output_format cuda \
                -loop 1 -i "$image_file" \
                -i "$audio_file" \
                -vf "$vf_filter" \
                -c:v h264_nvenc -preset p4 -tune hq -rc vbr -cq $QUALITY -b:v 0 \
                -c:a aac -b:a 192k \
                -shortest \
                -movflags +faststart \
                -pix_fmt yuv420p \
                -r $fps \
                "$output_file"
        else
            # CPU Encoding
            ffmpeg -loglevel error -y \
                -loop 1 -i "$image_file" \
                -i "$audio_file" \
                -vf "$vf_filter" \
                -c:v libx264 -crf $QUALITY -preset fast -tune stillimage \
                -c:a aac -b:a 192k \
                -shortest \
                -movflags +faststart \
                -pix_fmt yuv420p \
                -r $fps \
                "$output_file"
        fi
        
        if [ $? -eq 0 ] && [ -f "$output_file" ] && [ -s "$output_file" ]; then
            if validate_video "$output_file"; then
                success=true
            else
                rm -f "$output_file" 2>/dev/null
                retry_count=$((retry_count + 1))
            fi
        else
            rm -f "$output_file" 2>/dev/null
            retry_count=$((retry_count + 1))
        fi
    done
    
    if [ "$success" = true ]; then
        echo "✓ Scene $scene_num" >> "$LOG_FILE"
        
        # Hapus file sumber jika diaktifkan
        if [ "$DELETE_SOURCE_FILES" = true ]; then
            # Hapus original
            for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
                [ -f "$folder/scene_${scene_num}.${ext}" ] && rm -f "$folder/scene_${scene_num}.${ext}" && \
                    log_delete "Deleted original: scene_${scene_num}.${ext}"
            done
            
            # Hapus crop
            for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
                [ -f "$folder/$crop_dir/scene_${scene_num}.${ext}" ] && rm -f "$folder/$crop_dir/scene_${scene_num}.${ext}" && \
                    log_delete "Deleted crop: scene_${scene_num}.${ext}"
            done
            
            # Hapus audio
            [ -f "$audio_file" ] && rm -f "$audio_file" && \
                log_delete "Deleted audio: $(basename "$audio_file")"
        fi
        
        return 0
    else
        echo "✗ Scene $scene_num (failed after $MAX_RETRY retries)" >> "$LOG_FILE"
        return 1
    fi
}

# ============= FUNGSI PROSES FOLDER =============
process_folder() {
    local folder="$1"
    local current_dir=$(pwd)
    
    cd "$folder" 2>/dev/null || { log_error "Cannot access $folder"; return 1; }
    
    local folder_name=$(basename "$folder")
    
    log_progress "════════════════════════════════════════"
    log_progress "📁 PROCESSING: $folder_name"
    log_progress "════════════════════════════════════════"
    
    # HITUNG TOTAL DURASI AUDIO SEBELUM PROSES
    local duration_data=($(calculate_folder_duration "$folder"))
    local total_audio_duration=${duration_data[0]}
    local total_audio_files=${duration_data[1]}
    
    if [ $total_audio_files -gt 0 ]; then
        local avg_duration=$((total_audio_duration / total_audio_files))
        log_info "📊 Audio Statistics:"
        log_info "   • Total files: $total_audio_files"
        log_info "   • Total duration: $(format_duration $total_audio_duration)"
        log_info "   • Avg duration: $(format_duration $avg_duration)"
        
        if [ "$ENABLE_ESTIMATION" = true ]; then
            local estimated_seconds=$(estimate_processing_time $total_audio_files $avg_duration $PARALLEL_JOBS)
            log_info "   ⏳ Estimated processing time: $(format_duration $estimated_seconds)"
        fi
    fi
    
    # RENAME
    if [ "$ENABLE_RENAME" = true ]; then
        if [[ "$OSTYPE" == "msys" ]] || [[ "$OSTYPE" == "cygwin" ]] || [[ -n "$WSLENV" ]]; then
            create_rename_batch "$folder"
            echo ""
            read -p "Run rename.bat now? (y/n): " -n 1 -r
            echo ""
            [[ ! $REPLY =~ ^[Yy]$ ]] && { cd "$current_dir"; return 0; }
        else
            rename_images_bash "$folder"
        fi
    fi
    
    # UPSCALE & CROP
    if [ "$ENABLE_UPSCALE" = true ]; then
        # Cek apakah file binary upscayl ada
        if [ ! -f "$UPSCALE_BIN" ]; then
            log_error "Upscayl binary not found at $UPSCALE_BIN. Please check the path."
            read -p "Continue without upscaling? (y/n): " -n 1 -r
            echo ""
            if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                cd "$current_dir"
                return 1
            fi
        else
            upscale_images_parallel "$folder"
            
            # Simpan nilai asli CROP_DIR
            local original_crop_dir="$CROP_DIR"
            # Ubah CROP_DIR ke folder upscaled untuk proses crop
            log_info "Crop will now use images from 'upscaled' folder."
            CROP_DIR="upscaled"
            
            # Jalankan crop dari folder upscaled
            if [ "$ENABLE_CROP" = true ]; then
                crop_images_parallel "$folder"
            fi
            
            # Kembalikan CROP_DIR ke nilai asli
            CROP_DIR="$original_crop_dir"
        fi
    else
        # Jika upscale tidak aktif, jalan seperti biasa
        if [ "$ENABLE_CROP" = true ]; then
            crop_images_parallel "$folder"
        fi
    fi
    
    # CEK AUDIO
    shopt -s nullglob
    audio_files=(scene_*.${AUDIO_EXTENSION})
    shopt -u nullglob
    
    if [ ${#audio_files[@]} -eq 0 ]; then
        log_warning "No audio files found"
        cd "$current_dir"
        return 0
    fi
    
    # DAPATKAN SCENE NUMBERS
    local scene_numbers=()
    for file in "${audio_files[@]}"; do
        if [[ $file =~ scene_([0-9]+)\.${AUDIO_EXTENSION}$ ]]; then
            scene_numbers+=("${BASH_REMATCH[1]}")
        fi
    done
    
    local total=${#scene_numbers[@]}
    
    # BUAT OUTPUT DIR
    local output_dir="${folder}/4k_gpu_fast"
    mkdir -p "$output_dir"
    
    # RESUME FILE
    local resume_file="$folder/.processed"
    local to_process=()
    
    if [ "$ENABLE_RESUME" = true ] && [ -f "$resume_file" ]; then
        local processed=$(cat "$resume_file")
        for scene in "${scene_numbers[@]}"; do
            if ! echo "$processed" | grep -q "^$scene$"; then
                to_process+=("$scene")
            fi
        done
        log_info "Resuming with ${#to_process[@]} scenes"
    else
        to_process=("${scene_numbers[@]}")
        if [ "$ENABLE_RESUME" = true ]; then
            > "$resume_file"
        fi
    fi
    
    # PROCESS VIDEOS PARALLEL
    local folder_start_time=$(date +%s)
    local success=0
    local fail=0
    
    log_info "Processing $total videos with $PARALLEL_JOBS parallel jobs..."
    
    # Buat temporary file untuk hasil
    local result_file="/tmp/video_results_$$.txt"
    > "$result_file"
    
    # Jalankan parallel
    local processed_count=0
    for scene in "${to_process[@]}"; do
        (
            if process_one_video "$scene" "$folder" "$output_dir" "$CROP_DIR"; then
                echo "$scene:0" >> "$result_file"
                if [ "$ENABLE_RESUME" = true ]; then
                    echo "$scene" >> "$resume_file"
                fi
            else
                echo "$scene:1" >> "$result_file"
            fi
        ) &
        
        # Batasi jumlah parallel jobs
        while [ $(jobs -r | wc -l) -ge $PARALLEL_JOBS ]; do
            sleep 0.5
        done
        
        # Update progress
        processed_count=$((processed_count + 1))
        if [ "$ENABLE_ESTIMATION" = true ] && [ -n "$estimated_seconds" ]; then
            local current_time=$(date +%s)
            local elapsed=$((current_time - folder_start_time))
            show_progress_with_estimate "$processed_count" "${#to_process[@]}" "$elapsed" "$estimated_seconds" "$folder_name"
        fi
    done
    
    # Tunggu semua selesai
    wait
    echo "" # New line after progress
    
    # Baca hasil
    if [ -f "$result_file" ]; then
        while IFS=: read -r scene code; do
            if [ "$code" = "0" ]; then
                success=$((success + 1))
            else
                fail=$((fail + 1))
            fi
        done < "$result_file"
        rm -f "$result_file"
    fi
    
    local folder_end_time=$(date +%s)
    local folder_elapsed=$((folder_end_time - folder_start_time))
    
    # HAPUS RESUME FILE JIKA SEMUA SUKSES
    if [ "$ENABLE_RESUME" = true ] && [ $fail -eq 0 ] && [ -f "$resume_file" ]; then
        rm -f "$resume_file"
    fi
    
    # HAPUS FOLDER CROP JIKA KOSONG
    if [ "$DELETE_SOURCE_FILES" = true ] && [ -d "$folder/$CROP_DIR" ]; then
        if [ -z "$(ls -A "$folder/$CROP_DIR")" ]; then
            rmdir "$folder/$CROP_DIR"
            log_info "Removed empty crop directory"
        fi
    fi
    
    # VERIFIKASI DAN BUAT LAPORAN
    local verification_data="0:0:0"
    if [ "$ENABLE_VERIFICATION" = true ]; then
        verification_data=$(verify_video_completion "$folder")
    fi
    
    # REPORT DETAIL FOLDER
    echo ""
    log_success "FOLDER COMPLETED: $folder_name"
    log_info "  📊 Statistics:"
    log_info "    • Total scenes: $total"
    log_info "    • Success: $success"
    log_info "    • Failed: $fail"
    log_info "    • Total audio duration: $(format_duration $total_audio_duration)"
    log_info "  ⏱️  Time:"
    log_info "    • Processing time: $(format_duration $folder_elapsed)"
    if [ $total_audio_duration -gt 0 ] && [ $folder_elapsed -gt 0 ]; then
        local ratio=$(echo "scale=2; $total_audio_duration / $folder_elapsed" | bc)
        log_info "    • Speed ratio: ${ratio}x (audio duration / processing time)"
    fi
    log_info "  📁 Output: $output_dir"
    if [ "$ENABLE_VERIFICATION" = true ]; then
        log_info "  📄 Verification report: $folder/verification_report.txt"
    fi
    echo ""
    
    # Kembalikan data untuk laporan global
    echo "$total:$success:$fail:$folder_elapsed:$total_audio_duration:$verification_data"
    
    cd "$current_dir"
    return 0
}

# ============= MAIN =============
echo "========================================="
echo "🚀 AUTO-PROCESS ALL SUBFOLDERS"
echo "========================================="
echo ""
echo "📁 Base Directory: $BASE_DIR"
echo "📝 Log File: $LOG_FILE"
echo "📊 Report File: $REPORT_FILE"
echo "🗑️  Delete Log: $DELETE_LOG_FILE"
echo ""
echo "⚙️  SETTINGS:"
echo "  • Parallel Jobs: $PARALLEL_JOBS"
echo "  • Zoom: $([ "$ENABLE_ZOOM" = true ] && echo "ACTIVE ($ZOOM_SPEED)" || echo "DISABLED")"
echo "  • Crop: $([ "$ENABLE_CROP" = true ] && echo "ACTIVE ($CROP_MODE)" || echo "DISABLED")"
echo "  • Delete Source: $([ "$DELETE_SOURCE_FILES" = true ] && echo "ACTIVE" || echo "DISABLED")"
echo "  • Resume: $([ "$ENABLE_RESUME" = true ] && echo "ACTIVE" || echo "DISABLED")"
echo "  • Time Estimation: $([ "$ENABLE_ESTIMATION" = true ] && echo "ACTIVE" || echo "DISABLED")"
echo "  • Verification: $([ "$ENABLE_VERIFICATION" = true ] && echo "ACTIVE" || echo "DISABLED")"
echo ""
echo "========================================="
echo ""

# Cek dependencies
command -v ffmpeg >/dev/null 2>&1 || { log_error "ffmpeg not found!"; exit 1; }
command -v ffprobe >/dev/null 2>&1 || { log_error "ffprobe not found!"; exit 1; }
command -v bc >/dev/null 2>&1 || { log_warning "bc not found, install: sudo apt-get install bc"; }

if [ "$ENABLE_CROP" = true ]; then
    command -v identify >/dev/null 2>&1 || { log_error "ImageMagick not found! Install: sudo apt-get install imagemagick"; exit 1; }
fi

# Buat log file
touch "$DELETE_LOG_FILE"
touch "$REPORT_FILE"

# Simpan base directory absolute path
cd "$BASE_DIR" 2>/dev/null || { log_error "Cannot access $BASE_DIR"; exit 1; }
BASE_DIR_ABS=$(pwd)

# Cari subfolder
log_info "Scanning for subfolders..."
mapfile -t SUBFOLDERS < <(find . -maxdepth 1 -type d ! -path . | sort)
TOTAL_FOLDERS=${#SUBFOLDERS[@]}

if [ $TOTAL_FOLDERS -eq 0 ]; then
    log_warning "No subfolders found!"
    exit 0
fi

log_info "Found $TOTAL_FOLDERS subfolders:"
for i in "${!SUBFOLDERS[@]}"; do
    echo "  $((i+1)). $(basename "${SUBFOLDERS[$i]}")"
done
echo ""

# HITUNG TOTAL ESTIMASI KESELURUHAN
if [ "$ENABLE_ESTIMATION" = true ]; then
    log_info "Calculating overall estimate..."
    
    total_audio_all=0
    total_files_all=0
    
    for folder in "${SUBFOLDERS[@]}"; do
        folder="${folder#./}"
        duration_data=($(calculate_folder_duration "$BASE_DIR_ABS/$folder"))
        total_audio_all=$((total_audio_all + ${duration_data[0]}))
        total_files_all=$((total_files_all + ${duration_data[1]}))
    done
    
    if [ $total_files_all -gt 0 ]; then
        avg_duration_all=$((total_audio_all / total_files_all))
        estimated_total=$(estimate_processing_time $total_files_all $avg_duration_all $PARALLEL_JOBS)
        
        echo ""
        echo "📊 OVERALL ESTIMATION:"
        echo "  • Total scenes: $total_files_all"
        echo "  • Total audio duration: $(format_duration $total_audio_all)"
        echo "  • Estimated processing time: $(format_duration $estimated_total)"
        echo "  • Estimated completion: $(date -d "@$(( $(date +%s) + estimated_total ))" '+%H:%M:%S' 2>/dev/null || echo "N/A")"
        echo ""
    fi
fi

# Konfirmasi
echo -e "${YELLOW}⚠️ PERHATIAN:${NC}"
if [ "$DELETE_SOURCE_FILES" = true ]; then
    echo -e "  File akan ${RED}DIHAPUS${NC} setelah video jadi!"
fi
if [ "$ENABLE_CROP" = true ]; then
    echo -e "  Crop mode: $CROP_MODE"
fi
read -p "Start processing? (y/n): " -n 1 -r
echo ""
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    log_warning "Cancelled"
    exit 0
fi

# Timer start
TOTAL_START=$(date +%s)
FOLDER_COUNT=0
TOTAL_VIDEOS=0
TOTAL_AUDIO_DURATION=0

# Array untuk menyimpan data laporan
declare -a FOLDER_REPORTS

# Proses setiap folder
for folder in "${SUBFOLDERS[@]}"; do
    folder="${folder#./}"
    FOLDER_COUNT=$((FOLDER_COUNT + 1))
    
    log_progress "========================================="
    log_progress "[$FOLDER_COUNT/$TOTAL_FOLDERS] $(basename "$folder")"
    log_progress "========================================="
    
    # Proses folder dan simpan hasilnya
    folder_result=$(process_folder "$BASE_DIR_ABS/$folder")
    FOLDER_REPORTS+=("$(basename "$folder"):$folder_result")
    
    # Hitung video
    if [ -d "$BASE_DIR_ABS/$folder/4k_gpu_fast" ]; then
        count=$(ls "$BASE_DIR_ABS/$folder/4k_gpu_fast"/*.mp4 2>/dev/null | wc -l)
        TOTAL_VIDEOS=$((TOTAL_VIDEOS + count))
    fi
    
    # Update total audio duration
    duration_data=($(calculate_folder_duration "$BASE_DIR_ABS/$folder"))
    TOTAL_AUDIO_DURATION=$((TOTAL_AUDIO_DURATION + ${duration_data[0]}))
done

# Hitung deleted
TOTAL_DELETED=0
if [ -f "$DELETE_LOG_FILE" ]; then
    TOTAL_DELETED=$(wc -l < "$DELETE_LOG_FILE")
fi

# Timer end
TOTAL_END=$(date +%s)
TOTAL_ELAPSED=$((TOTAL_END - TOTAL_START))

# BUAT LAPORAN UTAMA
{
    echo "========================================="
    echo "📊 MASTER PROCESSING REPORT"
    echo "========================================="
    echo "Generated: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Base Directory: $BASE_DIR"
    echo ""
    echo "📈 SUMMARY"
    echo "========================================="
    echo "Total Folders: $TOTAL_FOLDERS"
    echo "Total Videos Created: $TOTAL_VIDEOS"
    echo "Total Files Deleted: $TOTAL_DELETED"
    echo "Total Audio Duration: $(format_duration $TOTAL_AUDIO_DURATION)"
    echo "Total Processing Time: $(format_duration $TOTAL_ELAPSED)"
    if [ $TOTAL_AUDIO_DURATION -gt 0 ] && [ $TOTAL_ELAPSED -gt 0 ]; then
        local total_ratio=$(echo "scale=2; $TOTAL_AUDIO_DURATION / $TOTAL_ELAPSED" | bc)
        echo "Overall Speed Ratio: ${total_ratio}x"
    fi
    echo ""
    
    echo "📁 DETAIL PER FOLDER"
    echo "========================================="
    printf "%-25s | %8s | %8s | %8s | %12s | %10s | %s\n" \
           "Folder" "Total" "Success" "Failed" "Audio Dur" "Proc Time" "Verification"
    printf "%-25s-|-%-8s-|-%-8s-|-%-8s-|-%-12s-|-%-10s-|-%-s\n" \
           "-------------------------" "--------" "--------" "--------" "------------" "----------" "-------------"
    
    for report in "${FOLDER_REPORTS[@]}"; do
        IFS=':' read -r folder_name total success fail proc_time audio_dur verification <<< "$report"
        
        # Parse verification data
        IFS=':' read -r audio_total video_total missing <<< "$verification"
        
        if [ $missing -eq 0 ]; then
            verif_status="✅ PASS"
        else
            verif_status="❌ FAIL ($missing missing)"
        fi
        
        printf "%-25s | %8s | %8s | %8s | %12s | %10s | %s\n" \
               "$folder_name" "$total" "$success" "$fail" \
               "$(format_duration $audio_dur)" "$(format_duration $proc_time)" "$verif_status"
    done
    
    echo ""
    echo "========================================="
    echo "📋 VERIFICATION SUMMARY"
    echo "========================================="
    
    local total_passed=0
    local total_failed=0
    local total_missing=0
    
    for report in "${FOLDER_REPORTS[@]}"; do
        IFS=':' read -r folder_name total success fail proc_time audio_dur verification <<< "$report"
        IFS=':' read -r audio_total video_total missing <<< "$verification"
        
        if [ $missing -eq 0 ]; then
            total_passed=$((total_passed + 1))
        else
            total_failed=$((total_failed + 1))
            total_missing=$((total_missing + missing))
            echo "❌ $folder_name: $missing missing scene(s)"
        fi
    done
    
    echo ""
    echo "Folders passed verification: $total_passed/$TOTAL_FOLDERS"
    echo "Folders failed verification: $total_failed/$TOTAL_FOLDERS"
    echo "Total missing scenes: $total_missing"
    
    echo ""
    echo "========================================="
    echo "📍 LOCATION"
    echo "========================================="
    echo "Log file: $LOG_FILE"
    echo "Delete log: $DELETE_LOG_FILE"
    echo "This report: $REPORT_FILE"
    echo ""
    echo "Individual verification reports are in each folder:"
    echo "  [folder]/verification_report.txt"
    echo "========================================="

} | tee "$REPORT_FILE"

# Final output ke console
echo ""
echo "========================================="
echo "🎉 ALL DONE!"
echo "========================================="
echo ""
echo "📊 FINAL SUMMARY:"
echo "  • Folders processed: $FOLDER_COUNT/$TOTAL_FOLDERS"
echo "  • Videos created: $TOTAL_VIDEOS"
echo "  • Files deleted: $TOTAL_DELETED"
echo "  • Total time: $(format_duration $TOTAL_ELAPSED)"
echo ""
echo "📋 Master report: $REPORT_FILE"
echo "========================================="