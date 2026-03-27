# ============= FUNGSI PENGGABUNGAN VIDEO (AUTO-MERGE & XFADE) =============

merge_folder_scenes() {
    local folder_abs="$1"
    local use_xfade="${2:-false}"
    local scene_dir="$folder_abs/4k_gpu_fast"
    local output_file="$folder_abs/final_video.mp4"
    
    [ ! -d "$scene_dir" ] && return 1
    
    log_info "Merging scenes in: $(basename "$folder_abs")..."
    
    # Ambil daftar file scene_*.mp4 dan urutkan secara numerik
    shopt -s nullglob
    local raw_scenes=("$scene_dir"/scene_*.mp4)
    shopt -u nullglob
    
    if [ ${#raw_scenes[@]} -eq 0 ]; then
        log_warning "No scenes found to merge in $folder_abs"
        return 1
    fi

    # Urutkan secara numerik (scene_1, scene_2, ... scene_10)
    mapfile -t scenes < <(printf "%s\n" "${raw_scenes[@]}" | sort -V)
    
    if [ ${#scenes[@]} -eq 0 ]; then
        log_warning "No scenes found to merge in $folder_abs"
        return 1
    fi
    
    if [ "$use_xfade" = false ] || [ ${#scenes[@]} -lt 2 ]; then
        # Simple concatenation
        local list_file="$folder_abs/merge_list.txt"
        > "$list_file"
        for scene in "${scenes[@]}"; do
            echo "file '$(basename "$scene_dir")/$(basename "$scene")'" >> "$list_file"
        done
        
        ffmpeg -loglevel error -y -f concat -safe 0 -i "$list_file" -c copy "$output_file"
        rm -f "$list_file"
    else
        local scene_count=${#scenes[@]}
        local chunk_size=${XFADE_CHUNK_SIZE:-10}
        
        log_info "Applying randomized XFade transitions for $scene_count scenes..."
        
        local chunk_dir="$folder_abs/merge_chunks"
        mkdir -p "$chunk_dir"
        
        local chunk_parts=()
        local chunk_idx=1
        
        for (( start=0; start<scene_count; start+=chunk_size )); do
            local end=$((start + chunk_size))
            [ $end -gt $scene_count ] && end=$scene_count
            
            local current_chunk=("${scenes[@]:$start:$((end-start))}")
            local current_count=${#current_chunk[@]}
            local chunk_output="$chunk_dir/part_${chunk_idx}.mp4"
            
            if [ $scene_count -gt $chunk_size ]; then
                log_info "    -> Rendering Chunk $chunk_idx ($current_count scenes)..."
            fi
            
            if [ $current_count -eq 1 ]; then
                ffmpeg -loglevel error -y -i "${current_chunk[0]}" -c copy "$chunk_output"
            else
                local input_args=()
                for (( i=0; i<current_count; i++ )); do
                    input_args+=("-i" "${current_chunk[$i]}")
                done
                
                local total_filter=""
                local total_audio=""
                local current_offset=0
                
                for (( i=0; i<current_count-1; i++ )); do
                    local next_idx=$((i+1))
                    local dur=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "${current_chunk[$i]}" 2>/dev/null || echo "0")
                    
                    current_offset=$(echo "$current_offset + $dur - $TRANSITION_DURATION" | bc -l)
                    local effect="${TRANSITION_STREAMS[$(( RANDOM % ${#TRANSITION_STREAMS[@]} ))]}"
                    
                    if [ $i -eq 0 ]; then
                        total_filter="[0:v][1:v]xfade=transition=$effect:duration=$TRANSITION_DURATION:offset=$current_offset[v${next_idx}];"
                        total_audio="[0:a]atrim=end=$current_offset,asetpts=PTS-STARTPTS[a_trimmed${i}];[a_trimmed${i}][${next_idx}:a]concat=n=2:v=0:a=1[a${next_idx}];"
                    else
                        total_filter="${total_filter}[v${i}][${next_idx}:v]xfade=transition=$effect:duration=$TRANSITION_DURATION:offset=$current_offset[v${next_idx}];"
                        total_audio="${total_audio}[a${i}]atrim=end=$current_offset,asetpts=PTS-STARTPTS[a_trimmed${i}];[a_trimmed${i}][${next_idx}:a]concat=n=2:v=0:a=1[a${next_idx}];"
                    fi
                done
                
                local last_v="v$((current_count-1))"
                local last_a="a$((current_count-1))"
                
                ffmpeg -loglevel error -y "${input_args[@]}" \
                    -filter_complex "${total_filter%?}" -map "[$last_v]" \
                    -filter_complex "${total_audio%?}" -map "[$last_a]" \
                    -c:v libx264 -crf $QUALITY -preset fast \
                    -c:a aac -b:a 192k \
                    "$chunk_output"
            fi
            
            if [ -f "$chunk_output" ]; then
                chunk_parts+=("$chunk_output")
            else
                log_error "✗ Failed to create chunk $chunk_idx"
            fi
            chunk_idx=$((chunk_idx + 1))
        done
        
        # Concat chunks back into one final file
        if [ ${#chunk_parts[@]} -eq 1 ]; then
            mv -f "${chunk_parts[0]}" "$output_file"
        elif [ ${#chunk_parts[@]} -gt 1 ]; then
            if [ $scene_count -gt $chunk_size ]; then
                log_info "    -> Concatenating ${#chunk_parts[@]} XFade chunks..."
            fi
            local list_file="$folder_abs/merge_list.txt"
            > "$list_file"
            for part in "${chunk_parts[@]}"; do
                echo "file 'merge_chunks/$(basename "$part")'" >> "$list_file"
            done
            ffmpeg -loglevel error -y -f concat -safe 0 -i "$list_file" -c copy "$output_file"
            rm -f "$list_file"
        fi
        
        # Cleanup
        rm -rf "$chunk_dir"
    fi
    
    if [ -f "$output_file" ] && [ -s "$output_file" ]; then
        log_success "✓ Final video created: $(basename "$output_file")"
        return 0
    else
        log_error "✗ Failed to create final video"
        return 1
    fi
}
