# ============= FUNGSI PIPELINE SATU SCENE =============
process_scene_pipeline() {
    local scene="$1"
    local folder="$2"
    local crop_dir="$3"
    local output_dir="$4"
    local result_file="$5"
    local resume_file="$6"
    local enable_upscale="$7"
    local enable_crop="$8"

    local image_file=""
    local match_ext=""
    for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
        if [ -f "$folder/scene_${scene}.${ext}" ]; then
            image_file="scene_${scene}.${ext}"
            match_ext="$ext"
            break
        fi
    done

    local current_image="$image_file"
    local current_dir="$folder"

    if [ -n "$current_image" ]; then
        # A. UPSCALE
        if [ "$enable_upscale" = "true" ] && [ -f "$UPSCALE_BIN" ]; then
            local upscale_out_dir="$folder/upscaled"
            mkdir -p "$upscale_out_dir"
            
            if [ ! -f "$upscale_out_dir/scene_${scene}.$UPSCALE_FORMAT" ]; then
                upscale_one_image "scene_${scene}.$match_ext" "$folder" "$upscale_out_dir" > /dev/null
            fi
            current_image="scene_${scene}.$UPSCALE_FORMAT"
            current_dir="$upscale_out_dir"
        fi

        # B. CROP
        if [ "$enable_crop" = "true" ]; then
            local crop_out_dir="$folder/$crop_dir"
            if [ "$enable_upscale" = "true" ]; then
                crop_out_dir="$folder/upscaled/$crop_dir"
            fi
            mkdir -p "$crop_out_dir"
            
            if [ ! -f "$crop_out_dir/$current_image" ]; then
                # crop_one_image file source_folder target_folder crop_mode log_file
                crop_one_image "$current_image" "$current_dir" "$crop_out_dir" "$CROP_MODE" "/dev/null" > /dev/null
            fi
            current_dir="$crop_out_dir"
        fi
    fi

    # C. VIDEO ENCODING
    if process_one_video "$scene" "$folder" "$output_dir" "$crop_dir"; then
        echo "$scene:0" >> "$result_file"
        [ "$ENABLE_RESUME" = "true" ] && echo "$scene" >> "$resume_file"
    else
        echo "$scene:1" >> "$result_file"
    fi
}
export -f process_scene_pipeline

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
            log_info "Please run rename.bat in $folder if needed, then press enter."
            read -p "[Press Enter to continue]"
        else
            rename_images_bash "$folder"
        fi
    fi
    
    # CEK AUDIO LAGI SETELAH RENAME
    shopt -s nullglob
    local audio_files=(scene_*.${AUDIO_EXTENSION})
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
        [ "$ENABLE_RESUME" = true ] && > "$resume_file"
    fi
    
    # PIPELINE EXECUTION PARALLEL
    local folder_start_time=$(date +%s)
    local success=0
    local fail=0
    
    log_info "Pipelining ${#to_process[@]} scenes (Upscale -> Crop -> Video) with $PARALLEL_JOBS jobs..."
    local result_file="/tmp/video_results_$$.txt"
    > "$result_file"
    
    local processed_count=0
    for scene in "${to_process[@]}"; do
        (
            process_scene_pipeline "$scene" "$folder" "$CROP_DIR" "$output_dir" "$result_file" "$resume_file" "$ENABLE_UPSCALE" "$ENABLE_CROP"
        ) &
        
        while [ $(jobs -r | wc -l) -ge $PARALLEL_JOBS ]; do sleep 0.5; done
        
        processed_count=$((processed_count + 1))
        if [ "$ENABLE_ESTIMATION" = true ] && [ -n "$estimated_seconds" ]; then
            local current_time=$(date +%s)
            local elapsed=$((current_time - folder_start_time))
            show_progress_with_estimate "$processed_count" "${#to_process[@]}" "$elapsed" "$estimated_seconds" "$folder_name"
        fi
    done
    wait
    echo "" 
    
    if [ -f "$result_file" ]; then
        while IFS=: read -r scene code; do
            [ "$code" = "0" ] && success=$((success + 1)) || fail=$((fail + 1))
        done < "$result_file"
        log_progress "   ✓ Video encoding: $success success, $fail failed"
        
        # 5. AUTO-MERGE (If enabled)
        if [ "$SELECTED_ENABLE_MERGE" = true ]; then
            local folder_abs=$(pwd) # Get absolute path of current folder
            if merge_folder_scenes "$folder_abs" "$SELECTED_ENABLE_TRANSITIONS"; then
                # 6. ADD BGM (If enabled and merge successful)
                if [ "$SELECTED_ENABLE_BGM" = true ] && [ -f "$folder_abs/final_video.mp4" ]; then
                    add_bgm_to_video "$folder_abs/final_video.mp4" "$SELECTED_BGM_FILE"
                fi
                # 7. ADD NARRATOR (If enabled and merge successful)
                if [ "$SELECTED_ENABLE_NARRATOR" = true ] && [ -f "$folder_abs/final_video.mp4" ]; then
                    apply_narrator_overlay "$folder_abs" "$SELECTED_ENABLE_NARRATOR"
                fi
            fi
        fi
        rm -f "$result_file"
    fi
    
    local folder_end_time=$(date +%s)
    local folder_elapsed=$((folder_end_time - folder_start_time))
    
    [ "$ENABLE_RESUME" = true ] && [ $fail -eq 0 ] && rm -f "$resume_file"
    
    # VERIFIKASI
    local verification_data="0:0:0"
    [ "$ENABLE_VERIFICATION" = true ] && verification_data=$(verify_video_completion "$folder")
    
    log_success "FOLDER COMPLETED: $folder_name"
    echo "$total:$success:$fail:$folder_elapsed:$total_audio_duration:$verification_data"
    
    cd "$current_dir"
    return 0
}
