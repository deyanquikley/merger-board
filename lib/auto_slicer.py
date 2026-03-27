import os
import sys
import re
import stable_whisper
import subprocess

def parse_vo_script(script_path):
    """
    Membaca vo_script.txt dan memecahnya menjadi daftar scene.
    Format yang didukung:
    --- SCENE 1 ---
    Teks untuk scene 1...
    """
    if not os.path.exists(script_path):
        print(f"Error: File naskah '{script_path}' tidak ditemukan.")
        sys.exit(1)
        
    with open(script_path, 'r', encoding='utf-8') as f:
        content = f.read()

    # Pisahkan berdasarkan --- SCENE X ---
    scenes_raw = re.split(r'--- SCENE \d+ ---', content)
    
    # Elemen pertama biasanya kosong atau cuma header "=== VOICEOVER SCRIPT ==="
    scenes = [s.strip() for s in scenes_raw if s.strip() and not s.strip().startswith('===')]
    
    print(f"Berhasil memuat {len(scenes)} antrean teks dari '{script_path}'.")
    return scenes

def merge_audio_files(folder_path, temp_audio_path="temp_master_audio.wav"):
    """
    Menggabungkan semua file wav/mp3 di dalam folder menjadi satu file master.
    Atau jika hanya ada 1 file panjang, langsung gunakan file tersebut.
    """
    files = [f for f in os.listdir(folder_path) if f.endswith(('.wav', '.mp3'))]
    files.sort() # Pastikan urutan abjad/nomor benar
    
    if not files:
        print(f"Error: Tidak ada file audio di dalam '{folder_path}'")
        sys.exit(1)
        
    print(f"Menggabungkan {len(files)} file audio...")
    
    # Buat file concat list untuk ffmpeg
    list_file = "concat_list.txt"
    with open(list_file, "w", encoding="utf-8") as f:
        for audio in files:
            f.write(f"file '{os.path.join(folder_path, audio)}'\n")
            
    # Gabungkan dengan ffmpeg
    subprocess.run([
        'ffmpeg', '-y', '-f', 'concat', '-safe', '0', '-i', list_file, 
        '-c', 'copy', temp_audio_path
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    
    os.remove(list_file)
    return temp_audio_path

def slice_audio(master_audio, segments, output_dir):
    """
    Memotong audio master menggunakan timestamp dari hasil alignment.
    """
    os.makedirs(output_dir, exist_ok=True)
    
    print("\nMemulai proses pemotongan (Slicing)...")
    for i, seg in enumerate(segments):
        scene_num = i + 1
        output_file = os.path.join(output_dir, f"scene_{scene_num}.wav")
        
        start_time = seg.start
        end_time = seg.end
        
        # Eksekusi Pemotongan FFmpeg
        # -ss = start, -to = end
        subprocess.run([
            'ffmpeg', '-y', '-i', master_audio, 
            '-ss', str(start_time), '-to', str(end_time),
            '-c', 'copy', output_file
        ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        
        print(f"✓ Dibuat: scene_{scene_num}.wav ({start_time:.2f}s - {end_time:.2f}s)")

def find_script_file(folder_path):
    """Mencari file .txt di dalam folder, memprioritaskan yang mengandung kata 'script'"""
    txt_files = [f for f in os.listdir(folder_path) if f.endswith('.txt') and not f == "concat_list.txt"]
    if not txt_files:
        return None
        
    for f in txt_files:
        if 'script' in f.lower() or 'naskah' in f.lower():
            return os.path.join(folder_path, f)
            
    # Jika tidak ada yang pakai nama script, ambil file txt pertama
    return os.path.join(folder_path, txt_files[0])


def main():
    if len(sys.argv) < 2:
        print("Penggunaan: python lib/auto_slicer.py [PATH_FOLDER_AUDIO]")
        sys.exit(1)
        
    folder_path = sys.argv[1]
    
    # Auto-detect script path
    script_path = find_script_file(folder_path)
    if not script_path:
        print(f"Error: Tidak menemukan file naskah (.txt) di dalam folder {folder_path}!")
        sys.exit(1)
        
    print(f"File Naskah Otomatis Terdeteksi: {os.path.basename(script_path)}")
    
    # 1. Parsing Naskah (Mendapatkan list teks)
    text_scenes = parse_vo_script(script_path)
    if len(text_scenes) == 0:
        print("Gagal menemukan scene di dalam naskah.")
        sys.exit(1)
        
    # Cek apakah file scene_1.wav sudah ada (menandakan sudah pernah dipotong)
    if os.path.exists(os.path.join(folder_path, "scene_1.wav")):
        print(f"\nFolder '{os.path.basename(folder_path)}' sepertinya sudah dipotong (scene_1.wav ditemukan). Melewati proses slicing AI.")
        sys.exit(0)
        
    # 2. Gabungkan Audio 
    master_audio = merge_audio_files(folder_path)
    
    # 3. Muat Model AI (Whisper)
    print("\nMemuat model AI Whisper (base)... Pastikan GPU aktif.")
    model = stable_whisper.load_model('base')
    
    # 4. Melakukan FORCED ALIGNMENT
    print("\nMemulai Penyelarasan Paksa (Forced Alignment)... (Bisa memakan waktu beberapa menit karena menggunakan CPU/GPU)")
    
    full_text = " ".join(text_scenes)
    result = model.align(master_audio, full_text, language='id')
    
    # 5. Memetakan hasil kata (words) kembali ke Scene
    print("Memetakan stempel waktu ke masing-masing scene...")
    all_words = result.all_words()
    word_idx = 0
    total_words = len(all_words)
    
    class Segment:
        def __init__(self, start, end):
            self.start = start
            self.end = end

    scene_starts = []
    
    for scene_text in text_scenes:
        scene_words_count = len(scene_text.split())
        
        if word_idx >= total_words:
            scene_starts.append(all_words[-1].end)
            break
            
        start_time = all_words[word_idx].start
        scene_starts.append(start_time)
        word_idx += scene_words_count
        
    scene_segments = []
    for i in range(len(scene_starts)):
        s_start = scene_starts[i]
        if i + 1 < len(scene_starts):
            s_end = scene_starts[i+1]
        else:
            s_end = all_words[-1].end
            
        scene_segments.append(Segment(s_start, s_end))
        
    print(f"Berhasil memetakan {len(scene_segments)} segmen audio secara utuh berkesinambungan.")
    
    # 6. Potong Audio menjadi scene_1.wav dst.
    slice_audio(master_audio, scene_segments, folder_path)
    
    if os.path.exists(master_audio):
        os.remove(master_audio)
        
    print(f"\n🎉 Selesai! {len(scene_segments)} file audio berhasil dipotong di folder {os.path.basename(folder_path)}.")

if __name__ == "__main__":
    main()
