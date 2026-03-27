# ============= FUNGSI MEMPROSES SATU GAMBAR =============
upscale_one_image() {
    local file="$1"
    local folder="$2"
    local upscale_dir="$3"
    local base_name=$(basename "$file")
    local name_no_ext="${base_name%.*}"
    
    cd "$folder" 2>/dev/null || return 1
    
    local output_file="$upscale_dir/${name_no_ext}.${UPSCALE_FORMAT}"

    # Konversi path Windows untuk upscayl-bin.exe (wslpath aman untuk file relatif & absolut jika cd sudah dilakukan)
    local win_input_file=$(wslpath -w "$file")
    local win_output_file=$(wslpath -w "$output_file")
    local win_model_path=$(wslpath -w "$UPSCALE_MODEL_PATH")
    local win_bin_path=$(wslpath -w "$UPSCALE_BIN")

    # Jalankan upscayl-bin.exe melalui PowerShell di atas /init untuk keandalan maksimal
    # Ini menangani spasi di path dengan sempurna dan melewati masalah pemetaan binfmt_misc
    local ps_cmd="& { & '$win_bin_path' -i '$win_input_file' -o '$win_output_file' -s $UPSCALE_SCALE -m '$win_model_path' -n $UPSCALE_MODEL -f $UPSCALE_FORMAT }"
    
    if /init /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -Command "$ps_cmd" > "upscale_$(basename "$file").log" 2>&1; then
        echo "success:$file" >> "$folder/upscale_results.txt"
        rm -f "upscale_$(basename "$file").log" # Hapus log jika sukses
    else
        echo "fail:$file" >> "$folder/upscale_results.txt"
    fi
}
export -f upscale_one_image

# ============= FUNGSI UPSCALE BEBERAPA GAMBAR (LEGACY/FALLBACK) =============
upscale_images_parallel() {
    local folder="$1"
    local current_dir=$(pwd)

    cd "$folder" || return 1

    log_progress "🔼 Upscaling images in $(basename "$folder") with $UPSCALE_PARALLEL_JOBS parallel jobs..."

    # Buat direktori untuk hasil upscale
    local upscale_dir="upscaled"
    mkdir -p "$upscale_dir"

    # Kumpulkan semua file gambar yang akan di-upscale (hanya yang sudah di-rename)
    local image_files=()
    for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
        shopt -s nullglob
        # Cari file dengan pola scene_* (hasil rename)
        for file in scene_*.${ext}; do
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

    export -f upscale_one_image
    export UPSCALE_BIN UPSCALE_MODEL_PATH UPSCALE_MODEL UPSCALE_SCALE UPSCALE_FORMAT
    
    # Gunakan variabel lingkungan untuk menangani spasi dengan aman di parallel
    export FOLDER_TO_PROCESS="$folder"
    export UPSCALE_DIR_NAME="$upscale_dir"

    # Hapus file hasil sementara jika ada
    rm -f "$folder/upscale_results.txt"

    # Proses paralel dengan UPSCALE_PARALLEL_JOBS yang lebih aman
    printf "%s\n" "${image_files[@]}" | parallel -j "$UPSCALE_PARALLEL_JOBS" \
        'upscale_one_image "{}" "$FOLDER_TO_PROCESS" "$UPSCALE_DIR_NAME"' >&2

    # Baca hasil
    local success=0
    local fail=0
    if [ -f "$folder/upscale_results.txt" ]; then
        while IFS=: read -r status file; do
            if [ "$status" = "success" ]; then
                success=$((success + 1))
            else
                fail=$((fail + 1))
                log_error "Failed to upscale: $file (see upscale_$file.log for details)"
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
