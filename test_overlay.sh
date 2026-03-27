#!/bin/bash
source lib/config.sh
ffmpeg -v info -y \
  -i "6_Biji-Bijian_yang_Terbukti_Ilmiah_Melindungi_Mata_dari_Katarak_dan_Kerusakan_Retina/final_video.mp4" \
  -stream_loop -1 -i "narrators/klinik62-1.mp4" \
  -filter_complex "[1:v]scale=-1:2160,chromakey=0x417F3E:0.15:0.05[keyed];[0:v][keyed]overlay=x=0+(-400):y=H-h:shortest=1[outv]" \
  -map "[outv]" -map 0:a \
  -c:v h264_nvenc -preset p4 -tune hq -rc vbr -cq 20 -b:v 0 -c:a copy \
  test_out.mp4
