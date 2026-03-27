#!/bin/bash

# Load Modules
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SOURCE_DIR/lib/config.sh"
source "$SOURCE_DIR/lib/logging.sh"
source "$SOURCE_DIR/lib/audio.sh"
source "$SOURCE_DIR/lib/rename.sh"
source "$SOURCE_DIR/lib/upscale.sh"
source "$SOURCE_DIR/lib/crop.sh"
source "$SOURCE_DIR/lib/video.sh"
source "$SOURCE_DIR/lib/verification.sh"
source "$SOURCE_DIR/lib/folder_process.sh"
source "$SOURCE_DIR/lib/merge_scenes.sh"
source "$SOURCE_DIR/lib/bgm.sh"
source "$SOURCE_DIR/lib/overlay.sh"
source "$SOURCE_DIR/lib/cleanup.sh"

echo "========================================="
echo "🚀 AUTO-PROCESS ALL SUBFOLDERS (MODULAR)"
echo "========================================="
echo ""
echo "📁 Base Directory: $BASE_DIR"
echo "📂 Log Directory: $LOG_DIR"
echo ""

# =========================================
# 🛠️ INTERACTIVE CONFIGURATION MENU
# =========================================
echo "🎨 [1/2] PILIHAN GAYA VISUAL"
echo "  [1] Standard Zoom (Default)"
echo "  [2] Ken Burns (Dynamic Pan & Zoom)"
echo "  [3] Static (No Movement)"
read -p "  Pilih gaya [1]: " visual_choice
case "$visual_choice" in
    2) SELECTED_VISUAL_MODE="ken_burns" ;;
    3) SELECTED_VISUAL_MODE="static" ;;
    *) SELECTED_VISUAL_MODE="zoom" ;;
esac

echo ""
echo "🎬 [2/2] PENGGABUNGAN & TRANSISI"
echo "  [1] Hanya Potongan Scene (Default)"
echo "  [2] Gabungkan Semua Scene (Auto-Merge)"
echo "  [3] Gabungkan + Random Transisi (XFade)"
read -p "  Pilih alur [1]: " merge_choice
case "$merge_choice" in
    2) SELECTED_ENABLE_MERGE=true; SELECTED_ENABLE_TRANSITIONS=false ;;
    3) SELECTED_ENABLE_MERGE=true; SELECTED_ENABLE_TRANSITIONS=true ;;
    *) SELECTED_ENABLE_MERGE=false; SELECTED_ENABLE_TRANSITIONS=false ;;
esac

echo ""
echo "🎵 [3/3] MUSIK LATAR (BGM)"
echo "  [1] Tanpa Musik (Default)"
echo "  [2] Musik Acak (Dari folder music/)"
read -p "  Pilih musik [1]: " bgm_choice
case "$bgm_choice" in
    2)
        SELECTED_BGM_FILE=$(get_random_music)
        if [ -z "$SELECTED_BGM_FILE" ]; then
            log_warning "Folder music/ kosong. Fitur BGM dinonaktifkan."
            SELECTED_ENABLE_BGM=false
        else
            SELECTED_ENABLE_BGM=true
        fi
        ;;
    *) SELECTED_ENABLE_BGM=false ;;
esac

echo ""
echo "👤 [4/5] NARRATOR GREEN SCREEN"
echo "  [1] Tanpa Narrator (Default)"
echo "  [2] Tambahkan Overlay Narrator Secara Acak"
read -p "  Pilih opsi [1]: " narrator_choice
case "$narrator_choice" in
    2) SELECTED_ENABLE_NARRATOR=true ;;
    *) SELECTED_ENABLE_NARRATOR=false ;;
esac

echo ""
echo "✂️ [5/5] PENYELARASAN AUDIO OTOMATIS (AI SLICER)"
echo "  [1] Lewati (Video & Audio sudah berpasangan)"
echo "  [2] Aktifkan (Otomatis potong audio panjang berdasar naskah .txt)"
read -p "  Pilih opsi [1]: " slicer_choice
case "$slicer_choice" in
    2) SELECTED_ENABLE_SLICER=true ;;
    *) SELECTED_ENABLE_SLICER=false ;;
esac

export SELECTED_VISUAL_MODE
export SELECTED_ENABLE_MERGE
export SELECTED_ENABLE_TRANSITIONS
export SELECTED_ENABLE_BGM
export SELECTED_BGM_FILE
export SELECTED_ENABLE_NARRATOR
export SELECTED_ENABLE_SLICER

echo ""
echo "✅ Konfigurasi disimpan untuk sesi ini."
echo "========================================="
echo ""

# Dependencies Check
command -v ffmpeg >/dev/null 2>&1 || { log_error "ffmpeg not found!"; exit 1; }
command -v ffprobe >/dev/null 2>&1 || { log_error "ffprobe not found!"; exit 1; }
command -v bc >/dev/null 2>&1 || { log_warning "bc not found"; }
[ "$ENABLE_CROP" = true ] && command -v identify >/dev/null 2>&1 || { log_error "ImageMagick not found!"; exit 1; }

# Initialize Logs
touch "$DELETE_LOG_FILE"
touch "$REPORT_FILE"

cd "$BASE_DIR" 2>/dev/null || { log_error "Cannot access $BASE_DIR"; exit 1; }
BASE_DIR_ABS=$(pwd)

# Scan for Subfolders
log_info "Scanning for subfolders..."
mapfile -t ALL_SUBFOLDERS < <(find . -maxdepth 1 -type d ! -path . | sort)
SUBFOLDERS=()
SKIPPED_FOLDERS=()

