"""Encode local H.264 review clips. All views share a single video clock."""
from pathlib import Path
from base64 import b64encode
import shutil
import subprocess
import sys

ffmpeg = shutil.which("ffmpeg")
if not ffmpeg:
    from imageio_ffmpeg import get_ffmpeg_exe
    ffmpeg = get_ffmpeg_exe()

work, out = [Path(p).resolve() for p in sys.argv[1:3]]
c2 = '--c2' in sys.argv[3:]
out.mkdir(parents=True,exist_ok=True)
encode = ['-c:v','libx264','-crf','13','-g','15','-preset','fast','-an',
          '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709',
          '-movflags','+faststart']
convert = 'scale=out_color_matrix=bt709,format=yuv420p'
def capture(folder, start=0):
    return ['-framerate','30','-start_number',str(start),'-i',work/folder/'frame-%05d.png']
def run(args, filters, filename):
    subprocess.run([ffmpeg,'-v','error','-y',*args,'-filter_complex',filters,*encode,out/filename],check=True)
def matte(i, bg, side=512):
    return (f'color=c={bg}:s={side}x{side}:r=30,format=rgb24[bg{i}];'
            f'[bg{i}][{i}:v]overlay=shortest=1:format=rgb[p{i}];')

for theme, bg in [('light','white'), ('dark','0x151517')]:
    if c2:
        inputs, layers = [], ''
        for i, study in enumerate(['c','plain','c2']):
            inputs += capture(f'{study}-{theme}')
            layers += matte(i,bg)
        run(inputs,layers+'[p0][p1][p2]hstack=inputs=3,'+convert,f'{theme}.mp4')
        continue
    inputs = capture(f'reference/rive-{theme}',5)
    layers = '[0:v]format=rgb24[p0];'
    for i, study in enumerate(['a','b','c'],1):
        inputs += capture(f'{study}-{theme}')
        layers += matte(i,bg)
    run(inputs,layers+'[p0][p1][p2][p3]xstack=inputs=4:layout=0_0|512_0|0_512|512_512,'+convert,
        f'{theme}.mp4')
run(capture('c-light',690)+capture('c-dark',690),
    matte(0,'white')+matte(1,'0x151517')+'[p0][p1]hstack,'+convert,'catch.mp4')
if (work/'nav/frame-00000.png').exists():
    run(capture('nav'),'[0:v]'+convert,'header.mp4')
if c2:
    for theme,bg,name in [('light','white','story.mp4'), ('dark','0x151517','story-dark.mp4')]:
        run(capture(f'story-{theme}'),matte(0,bg,896)+'[p0]'+convert,name)

# One portable, offline document. No server, external player, or file access needed.
page = Path(__file__).with_name('Review.html').read_text()
if c2:
    page = page.replace('const c2=false;', 'const c2=true;')
media = ['light.mp4','dark.mp4']
if c2:
    media += ['story.mp4','story-dark.mp4','header.mp4']
for name in media:
    payload = b64encode((out/name).read_bytes()).decode('ascii')
    page = page.replace(f"'{name}'", f"'data:video/mp4;base64,{payload}'")
(out/('OneTwo-C2.html' if c2 else 'OneTwo.html')).write_text(page)
