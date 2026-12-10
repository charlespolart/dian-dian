"""Nine cute cat heads for the 3 dots + cat icon; the dots: Good, Okay, Meh of the Mood template."""
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw

import polish as base
from polish import doc, mask, font, PAPER_DOT, EAR, BLUSH, Y, G, B, P

OUT = Path(__file__).resolve().parents[1] / 'out' / 'icon' / 'cats'
OUT.mkdir(parents=True, exist_ok=True)
GREY = '#5E5A6E'
BROWN = '#6E5248'
SHADOW = '#EFE1CA'


def sticker(shapes, w, line, fill, shadow):
    def filled(color, stroke=None):
        extra = f' stroke="{stroke}" stroke-width="{w * 2}" stroke-linejoin="round"' if stroke else ''
        return ''.join(s.replace('/>', f' fill="{color}"{extra}/>') for s in shapes)
    sx, sy = shadow
    return f'<g transform="translate({sx} {sy})">{filled(SHADOW, SHADOW)}</g>' + filled(line, line) + filled(fill)


def cat(cx, cy, r, eyes='dot', mouth='w', blush='oval', ears='round', patch=None, line=GREY, fur='#FFFFFF', paws=False, uid='c'):
    def p(*pts):
        return ' '.join(f'{a * r:.1f}' for a in pts)
    tip = -0.99 if ears == 'round' else -0.86
    head_d = f'M {p(-1.06, 0.12)} C {p(-1.06, -0.80, 1.06, -0.80, 1.06, 0.12)} C {p(1.06, 0.68, 0.62, 0.90, 0, 0.90)} C {p(-0.62, 0.90, -1.06, 0.68, -1.06, 0.12)} Z'
    head = f'<path d="{head_d}"/>'
    ear_l = f'<path d="M {p(-0.98, -0.18)} C {p(-1.02, -0.58, -0.96, tip + 0.09, -0.80, tip)} C {p(-0.66, tip - 0.04, -0.46, -0.84, -0.26, -0.60)} Z"/>'
    ear_r = f'<path d="M {p(0.98, -0.18)} C {p(1.02, -0.58, 0.96, tip + 0.09, 0.80, tip)} C {p(0.66, tip - 0.04, 0.46, -0.84, 0.26, -0.60)} Z"/>'
    w = r * 0.075
    shapes = [ear_l, ear_r, head]
    body = sticker(shapes, w, line, fur, (r * 0.07, r * 0.10))
    if patch:
        body += f'<clipPath id="{uid}"><path d="{head_d}"/></clipPath>'
        body += f'<g clip-path="url(#{uid})"><ellipse cx="{0.62 * r}" cy="{-0.62 * r}" rx="{0.62 * r}" ry="{0.52 * r}" fill="{patch}"/></g>'
        body += ear_r.replace('/>', f' fill="{patch}"/>')
    itip = tip + 0.15
    for sx in (-1, 1):
        if not (patch and sx == 1):
            body += f'<path d="M {p(sx * 0.78, -0.42)} C {p(sx * 0.80, -0.66, sx * 0.76, itip + 0.04, sx * 0.69, itip)} C {p(sx * 0.61, itip - 0.01, sx * 0.51, -0.74, sx * 0.41, -0.62)} Z" fill="{EAR}"/>'
    sw = r * 0.075
    for sx in (-1, 1):
        ex, ey = sx * 0.40 * r, 0.06 * r
        kind = eyes if eyes != 'wink' else ('happy' if sx == -1 else 'dot')
        if kind == 'dot':
            body += f'<circle cx="{ex}" cy="{ey}" r="{0.12 * r}" fill="{line}"/><circle cx="{ex + 0.04 * r}" cy="{ey - 0.045 * r}" r="{0.042 * r}" fill="#FFFFFF"/>'
        elif kind == 'sparkle':
            body += (f'<ellipse cx="{ex}" cy="{ey}" rx="{0.15 * r}" ry="{0.18 * r}" fill="{line}"/>'
                     f'<circle cx="{ex + 0.05 * r}" cy="{ey - 0.07 * r}" r="{0.06 * r}" fill="#FFFFFF"/>'
                     f'<circle cx="{ex - 0.06 * r}" cy="{ey + 0.07 * r}" r="{0.03 * r}" fill="#FFFFFF"/>')
        elif kind == 'happy':
            body += f'<path d="M {ex - 0.13 * r} {ey + 0.05 * r} Q {ex} {ey - 0.16 * r} {ex + 0.13 * r} {ey + 0.05 * r}" fill="none" stroke="{line}" stroke-width="{sw}" stroke-linecap="round"/>'
        elif kind == 'sleepy':
            body += f'<path d="M {ex - 0.13 * r} {ey - 0.02 * r} Q {ex} {ey + 0.14 * r} {ex + 0.13 * r} {ey - 0.02 * r}" fill="none" stroke="{line}" stroke-width="{sw}" stroke-linecap="round"/>'
        bx, by = sx * 0.66 * r, 0.34 * r
        body += f'<ellipse cx="{bx}" cy="{by}" rx="{0.17 * r}" ry="{0.10 * r}" fill="{BLUSH}"/>'
        if blush == 'lines':
            for k in (-1, 0, 1):
                x = bx + k * 0.07 * r
                body += f'<path d="M {x + 0.02 * r} {by - 0.05 * r} L {x - 0.02 * r} {by + 0.05 * r}" stroke="#EE8FA8" stroke-width="{r * 0.03}" stroke-linecap="round"/>'
    mw = r * 0.06
    if mouth in ('w', 'tongue'):
        if mouth == 'tongue':
            body += f'<path d="M {p(-0.07, 0.31)} Q {p(-0.07, 0.46, 0, 0.46)} Q {p(0.07, 0.46, 0.07, 0.31)} Z" fill="#F57F9C"/>'
        body += (f'<path d="M {p(-0.15, 0.27)} Q {p(-0.075, 0.39, 0, 0.27)} Q {p(0.075, 0.39, 0.15, 0.27)}" fill="none" stroke="{line}" '
                 f'stroke-width="{mw}" stroke-linecap="round" stroke-linejoin="round"/>')
    elif mouth == 'small':
        body += f'<path d="M {p(-0.07, 0.27)} Q {p(0, 0.36, 0.07, 0.27)}" fill="none" stroke="{line}" stroke-width="{mw}" stroke-linecap="round"/>'
    elif mouth == 'o':
        body += f'<ellipse cx="0" cy="{0.31 * r}" rx="{0.06 * r}" ry="{0.07 * r}" fill="{line}"/>'
    if paws:
        for sx in (-1, 1):
            px, py = sx * 0.46 * r, 0.84 * r
            paw = f'<path d="M {px - 0.24 * r} {py + 0.10 * r} C {px - 0.26 * r} {py - 0.16 * r} {px + 0.26 * r} {py - 0.16 * r} {px + 0.24 * r} {py + 0.10 * r} Z"/>'
            body += sticker([paw], w * 0.9, line, fur, (0, 0))
            for k in (-1, 1):
                x = px + k * 0.085 * r
                body += f'<path d="M {x} {py - 0.10 * r} L {x} {py - 0.03 * r}" stroke="{line}" stroke-width="{r * 0.035}" stroke-linecap="round"/>'
    return f'<g transform="translate({cx} {cy})">{body}</g>'