for folder in "${ALL_SUBFOLDERS[@]}"; do
    folder_rel="${folder#./}"
    shopt -s nullglob
    has_audio=false
    has_image=false
    
    # Cek audio standar (scene_*.wav)
    audio_files=("$folder_rel"/scene_*.${AUDIO_EXTENSION})
    [ ${#audio_files[@]} -gt 0 ] && has_audio=true
    
    # Jika Slicer aktif, izinkan folder yang memiliki sembarang audio & teks naskah
    if [ "$SELECTED_ENABLE_SLICER" = true ] && [ "$has_audio" = false ]; then
        any_audio=("$folder_rel"/*.${AUDIO_EXTENSION})
        any_txt=("$folder_rel"/*.txt)
        if [ ${#any_audio[@]} -gt 0 ] && [ ${#any_txt[@]} -gt 0 ]; then
            has_audio=true
        fi
    fi
    
    # Cek image (scene_*.png/jpg/etc)
    for ext in "${SUPPORTED_IMAGE_EXTENSIONS[@]}"; do
        images=("$folder_rel"/scene_*.${ext})
        [ ${#images[@]} -gt 0 ] && { has_image=true; break; }
    done
    shopt -u nullglob
    
    if [ "$has_audio" = true ] && [ "$has_image" = true ]; then
        SUBFOLDERS+=("$folder_rel")
    else
        reason=""
        [ "$has_audio" = false ] && reason="No audio"
        [ "$has_image" = false ] && { [ -n "$reason" ] && reason="$reason & "; reason="${reason}No images"; }
        SKIPPED_FOLDERS+=("$folder_rel ($reason)")
    fi
done

TOTAL_FOLDERS=${#SUBFOLDERS[@]}

if [ ${#SKIPPED_FOLDERS[@]} -gt 0 ]; then
    log_warning "Skipped ${#SKIPPED_FOLDERS[@]} incomplete folders:"
    for skip in "${SKIPPED_FOLDERS[@]}"; do
        echo "  - $skip"
    done
fi

if [ $TOTAL_FOLDERS -eq 0 ]; then
    log_error "No valid folders to process!"
    exit 0
fi

log_success "Found $TOTAL_FOLDERS valid folders ready to process."

# Overall Estimation
if [ "$ENABLE_ESTIMATION" = true ]; then
    log_info "Calculating overall estimate..."
    total_audio_all=0
    total_files_all=0
    for folder in "${SUBFOLDERS[@]}"; do
        folder="${folder#./}"
        duration_data=($(calculate_folder_duration "$BASE_DIR_ABS/$folder"))
        total_audio_all=$((total_audio_all + ${duration_data[0]}))
        total_files_all=$((total_files_all + ${duration_data[1]}))
    done
    if [ $total_files_all -gt 0 ]; then
        avg_duration_all=$((total_audio_all / total_files_all))
        estimated_total=$(estimate_processing_time $total_files_all $avg_duration_all $PARALLEL_JOBS)
        echo ""
        echo "📊 OVERALL ESTIMATION:"
        echo "  • Total scenes: $total_files_all"
        echo "  • Total audio duration: $(format_duration $total_audio_all)"
        echo "  • Estimated processing time: $(format_duration $estimated_total)"
        echo ""
    fi
fi

# Confirmation
read -p "Start processing $TOTAL_FOLDERS folders? (y/n): " -n 1 -r
echo ""
[[ ! $REPLY =~ ^[Yy]$ ]] && { log_warning "Cancelled"; exit 0; }

# Processing Loop
TOTAL_START=$(date +%s)
FOLDER_COUNT=0
declare -a FOLDER_REPORTS

for folder in "${SUBFOLDERS[@]}"; do
    folder="${folder#./}"
    FOLDER_COUNT=$((FOLDER_COUNT + 1))
    log_progress "========================================="
    log_progress "[$FOLDER_COUNT/$TOTAL_FOLDERS] $(basename "$folder")"
    log_progress "========================================="
    
    folder_result=$(process_folder "$BASE_DIR_ABS/$folder")
    FOLDER_REPORTS+=("$(basename "$folder"):$folder_result")
done

# Master Report Generation
TOTAL_END=$(date +%s)
TOTAL_ELAPSED=$((TOTAL_END - TOTAL_START))

{
    echo "========================================="
    echo "📊 MASTER PROCESSING REPORT"
    echo "========================================="
    echo "Generated: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Base Directory: $BASE_DIR"
    echo "Total Folders: $TOTAL_FOLDERS"
    echo "Total Processing Time: $(format_duration $TOTAL_ELAPSED)"
    echo ""
    echo "📁 DETAIL PER FOLDER"
    echo "========================================="
    printf "%-25s | %8s | %8s | %8s | %10s | %s\n" "Folder" "Total" "Success" "Failed" "Proc Time" "Verif"
    for report in "${FOLDER_REPORTS[@]}"; do
        IFS=':' read -r folder_name total success fail proc_time audio_dur verification <<< "$report"
        IFS=':' read -r audio_total video_total missing <<< "$verification"
        
        # Default values untuk keamanan jika parsing gagal
        total=${total:-0}
        success=${success:-0}
        fail=${fail:-0}
        proc_time=${proc_time:-0}
        missing=${missing:-0}
        
        verif_status=$([ "$missing" -eq 0 ] && [ "$total" -gt 0 ] && echo "✅ PASS" || echo "❌ FAIL (${missing:-?})")
        printf "%-25s | %8s | %8s | %8s | %10s | %s\n" "$folder_name" "$total" "$success" "$fail" "$(format_duration $proc_time)" "$verif_status"
    done
} | tee "$REPORT_FILE"

log_success "🎉 ALL DONE! Total time: $(format_duration $TOTAL_ELAPSED)"

# Final Cleanup Prompt
if [ $TOTAL_FOLDERS -gt 0 ]; then
    echo ""
    cleanup_processed_folders "${SUBFOLDERS[@]}"
fi
