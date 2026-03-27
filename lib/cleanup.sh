# ============= FUNGSI PEMBERSIHAN (CLEANUP) =============

cleanup_processed_folders() {
    local folders=("$@")
    
    echo ""
    echo "========================================="
    echo "🧹 CLEANUP PROCESS"
    echo "========================================="
    log_warning "This will delete source images, 4K upscaled images, and audio files."
    log_warning "Only the final mp4 videos will be kept."
    echo ""
    
    read -p "Are you sure you want to clean up ${#folders[@]} folders? (y/n): " -n 1 -r
    echo ""
    [[ ! $REPLY =~ ^[Yy]$ ]] && { log_info "Cleanup cancelled."; return 0; }
    
    for folder_rel in "${folders[@]}"; do
        local folder_abs="$BASE_DIR/$folder_rel"
        local folder_name=$(basename "$folder_rel")
        
        # Safety Check: Tanyakan hanya jika folder output hasil ada
        if [ ! -d "$folder_abs/4k_gpu_fast" ]; then
            log_warning "Skipping cleanup for $folder_name: Output folder '4k_gpu_fast' not found."
            continue
        fi
        
        # Masuk ke folder
        cd "$folder_abs" 2>/dev/null || continue
        
        # 1. Hapus file audio original (scene_*.mp3/wav)
        shopt -s nullglob
        for audio in scene_*.${AUDIO_EXTENSION}; do
            rm -f "$audio"
        done
        
        # 2. Hapus file gambar original (scene_*.png/jpg/etc)
        for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
            for img in scene_*.${ext}; do
                rm -f "$img"
            done
        done
        
        # 3. Hapus folder upscaled dan isinya
        if [ -d "upscaled" ]; then
            rm -rf "upscaled"
        fi
        
        # 4. Hapus folder crop dan isinya
        if [ -d "$CROP_DIR" ]; then
            rm -rf "$CROP_DIR"
        fi
        
        # 5. Hapus log sampah di folder scene
        rm -f upscale_*.log
        rm -f crop_log.txt
        rm -f .processed
        
        shopt -u nullglob
        log_success "✓ Done cleaning $folder_name"
    done
    
    log_success "🎉 Cleanup completed!"
}
