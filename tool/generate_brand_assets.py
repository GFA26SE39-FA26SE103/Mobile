"""Render the approved native SVG into app icons. Requires Python + Pillow only."""
from pathlib import Path
import re
import xml.etree.ElementTree as ET

from PIL import Image, ImageColor, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'assets/branding/logo.svg'
SVG = '{http://www.w3.org/2000/svg}'


def sample_path(data):
    tokens = re.findall(r'[A-Za-z]|-?\d+(?:\.\d+)?', data)
    point = (0.0, 0.0)
    control = None
    points = []
    index = 0
    while index < len(tokens):
        command = tokens[index]
        index += 1
        count = {'M': 2, 'H': 1, 'C': 6, 'S': 4}[command]
        values = list(map(float, tokens[index:index + count]))
        index += count
        if command == 'M':
            point = tuple(values)
            points.append(point)
            control = None
        elif command == 'H':
            point = (values[0], point[1])
            points.append(point)
            control = None
        else:
            if command == 'C':
                first, second, end = tuple(values[:2]), tuple(values[2:4]), tuple(values[4:])
            else:
                first = tuple(2 * p - c for p, c in zip(point, control)) if control else point
                second, end = tuple(values[:2]), tuple(values[2:])
            for step in range(1, 49):
                t = step / 48
                points.append(tuple((1-t)**3*p + 3*(1-t)**2*t*a + 3*(1-t)*t*t*b + t**3*q
                                    for p, a, b, q in zip(point, first, second, end)))
            point, control = end, second
    return points


def render(size, rounded):
    root = ET.parse(SOURCE).getroot()
    rect, path, dot = (root.find(SVG + tag) for tag in ('rect', 'path', 'circle'))
    scale = size * 4 / 64
    color = ImageColor.getrgb(rect.attrib['fill'])
    image = Image.new('RGBA', (size * 4, size * 4), (0, 0, 0, 0) if rounded else (*color, 255))
    draw = ImageDraw.Draw(image)
    if rounded:
        x, y, width, height, radius = (float(rect.attrib[k]) for k in ('x', 'y', 'width', 'height', 'rx'))
        draw.rounded_rectangle((x*scale, y*scale, (x+width)*scale, (y+height)*scale), radius*scale, fill=color)
    points = [(x*scale, y*scale) for x, y in sample_path(path.attrib['d'])]
    stroke = ImageColor.getrgb(path.attrib['stroke'])
    radius = float(path.attrib['stroke-width']) * scale / 2
    draw.line(points, fill=stroke, width=round(2*radius), joint='curve')
    for x, y in (points[0], points[-1]):
        draw.ellipse((x-radius, y-radius, x+radius, y+radius), fill=stroke)
    x, y, radius = (float(dot.attrib[k])*scale for k in ('cx', 'cy', 'r'))
    draw.ellipse((x-radius, y-radius, x+radius, y+radius), fill=dot.attrib['fill'])
    image = image.resize((size, size), Image.Resampling.LANCZOS)
    return image if rounded else image.convert('RGB')


def main():
    render(256, rounded=True).save(ROOT / 'assets/branding/logo.png', optimize=True)
    for density, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
        render(size, rounded=True).save(ROOT / f'android/app/src/main/res/mipmap-{density}/ic_launcher.png', optimize=True)
    print('Generated in-app logo and 5 Android launcher sizes. No app build is run.')


if __name__ == '__main__':
    main()
