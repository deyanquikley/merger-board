# ============= FUNGSI BGM & AUDIO DUCKING =============

add_bgm_to_video() {
    local video_in="$1"
    local music_file="$2"
    local video_out="${video_in%.mp4}_with_bgm.mp4"
    
    [ ! -f "$video_in" ] && return 1
    [ ! -f "$music_file" ] && return 1
    
    log_info "Adding BGM: $(basename "$music_file") with Audio Ducking..."
    
    # Ambil durasi video agar kita tahu berapa lama loop musiknya
    local video_duration=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$video_in")
    
    # FILTER COMPLEX EXPLAINED:
    # 1. [0:a]asplit[v_aud][sc_aud] -> Split narration into two: one for output, one for sidechain trigger
    # 2. [1:a]volume=$BGM_VOLUME_NORMAL[bgm] -> Set initial music volume
    # 3. [bgm][sc_aud]sidechaincompress=...[bgm_ducked] -> Duck music when narration is heard
    # 4. [v_aud][bgm_ducked]amix=inputs=2:duration=first:dropout_transition=0[outa] -> Mix them back together
    
    ffmpeg -loglevel error -y -i "$video_in" -stream_loop -1 -i "$music_file" \
        -filter_complex "[0:a]asplit[v_aud][sc_aud];[1:a]volume=$BGM_VOLUME_NORMAL[bgm];[bgm][sc_aud]sidechaincompress=threshold=$BGM_DUCK_THRESHOLD:ratio=$BGM_DUCK_RATIO:attack=$BGM_DUCK_ATTACK:release=$BGM_DUCK_RELEASE[bgm_ducked];[v_aud][bgm_ducked]amix=inputs=2:duration=first:dropout_transition=20[outa]" \
        -map 0:v -map "[outa]" \
        -c:v copy \
        -c:a aac -b:a 192k \
        -shortest \
        "$video_out"
        
    if [ -f "$video_out" ] && [ -s "$video_out" ]; then
        log_success "✓ Video with BGM created successfully. Overwriting original file..."
        # Rule 3 Edge Case handling: Only overwrite if FFmpeg finished successfully
        mv -f "$video_out" "$video_in"
        log_success "✓ Final video ready: $(basename "$video_in")"
        return 0
    else
        log_error "✗ Failed to add BGM"
        # Cleanup broken temp file if any
        rm -f "$video_out" 2>/dev/null
        return 1
    fi
}

get_random_music() {
    shopt -s nullglob
    local music_files=()
    for ext in "${SUPPORTED_MUSIC_EXTENSIONS[@]}"; do
        for f in "$MUSIC_DIR"/*.${ext}; do
            [ -f "$f" ] && music_files+=("$f")
        done
    done
    shopt -u nullglob
    
    if [ ${#music_files[@]} -gt 0 ]; then
        echo "${music_files[$(( RANDOM % ${#music_files[@]} ))]}"
    else
        echo ""
    fi
}
