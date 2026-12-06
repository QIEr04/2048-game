"""Generate the original geometric app icon; Pillow is only needed for this script."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import json

root = Path(__file__).resolve().parent / 'App' / 'Assets.xcassets'
icons = root / 'AppIcon.appiconset'
icons.mkdir(parents=True, exist_ok=True)
image = Image.new('RGB', (1024, 1024), '#f7f5ed')
draw = ImageDraw.Draw(image)
draw.rounded_rectangle((104, 104, 920, 920), radius=148, fill='#617e52')
draw.rounded_rectangle((156, 156, 868, 868), radius=110, fill='#dce4be')
font_path = Path('C:/Windows/Fonts/arialbd.ttf')
font = ImageFont.truetype(str(font_path), 240)
box = draw.textbbox((0, 0), '2048', font=font)
draw.text(((1024 - (box[2] - box[0])) / 2 - box[0],
           (1024 - (box[3] - box[1])) / 2 - box[1]), '2048', fill='#3d4238', font=font)
image.save(icons / 'AppIcon.png')
(root / 'Contents.json').write_text(json.dumps({'info': {'author': 'xcode', 'version': 1}}, indent=2))
(icons / 'Contents.json').write_text(json.dumps({
    'images': [{'filename': 'AppIcon.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'}],
    'info': {'author': 'xcode', 'version': 1}}, indent=2))
print('Created 1024px opaque app icon')
