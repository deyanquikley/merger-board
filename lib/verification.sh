# ============= FUNGSI VERIFIKASI VIDEO =============
verify_video_completion() {
    local folder="$1"
    local output_dir="$folder/4k_gpu_fast"
    local report_file="$folder/verification_report.txt"
    
    local audio_scenes=()
    shopt -s nullglob
    for audio in "$folder"/scene_*.${AUDIO_EXTENSION}; do
        if [[ $audio =~ scene_([0-9]+)\.${AUDIO_EXTENSION}$ ]]; then
            audio_scenes+=("${BASH_REMATCH[1]}")
        fi
    done
    shopt -u nullglob
    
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
    
    IFS=$'\n' audio_scenes=($(sort -n <<<"${audio_scenes[*]}"))
    IFS=$'\n' video_scenes=($(sort -n <<<"${video_scenes[*]}"))
    
    declare -A video_map
    for scene in "${video_scenes[@]}"; do
        video_map["$scene"]=1
    done
    
    local missing_scenes=()
    for scene in "${audio_scenes[@]}"; do
        if [ -z "${video_map[$scene]}" ]; then
            missing_scenes+=("$scene")
        fi
    done
    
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
    
    if [ ${#missing_scenes[@]} -eq 0 ]; then
        log_success "Verification passed: All ${#audio_scenes[@]} scenes completed"
    else
        log_warning "Verification failed: ${#missing_scenes[@]} scenes missing (see $report_file)"
    fi
    
    echo "${#audio_scenes[@]}:${#video_scenes[@]}:${#missing_scenes[@]}"
}
