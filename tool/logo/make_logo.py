"""Draws the Showtime logo (an S traced by three rays of light) for every
place that needs a file: Android icons, site icons, notification.

    pip install cairosvg && python tool/logo/make_logo.py

The app and the site's opening screen draw it live instead, from the same
geometry: lib/widgets/showtime_logo.dart and web/index.html.
"""
import math
import os

import cairosvg

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
RES = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
INK = '#0D0D0D'
COLORS = ['#FFF3CF', '#F6C945', '#FF8A2B']
RADIUS, GAP, WIDTH = 15, 7.6, 6.4


def point(cy, r, degrees):
    a = math.radians(degrees)
    return f'{50 + r * math.cos(a):.3f},{cy + r * math.sin(a):.3f}'


def stripe(offset):
    """One ray, in a 100 x 100 square: over the top circle, then under the bottom one."""
    top, bottom = RADIUS + offset, RADIUS - offset
    return (f'M{point(50 - RADIUS, top, -30)}A{top:g},{top:g} 0 1,0 50,{50 + offset:g}'
            f'A{bottom:g},{bottom:g} 0 1,1 {point(50 + RADIUS, bottom, 150)}')


STRIPES = [stripe((i - 1) * GAP) for i in range(3)]


def svg(scale=1.0, corner=0, colors=COLORS):
    rays = ''.join(f'<path d="{d}" fill="none" stroke="{c}" stroke-width="{WIDTH}"/>' for d, c in zip(STRIPES, colors))
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><rect width="100" height="100" rx="{corner}" fill="{INK}"/>'
            f'<g transform="translate(50 50) scale({scale}) translate(-50 -50)">{rays}</g></svg>')


def vector(size, scale, colors, width=WIDTH, stripes=STRIPES):
    """An Android drawable; [scale] is the size of the 100-square in it."""
    offset = size / 2 - 50 * scale
    rays = '\n'.join(f'''        <path
            android:pathData="{d}"
            android:strokeColor="{c}"
            android:strokeWidth="{width}" />''' for d, c in zip(stripes, colors))
    return f'''<?xml version="1.0" encoding="utf-8"?>
<!-- Made by tool/logo/make_logo.py. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="{size}dp"
    android:height="{size}dp"
    android:viewportWidth="{size}"
    android:viewportHeight="{size}">
    <group
        android:scaleX="{scale:g}"
        android:scaleY="{scale:g}"
        android:translateX="{offset:g}"
        android:translateY="{offset:g}">
{rays}
    </group>
</vector>
'''


def write(path, text):
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)


def png(path, size, **kwargs):
    cairosvg.svg2png(svg(**kwargs).encode(), write_to=path, output_width=size, output_height=size)


drawable = os.path.join(RES, 'drawable')
# Of the 108 units of an adaptive icon, launchers show the middle 72.
write(os.path.join(drawable, 'ic_launcher_foreground.xml'), vector(108, .72 * .9, COLORS))
write(os.path.join(drawable, 'ic_launcher_monochrome.xml'), vector(108, .72 * .9, ['#FFFFFF'] * 3))
# In the status bar only the shape is kept, very small: wider gaps.
thin = [stripe((i - 1) * 8.4) for i in range(3)]
write(os.path.join(drawable, 'ic_stat_showtime.xml'), vector(24, .235, ['#FFFFFF'] * 3, 5.6, thin))

for density, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    png(os.path.join(RES, f'mipmap-{density}', 'ic_launcher.png'), size, scale=.9, corner=22)

web = os.path.join(ROOT, 'web')
for size in (192, 512):
    png(os.path.join(web, 'icons', f'Icon-{size}.png'), size, scale=.9)
    # Maskable icons may be cut to a circle of 80%.
    png(os.path.join(web, 'icons', f'Icon-maskable-{size}.png'), size, scale=.74)
png(os.path.join(web, 'favicon.png'), 48, corner=22)
write(os.path.join(web, 'favicon.svg'), svg(corner=22) + '\n')
