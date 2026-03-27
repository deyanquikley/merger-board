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

# ============= FUNGSI ESTIMASI WAKTU PROSES =============
estimate_processing_time() {
    local total_scenes=$1
    local avg_duration_per_scene=$2
    local parallel_jobs=$3
    
    # Faktor encoding (asumsi: 1 detik audio butuh 0.8 detik proses)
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
    
    printf "\r  📁 %-20s [" "$folder_name" >&2
    printf "%${completed}s" | tr ' ' '=' >&2
    printf "%${remaining_width}s" | tr ' ' ' ' >&2
    printf "] %3d%% | " "$percent" >&2
    printf "⏱️  %s" "$(format_duration $elapsed)" >&2
    
    if [ $remaining -gt 0 ]; then
        printf " | ⏳ sisa %s" "$(format_duration $remaining)" >&2
    fi
}
