"""Rebuilds the self-hosted fonts in public/assets/fonts/.

The site used to load Archivo and Public Sans from Google Fonts. These are the same
fonts (SIL Open Font License), served from the site itself so the page does not wait
on another company's servers.

  Archivo      variable, weight 500-800 and width 100-125 (what the page uses), Latin and Latin Extended
  Public Sans  variable, weight 100-900 as published, Latin and Latin Extended

How to rebuild (only needed if the fonts ever change):
  npm install @fontsource-variable/archivo @fontsource-variable/public-sans
  pip install fonttools brotli
  python3 scripts/build-fonts.py ./node_modules ./public/assets/fonts
"""
import io, os, sys
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools import subset

NODE, OUT = sys.argv[1].rstrip('/') + '/', sys.argv[2]
os.makedirs(OUT, exist_ok=True)
# the same unicode ranges Google Fonts used for these subsets
LATIN = 'U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+0304,U+0308,U+0329,U+2000-206F,U+20AC,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,U+FFFD'
LEXT = 'U+0100-02BA,U+02BD-02C5,U+02C7-02CC,U+02CE-02D7,U+02DD-02FF,U+0304,U+0308,U+0329,U+1D00-1DBF,U+1E00-1E9F,U+1EF2-1EFF,U+2020,U+20A0-20AB,U+20AD-20C4,U+2113,U+2C60-2C7F,U+A720-A7FF'

def codepoints(spec):
    out = []
    for part in spec.split(','):
        a, _, b = part.replace('U+', '').partition('-')
        out += range(int(a, 16), int(b or a, 16) + 1)
    return out

def reload(font):
    buf = io.BytesIO(); font.flavor = None; font.save(buf); buf.seek(0)
    return TTFont(buf)

def build(src, unicodes, dst, limits=None):
    font = TTFont(src)
    opt = subset.Options()
    opt.layout_features = ['*']; opt.notdef_outline = True; opt.glyph_names = False
    opt.name_IDs = [1, 2, 3, 4, 6]; opt.drop_tables += ['DSIG', 'STAT']; opt.hinting = True
    sub = subset.Subsetter(opt); sub.populate(unicodes=codepoints(unicodes)); sub.subset(font)
    font = reload(font)
    if limits:  # drop the narrower-than-normal widths the page never uses
        font = reload(instancer.instantiateVariableFont(font, limits, inplace=False))
    font.flavor = 'woff2'; font.save(dst)
    print(os.path.basename(dst), os.path.getsize(dst), 'bytes')

A = NODE + '@fontsource-variable/archivo/files/archivo-%s-wdth-normal.woff2'
P = NODE + '@fontsource-variable/public-sans/files/public-sans-%s-wght-normal.woff2'
build(A % 'latin', LATIN, OUT + '/archivo-latin.woff2', {'wdth': (100, 125)})
build(A % 'latin-ext', LEXT, OUT + '/archivo-latin-ext.woff2', {'wdth': (100, 125)})
build(P % 'latin', LATIN, OUT + '/public-sans-latin.woff2')
build(P % 'latin-ext', LEXT, OUT + '/public-sans-latin-ext.woff2')
