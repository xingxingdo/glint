#!/bin/bash
set -e
mkdir -p Samples
cd Samples
f(){ ffmpeg -hide_banner -loglevel error -y "$@"; }
f -f lavfi -i testsrc2=size=640x360:rate=24:duration=4 -c:v libx264 -pix_fmt yuv420p -movflags +faststart "Đoạn phim 01.mp4"
f -f lavfi -i testsrc=size=320x480:rate=15:duration=3 -vcodec libx265 -pix_fmt yuv420p -x265-params log-level=error -tag:v hvc1 Portrait.mov
f -i Portrait.mov -c:v ffv1 Demo.mkv
f -i Portrait.mov -c:v mpeg4 Old.avi
f -i Portrait.mov -frames:v 1 "Ảnh dọc.jpg"
f -i "Đoạn phim 01.mp4" -frames:v 1 Landscape.png
f -i Portrait.mov -frames:v 1 Graphic.gif
echo 'test' > file.txt
zip -q 'Archive.zip' file.txt Landscape.png
zip -q 'Documents.zip' file.txt
cd ..
mkdir Matrix
cp Samples/* Matrix/
sips -s format heic Samples/Landscape.png --out Matrix/Photo.HEIC
sips -s format tiff Samples/Landscape.png --out Matrix/Test.tiff
cwebp Samples/Landscape.png -o Matrix/Test.webp
python3 - <<'PY'
from zipfile import ZipFile,ZIP_DEFLATED
from pathlib import Path
p=Path('Matrix')
for n in ['Broken.png','Bad.zip','Bad.mp4']:
    (p/n).write_bytes(b'bad')
with ZipFile(p/'Empty.zip','w'):
    pass
with ZipFile(p/'Nested.zip','w',ZIP_DEFLATED) as z:
    z.writestr('__MACOSX/ignore.jpg',b'bad')
    z.writestr('fake.jpg',b'bad')
    z.write('Samples/Ảnh dọc.jpg','résumé/Ảnh.jpg')
with ZipFile(p/'Large.zip','w',ZIP_DEFLATED) as z:
    z.writestr('huge.png',bytes(18*1024*1024))
    z.write('Samples/Landscape.png','cover.png')
with ZipFile(p/'Paths.zip','w') as z:
    z.write('Samples/Landscape.png','../../NEVER_WRITE.png')
PY
mkdir PanelFixtures
ffmpeg -v error -y -display_rotation:v:0 90 -i 'Samples/Đoạn phim 01.mp4' -f lavfi -i anullsrc=r=44100:cl=stereo -shortest -c:v copy -c:a aac PanelFixtures/Rotated.mp4
ffmpeg -v error -y -f lavfi -i anullsrc=r=44100:cl=stereo -t 3 -c:a aac PanelFixtures/Silent.m4a