def icon(dots=(Y, G, B), **face):
    body = ''
    for (x, y), c in zip([(310, 310), (714, 310), (310, 714)], dots):
        body += f'<circle cx="{x}" cy="{y}" r="172" fill="{c}"/>'
    body += cat(714, 730, 176, **face)
    return doc(body, grid=PAPER_DOT)


CATS = {
    '1 classique': dict(),
    '2 content': dict(eyes='happy', blush='lines'),
    '3 kawaii': dict(eyes='sparkle', mouth='small'),
    '4 dodo': dict(eyes='sleepy', mouth='small', blush='lines'),
    '5 clin d\'oeil': dict(eyes='wink', mouth='tongue'),
    '6 tigré': dict(patch='#F8C99A'),
    '7 tache couleur': dict(eyes='happy', patch=P),
    '8 trait brun': dict(line=BROWN, fur='#FFFCF5', eyes='sparkle', blush='lines'),
    '9 petites pattes': dict(paws=True, eyes='happy'),
}


def main():
    names = list(CATS)
    cols, cw, ch = 3, 600, 620
    sheet = Image.new('RGB', (cols * cw, ((len(names) + cols - 1) // cols) * ch), '#FFFFFF')
    d = ImageDraw.Draw(sheet)
    for i, name in enumerate(names):
        slug = name.split()[0]
        svg = OUT / f'cat-{slug}.svg'
        svg.write_text(icon(**CATS[name], uid=f'c{slug}') if CATS[name].get('patch') else icon(**CATS[name]))
        png = OUT / f'cat-{slug}.png'
        subprocess.run(['rsvg-convert', '-w', '1024', '-h', '1024', str(svg), '-o', str(png)], check=True)
        im = Image.open(png)
        x, y = (i % cols) * cw, (i // cols) * ch
        big = mask(im, 440)
        sheet.paste(big, (x + 20, y + 20), big)
        small = mask(im, 100)
        sheet.paste(small, (x + 480, y + 20), small)
        tiny = mask(im, 58)
        sheet.paste(tiny, (x + 500, y + 140), tiny)
        d.text((x + 24, y + 474), name, fill='#333333', font=font(34))
    sheet.save(OUT / 'sheet.png')
    # Close-ups of the heads, to judge the faces.
    heads = Image.new('RGB', (cols * 400, ((len(names) + cols - 1) // cols) * 400), '#FFFFFF')
    for i, name in enumerate(names):
        im = Image.open(OUT / f'cat-{name.split()[0]}.png').crop((512, 512, 1004, 1004)).resize((380, 380), Image.LANCZOS)
        heads.paste(im, ((i % cols) * 400 + 10, (i // cols) * 400 + 10))
    heads.save(OUT / 'heads.png')


if __name__ == '__main__':
    main()
