#!/usr/bin/env python3
"""Нарезка клипов упражнений из трёх исходных видео.

Запуск: python3 tool/cut_clips.py [папка_с_видео]
Папка по умолчанию: /home/user/uploaded_files (файлы 1упр.mp4, 2упр.mp4, 3упр.mp4).
Результат: assets/workouts/clips/*.mp4 (без звука) и assets/workouts/posters/*.jpg
"""
import os
import subprocess
import sys

SRC = sys.argv[1] if len(sys.argv) > 1 else '/home/user/uploaded_files'
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLIPS = os.path.join(ROOT, 'assets/workouts/clips')
POSTERS = os.path.join(ROOT, 'assets/workouts/posters')

CUTS = {
    'v1_1': (1, '00:13', '00:57'), 'v1_2': (1, '00:58', '01:39'),
    'v1_3': (1, '01:40', '02:02'), 'v1_4': (1, '02:03', '03:17'),
    'v1_5': (1, '03:18', '04:32'),
    'v2_1': (2, '00:00', '00:26'), 'v2_2': (2, '00:28', '01:40'),
    'v2_3': (2, '01:42', '02:40'), 'v2_4': (2, '02:42', '04:06'),
    'v2_5': (2, '04:08', '04:34'),
    'v3_1': (3, '00:00', '00:43'), 'v3_2': (3, '00:44', '01:39'),
    'v3_3': (3, '01:40', '02:19'), 'v3_4': (3, '02:20', '03:55'),
    'v3_5': (3, '03:56', '04:35'),
}
# Кроп на тренера (без PiP слева), потом закрыть плашку справа сверху.
VF = 'crop=580:540:300:0,delogo=x=330:y=4:w=246:h=84,scale=360:-2,fps=24'

os.makedirs(CLIPS, exist_ok=True)
os.makedirs(POSTERS, exist_ok=True)
for name, (v, a, b) in CUTS.items():
    src = os.path.join(SRC, f'{v}упр.mp4')
    out = os.path.join(CLIPS, name + '.mp4')
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-ss', a, '-to', b,
                    '-i', src, '-vf', VF, '-an', '-c:v', 'libx264',
                    '-preset', 'slow', '-crf', '32', '-maxrate', '350k',
                    '-bufsize', '700k', '-pix_fmt', 'yuv420p',
                    '-movflags', '+faststart', out], check=True)
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-ss', '3', '-i', out,
                    '-frames:v', '1', '-q:v', '5',
                    os.path.join(POSTERS, name + '.jpg')], check=True)
    print(name, os.path.getsize(out) // 1024, 'KB')
