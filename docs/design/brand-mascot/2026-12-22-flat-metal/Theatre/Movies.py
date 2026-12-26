"""Encode the light and dark films plus the side-by-side duet from Print.swift."""
from pathlib import Path
import shutil
import subprocess
import sys

encoder = shutil.which('ffmpeg')
if not encoder:
    import imageio_ffmpeg
    encoder = imageio_ffmpeg.get_ffmpeg_exe()


def encode(work, output):
    output.mkdir(exist_ok=True, parents=True)
    for folder, color, suffix in [('day', 'white', ''), ('night', '0x151517', '-dark'), ('L', '', '-mirror')]:
        video = ['-framerate', '30', '-i', work / folder / 'frame-%05d.png']
        if folder == 'L':
            video.extend(['-framerate', '30', '-i', work / 'R' / 'frame-%05d.png'])
            graph = '[0][1]hstack,format=rgb24,'
            audio, stream = 'duet.wav', '2:a'
        else:
            graph = (f'color=c={color}:s=896x896:r=30,format=rgb24[bg];'
                     '[bg][0]overlay=shortest=1:format=rgb,')
            audio, stream = 'music.wav', '1:a'
        graph += 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p[v]'
        subprocess.run([encoder, '-v', 'error', '-y', *video, '-i', work / audio,
                        '-filter_complex', graph, '-map', '[v]', '-map', stream,
                        '-c:v', 'libx264', '-preset', 'medium', '-crf', '12', '-g', '15',
                        '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709',
                        '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart',
                        output / f'OneTwo{suffix}.mp4'], check=True)


if __name__ == '__main__':
    encode(Path(sys.argv[1]), Path(sys.argv[2]))
