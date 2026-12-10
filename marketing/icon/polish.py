"""Dian Dian icon, polished: 1a (the paw whose beans are dots, on dotted notebook paper) and 2b (the cat as one of
four dots). SVG masters at 1024, rendered with rsvg-convert; a sheet and a home-screen mock-up."""
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parents[1] / 'out' / 'icon' / 'polished'
OUT.mkdir(parents=True, exist_ok=True)
Y, G, B, P, Y2 = '#FFD43B', '#8CE99A', '#74C0FC', '#E599F7', '#FFEC99'
PINK = '#F7A1BA'
EAR = '#F9B4C6'
BLUSH = '#FBB3C5'
LINE = '#5E5A6E'
CREAM = '#FFF6E8'
PAPER_DOT = '#E9DCC5'
SHADOW = '#EFE1CA'


def doc(body, bg=CREAM, grid=PAPER_DOT, step=64):
    dots = ''
    if grid:
        dots = ''.join(f'<circle cx="{x}" cy="{y}" r="5.5" fill="{grid}"/>' for x in range(step // 2, 1024, step) for y in range(step // 2, 1024, step))
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><rect width="1024" height="1024" fill="{bg}"/>{dots}{body}</svg>'


def filled(shapes, fill, **extra):
    attrs = ' '.join(f'{k.replace("_", "-")}="{v}"' for k, v in extra.items())
    return ''.join(s.replace('/>', f' fill="{fill}" {attrs}/>') for s in shapes)


def sticker(shapes, w, shadow=(12, 18)):
    """A white sticker: a soft flat shadow, one outline around the union, the white on top."""
    sx, sy = shadow
    out = f'<g transform="translate({sx} {sy})">{filled(shapes, SHADOW, stroke=SHADOW, stroke_width=w * 2, stroke_linejoin="round")}</g>' if shadow else ''
    out += filled(shapes, LINE, stroke=LINE, stroke_width=w * 2, stroke_linejoin='round')
    return out + filled(shapes, '#FFFFFF')


def shine(cx, cy, rx, ry, rot=0, o=0.75):
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" transform="rotate({rot} {cx} {cy})" fill="#FFFFFF" opacity="{o}"/>'


def paw(cx, cy, s, beans=(Y, G, B, P), rot=-8):
    toes = [(-178, -98, -30), (-68, -192, -10), (68, -192, 10), (178, -98, 30)]
    shapes = [f'<ellipse cx="{x}" cy="{y}" rx="86" ry="100" transform="rotate({r} {x} {y})"/>' for x, y, r in toes]
    shapes.append('<path d="M -228 62 C -228 -196 228 -196 228 62 C 228 206 126 258 0 258 C -126 258 -228 206 -228 62 Z"/>')
    body = sticker(shapes, 19)
    for (x, y, r), c in zip(toes, beans):
        body += f'<ellipse cx="{x}" cy="{y + 8}" rx="50" ry="60" transform="rotate({r} {x} {y + 8})" fill="{c}"/>'
        body += shine(x - 16, y - 16, 12, 8, r - 35)
    pad = 'M 0 -6 C 74 -6 146 44 146 116 C 146 166 104 182 72 164 C 50 192 -50 192 -72 164 C -104 182 -146 166 -146 116 C -146 44 -74 -6 0 -6 Z'
    body += f'<path d="{pad}" transform="translate(0 30)" fill="{PINK}"/>'
    body += shine(-62, 92, 24, 14, -25, 0.7)
    return f'<g transform="translate({cx} {cy}) rotate({rot}) scale({s})">{body}</g>'


def cat(cx, cy, r, shadow=True):
    def p(*pts):
        return ' '.join(f'{a * r:.1f}' for a in pts)
    head = f'<path d="M {p(-1.06, 0.12)} C {p(-1.06, -0.80, 1.06, -0.80, 1.06, 0.12)} C {p(1.06, 0.68, 0.62, 0.90, 0, 0.90)} C {p(-0.62, 0.90, -1.06, 0.68, -1.06, 0.12)} Z"/>'
    ear_l = f'<path d="M {p(-0.98, -0.18)} C {p(-1.02, -0.58, -0.96, -0.90, -0.80, -0.99)} C {p(-0.66, -1.03, -0.46, -0.84, -0.26, -0.60)} Z"/>'
    ear_r = f'<path d="M {p(0.98, -0.18)} C {p(1.02, -0.58, 0.96, -0.90, 0.80, -0.99)} C {p(0.66, -1.03, 0.46, -0.84, 0.26, -0.60)} Z"/>'
    w = r * 0.075
    body = sticker([ear_l, ear_r, head], w, shadow=(r * 0.07, r * 0.10) if shadow else None)
    body += f'<path d="M {p(-0.78, -0.42)} C {p(-0.80, -0.66, -0.76, -0.80, -0.69, -0.84)} C {p(-0.61, -0.85, -0.51, -0.74, -0.41, -0.62)} Z" fill="{EAR}"/>'
    body += f'<path d="M {p(0.78, -0.42)} C {p(0.80, -0.66, 0.76, -0.80, 0.69, -0.84)} C {p(0.61, -0.85, 0.51, -0.74, 0.41, -0.62)} Z" fill="{EAR}"/>'
    for sx in (-1, 1):
        ex, ey = sx * 0.40 * r, 0.06 * r
        body += f'<circle cx="{ex}" cy="{ey}" r="{0.12 * r}" fill="{LINE}"/>'
        body += f'<circle cx="{ex + 0.04 * r}" cy="{ey - 0.045 * r}" r="{0.042 * r}" fill="#FFFFFF"/>'
        body += f'<ellipse cx="{sx * 0.66 * r}" cy="{0.34 * r}" rx="{0.17 * r}" ry="{0.10 * r}" fill="{BLUSH}"/>'
    body += (f'<path d="M {p(-0.15, 0.27)} Q {p(-0.075, 0.39, 0, 0.27)} Q {p(0.075, 0.39, 0.15, 0.27)}" fill="none" stroke="{LINE}" '
             f'stroke-width="{r * 0.06}" stroke-linecap="round" stroke-linejoin="round"/>')
    return f'<g transform="translate({cx} {cy})">{body}</g>'


def four(colors, paper=False):
    body = ''
    for (x, y), c in zip([(310, 310), (714, 310), (310, 714)], colors):
        body += f'<circle cx="{x}" cy="{y}" r="172" fill="{c}"/>'
    body += cat(714, 730, 176)
    return doc(body, grid=PAPER_DOT if paper else None)


VARIANTS = {
    '1a': doc(paw(530, 556, 1.18)),
    '2b': four([Y, B, P]),
    '2b-vert': four([Y, G, B]),
    '2b-papier': four([Y, B, P], paper=True),
}


def mask(im, size):
    im = im.resize((size, size), Image.LANCZOS)
    m = Image.new('L', (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], radius=int(size * 4 * 0.2237), fill=255)
    m = m.resize((size, size), Image.LANCZOS)
    out = Image.new('RGBA', (size, size))
    out.paste(im.convert('RGB'), (0, 0), m)
    return out


def font(size):
    for f in ['/System/Library/Fonts/SFNS.ttf', '/System/Library/Fonts/Helvetica.ttc']:
        try:
            return ImageFont.truetype(f, size)
        except OSError:
            continue
    return ImageFont.load_default()


OTHERS = ['#3478F6', '#34C759', '#FF9500', '#FF3B30', '#AF52DE', '#5AC8FA', '#FFCC00', '#1C1C1E', '#FF2D55', '#30B0C7', '#8E8E93']


def home(icons, wall, text, path):
    """A home screen at @3x: 4 columns of 180 px icons (60 pt), labels under them; ours among the others."""
    cols, size, gx, gy = 4, 180, 270, 330
    rows = 3
    W, H = cols * gx + 60, rows * gy + 60
    im = Image.new('RGB', (W, H), wall)
    d = ImageDraw.Draw(im)
    f = font(34)
    k = 0
    slots = {(1, 1): icons[0]} | ({(2, 2): icons[1]} if len(icons) > 1 else {})
    for r in range(rows):
        for c in range(cols):
            x, y = 30 + c * gx + (gx - size) // 2, 40 + r * gy
            if (r, c) in slots:
                ic = mask(slots[(r, c)], size)
                im.paste(ic, (x, y), ic)
                label = 'Dian Dian'
            else:
                d.rounded_rectangle([x, y, x + size, y + size], radius=int(size * 0.2237), fill=OTHERS[k % len(OTHERS)])
                label = 'App'
                k += 1
            tw = d.textlength(label, font=f)
            d.text((x + (size - tw) / 2, y + size + 14), label, fill=text, font=f)
    im.save(path)


def main():
    masters = {}
    for name, content in VARIANTS.items():
        svg = OUT / f'icon-{name}.svg'
        svg.write_text(content)
        png = OUT / f'icon-{name}.png'
        subprocess.run(['rsvg-convert', '-w', '1024', '-h', '1024', str(svg), '-o', str(png)], check=True)
        masters[name] = Image.open(png).convert('RGB')
    names = list(masters)
    sheet = Image.new('RGB', (len(names) * 540, 600), '#FFFFFF')
    d = ImageDraw.Draw(sheet)
    for i, n in enumerate(names):
        ic = mask(masters[n], 500)
        sheet.paste(ic, (i * 540 + 20, 20), ic)
        d.text((i * 540 + 24, 540), n, fill='#333333', font=font(30))
    sheet.save(OUT / 'sheet.png')
    for wall, text, tag in [('#C9DAF0', '#FFFFFF', 'clair'), ('#15151C', '#FFFFFF', 'sombre')]:
        home([masters['1a'], masters['2b']], wall, text, OUT / f'home-{tag}.png')


if __name__ == '__main__':
    main()
