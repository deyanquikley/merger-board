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
    
    local image_file=""
    local search_paths=()

    # Prioritas pencarian:
    # 1. Upscaled & Cropped
    # 2. Upscaled saja
    # 3. Cropped saja
    # 4. Original
    if [ "$ENABLE_UPSCALE" = true ]; then
        search_paths+=("$folder/upscaled/$crop_dir")
        search_paths+=("$folder/upscaled")
    fi
    search_paths+=("$folder/$crop_dir")
    search_paths+=("$folder")

    for path in "${search_paths[@]}"; do
        for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
            if [ -f "$path/scene_${scene_num}.${ext}" ]; then
                image_file="$path/scene_${scene_num}.${ext}"
                break 2
            fi
        done
    done
    
    local audio_file="$folder/scene_${scene_num}.${AUDIO_EXTENSION}"
    local output_file="${output_dir}/scene_${scene_num}.mp4"
    
    # Cek apakah video sudah dibuat sebelumnya (Mencegah Re-Encoding & Menghemat Waktu)
    if [ -f "$output_file" ] && validate_video "$output_file"; then
        log_info "Scene $scene_num: Video already exists. Skipping encoding."
        # Cetak baris fake log agar progress bar tetap ter-update
        echo "✓ Scene $scene_num" >> "$LOG_FILE"
        return 0
    fi
    
    # Handle Missing Image Fallback
    if [ -z "$image_file" ] || [ ! -f "$image_file" ]; then
        log_warning "Scene $scene_num: Image missing. Finding random fallback..."
        
        # Cari gambar apa pun yang tersedia HANYA di folder cropped
        local fallback_images=()
        local crop_paths=()
        if [ "$ENABLE_UPSCALE" = true ]; then
            crop_paths+=("$folder/upscaled/$crop_dir")
        fi
        crop_paths+=("$folder/$crop_dir")

        for path in "${crop_paths[@]}"; do
            shopt -s nullglob
            for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
                for f in "$path"/scene_*.${ext}; do
                    [ -f "$f" ] && fallback_images+=("$f")
                done
            done
            shopt -u nullglob
            [ ${#fallback_images[@]} -gt 0 ] && break
        done
        
        if [ ${#fallback_images[@]} -gt 0 ]; then
            # Ambil satu secara acak
            local rand_idx=$(( RANDOM % ${#fallback_images[@]} ))
            image_file="${fallback_images[$rand_idx]}"
            log_info "Scene $scene_num: Using fallback image $(basename "$image_file")"
        else
            echo "❌ Scene $scene_num: No images found at all" >> "$LOG_FILE"
            return 1
        fi
    fi

    if [ ! -f "$audio_file" ]; then
        echo "❌ Scene $scene_num: Audio missing" >> "$LOG_FILE"
        return 1
    fi
    
    local duration=$(ffprobe -v error -show_entries format=duration \
        -of default=noprint_wrappers=1:nokey=1 "$audio_file" 2>/dev/null || echo "0")
    
    local fps=25
    local vf_filter="scale=${WIDTH}:${HEIGHT}:flags=lanczos"
    
    # Use selected visual mode or fallback to config default
    local mode="${SELECTED_VISUAL_MODE:-$VISUAL_MODE_DEFAULT}"
    log_info "Scene $scene_num: Using visual mode '$mode' (padded with ${AUDIO_PADDING}s)"

    local total_duration=$(echo "$duration + $AUDIO_PADDING" | bc -l)
    local total_frames=$(echo "$total_duration * $fps" | bc -l)
    
    case "$mode" in
        "zoom")
            vf_filter="${vf_filter},zoompan=z='1+(${ZOOM_FACTOR}-1)*((on/${total_frames})^${ZOOM_CURVE})':d=1:fps=$fps:s=${WIDTH}x${HEIGHT}:x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2'"
            ;;
        "ken_burns")
            # Dynamic Pan & Zoom logic - Using 'on' for smooth movement
            local dir="$KEN_BURNS_PAN_DIRECTION"
            [ "$dir" = "random" ] && {
                local dirs=("left-to-right" "right-to-left" "top-to-bottom" "bottom-to-top" "zoom-in")
                dir="${dirs[$(( RANDOM % 5 ))]}"
            }
            log_info "Scene $scene_num: Ken Burns direction '$dir'"
            
            case "$dir" in
                "left-to-right")
                    vf_filter="${vf_filter},zoompan=z='1.2':x='(iw-iw/zoom)*(on/${total_frames})':y='(ih-ih/zoom)/2':d=1:fps=$fps:s=${WIDTH}x${HEIGHT}"
                    ;;
                "right-to-left")
                    vf_filter="${vf_filter},zoompan=z='1.2':x='(iw-iw/zoom)-(iw-iw/zoom)*(on/${total_frames})':y='(ih-ih/zoom)/2':d=1:fps=$fps:s=${WIDTH}x${HEIGHT}"
                    ;;
                "top-to-bottom")
                    vf_filter="${vf_filter},zoompan=z='1.2':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)*(on/${total_frames})':d=1:fps=$fps:s=${WIDTH}x${HEIGHT}"
                    ;;
                "bottom-to-top")
                    vf_filter="${vf_filter},zoompan=z='1.2':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)-(ih-ih/zoom)*(on/${total_frames})':d=1:fps=$fps:s=${WIDTH}x${HEIGHT}"
                    ;;
                *) # Zoom-in default
                    vf_filter="${vf_filter},zoompan=z='1.0+0.3*(on/${total_frames})':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=1:fps=$fps:s=${WIDTH}x${HEIGHT}"
                    ;;
            esac
            ;;
        "static")
            # No movement, just scale (already in vf_filter)
            ;;
    esac
    
    local retry_count=0
    local success=false
    
    local use_gpu=false
    if command -v nvidia-smi &> /dev/null; then
        if ffmpeg -encoders 2>/dev/null | grep -q h264_nvenc; then
            use_gpu=true
        fi
    fi
    
    while [ $retry_count -lt $MAX_RETRY ] && [ "$success" = false ]; do
        if [ "$use_gpu" = true ]; then
            ffmpeg -loglevel error -y \
                -hwaccel cuda -hwaccel_output_format cuda \
                -loop 1 -i "$image_file" \
                -i "$audio_file" \
                -vf "$vf_filter" \
                -af "apad=pad_dur=$AUDIO_PADDING" \
                -c:v h264_nvenc -preset p4 -tune hq -rc vbr -cq $QUALITY -b:v 0 \
                -c:a aac -b:a 192k \
                -shortest \
                -movflags +faststart \
                -pix_fmt yuv420p \
                -r $fps \
                "$output_file"
        else
            ffmpeg -loglevel error -y \
                -loop 1 -i "$image_file" \
                -i "$audio_file" \
                -vf "$vf_filter" \
                -af "apad=pad_dur=$AUDIO_PADDING" \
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
        if [ "$DELETE_SOURCE_FILES" = true ]; then
             # Approval handled by policy if we delete later, but here we just clean up temp files
             # as per original script logic. User guidelines say ask before delete.
             # I should probably move deletion to a separate final step.
             echo "Scene $scene_num completed. Cleanup pending." >&2
        fi
        return 0
    else
        echo "✗ Scene $scene_num (failed after $MAX_RETRY retries)" >> "$LOG_FILE"
        return 1
    fi
}
