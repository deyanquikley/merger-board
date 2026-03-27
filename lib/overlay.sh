#!/bin/bash

# ============= FUNGSI NARRATOR GREEN SCREEN OVERLAY =============

apply_narrator_overlay() {
    local folder_abs="$1"
    local use_narrator="${2:-false}"
    local video_in="$folder_abs/final_video.mp4"
    local video_out="$folder_abs/final_video_with_narrator.mp4"
    
    if [ "$use_narrator" = false ] || [ ! -f "$video_in" ]; then
        return 0
    fi
    
    mkdir -p "$NARRATOR_DIR"
    
    shopt -s nullglob
    local narrators=("$NARRATOR_DIR"/*.mp4 "$NARRATOR_DIR"/*.mov "$NARRATOR_DIR"/*.webm)
    shopt -u nullglob
    
    if [ ${#narrators[@]} -eq 0 ]; then
        log_warning "No narrator green screen videos found in $NARRATOR_DIR. Skipping overlay."
        return 1
    fi
    
    # Pilih klip acak
    local selected_narrator="${narrators[$(( RANDOM % ${#narrators[@]} ))]}"
    log_info "Applying Narrator Overlay using: $(basename "$selected_narrator")"
    
    # Pilih posisi acak (Kiri atau Kanan)
    # Gunakan OFFSET untuk menggeser masuk/keluar frame mengatasi video ber-spasi kosong
    local positions=("x=0+(${NARRATOR_OFFSET_LEFT}):y=H-h" "x=W-w+(${NARRATOR_OFFSET_RIGHT}):y=H-h")
    local pos_name=("Left" "Right")
    local rand_pos_idx=$(( RANDOM % 2 ))
    local position_expr="${positions[$rand_pos_idx]}"
    
    log_info "Narrator Position: ${pos_name[$rand_pos_idx]}"
    
    # Render overlay dengan looping (-stream_loop -1) dan chroma key
    # Scale narrator input ke tinggi $HEIGHT (CTH: 2160) dan lebar proporsional (-1)
    # [1:v] scale=-1:$HEIGHT -> hapus warna hijau -> beri nama [narrator]
    # [0:v][narrator] overlay=posisi -> shortest untuk berhenti saat video utama selesai
    
    # Karena narrator tidak pakai suara, kita buang suaranya dengan map 0:a saja (ambil audio vidoe utama)
    
    ffmpeg -loglevel error -y -i "$video_in" -stream_loop -1 -i "$selected_narrator" \
        -filter_complex "[1:v]scale=-1:${HEIGHT},chromakey=${CHROMAKEY_COLOR}:${CHROMAKEY_SIM}:${CHROMAKEY_BLEND}[keyed];[0:v][keyed]overlay=${position_expr}:shortest=1[outv]" \
        -map "[outv]" -map 0:a -c:v h264_nvenc -preset p4 -tune hq -rc vbr -cq $QUALITY -b:v 0 -c:a copy "$video_out"
        
    if [ -f "$video_out" ] && [ -s "$video_out" ]; then
        log_success "✓ Green Screen Narrator applied successfully!"
        # Timpa original
        mv -f "$video_out" "$video_in"
        return 0
    else
        log_error "✗ Failed to apply narrator overlay"
        rm -f "$video_out" 2>/dev/null
        return 1
    fi
}
export -f apply_narrator_overlay
