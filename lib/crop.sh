# ============= FUNGSI CROP SATU GAMBAR =============
crop_one_image() {
    local file="$1"
    local source_folder="$2"
    local target_folder="$3" # Folder tempat menyimpan hasil crop
    local crop_mode="$4"
    local log_file="$5"
    
    # Masuk ke folder sumber agar identify/convert bisa menemukan file
    cd "$source_folder" 2>/dev/null || return 1
    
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
    
    local output_file="${target_folder}/${file}"
    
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
    local folder="$1"          # Root folder dari scene
    local scan_dir="${2:-$folder}" # Folder yang akan discan gambarnya (default current folder)
    local output_subdir="$3"   # Subfolder untuk hasil crop (misal: cropped_16x9)
    local current_dir=$(pwd)
    
    log_progress "Cropping images from $(basename "$scan_dir") into $output_subdir..."
    
    # Buat target directory absolut
    mkdir -p "$folder/$output_subdir"
    local target_dir_abs=$(realpath "$folder/$output_subdir")
    
    if ! command -v identify &> /dev/null || ! command -v convert &> /dev/null; then
        log_error "ImageMagick not found!"
        return 1
    fi
    
    # Berpindah ke folder scan untuk mencari file
    cd "$scan_dir" || return 1
    local image_files=()
    for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
        shopt -s nullglob
        for file in scene_*.${ext}; do
            image_files+=("$file")
        done
        shopt -u nullglob
    done
    
    local total=${#image_files[@]}
    log_info "Found $total images to crop in $(basename "$scan_dir")"
    
    [ $total -eq 0 ] && { cd "$current_dir"; return 0; }
    
    local crop_log="${folder}/crop_log.txt"
    > "$crop_log"
    
    local start_time=$(date +%s)
    local success=0
    
    # Export fungsi untuk parallel
    export -f crop_one_image
    # Export variabel lain yang dibutuhkan di dalam parallel
    export SCAN_DIR="$scan_dir"
    export TARGET_DIR_ABS="$target_dir_abs"
    export CROP_MODE_SETTING="$CROP_MODE"
    export CROP_LOG_FILE="$crop_log"
    
    printf "%s\n" "${image_files[@]}" | parallel -j "$PARALLEL_JOBS" \
        'crop_one_image "{}" "$SCAN_DIR" "$TARGET_DIR_ABS" "$CROP_MODE_SETTING" "$CROP_LOG_FILE"' >&2
    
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
