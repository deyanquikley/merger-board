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
