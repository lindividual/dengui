"""DengUI wordmark geometry: font-outline extraction, shaping, contour splitting.

All output paths are baked SVG path data in 'design units' where the serif em = 1000.
Sources (used only as skeletons; final SVGs contain paths, no font references):
  - Iowan Old Style Bold (macOS system supplemental) for the literary serif
  - Avenir Next Demi Bold (macOS system) for the engineered sans
"""
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

SERIF = '/System/Library/Fonts/Supplemental/Iowan Old Style.ttc'
SERIF_IDX = 1  # Bold
SANS = '/System/Library/Fonts/Avenir Next.ttc'
SANS_IDX = 2  # Demi Bold
EM = 1000.0
SERIF_SCALE = EM / 2048.0
SANS_EM = 860.0
SANS_SCALE = SANS_EM / 1000.0
BASELINE = 760.0  # y coordinate of baseline in local composition space

def num(v):
    s = f'{v:.2f}'.rstrip('0').rstrip('.')
    return '0' if s in ('-0', '') else s

class Face:
    def __init__(self, path, idx, scale):
        self.font = TTFont(path, fontNumber=idx)
        self.glyphset = self.font.getGlyphSet()
        self.cmap = self.font.getBestCmap()
        self.hmtx = self.font['hmtx']
        self.scale = scale
        self.upem = self.font['head'].unitsPerEm

    def advance(self, ch):
        g = self.cmap[ord(ch)]
        return self.hmtx[g][0] * self.scale

    def contours(self, ch, x, baseline=BASELINE, scale=None):
        """Return (joined_path, [per-contour path strings], bounds_in_design_units)."""
        s = self.scale if scale is None else scale
        g = self.cmap[ord(ch)]
        glyph = self.glyphset[g]
        pen = SVGPathPen(self.glyphset, ntos=num)
        tpen = TransformPen(pen, (s, 0, 0, -s, x, baseline))
        glyph.draw(tpen)
        d = pen.getCommands()
        parts = [p.strip() + 'Z' for p in d.split('Z') if p.strip()]
        bp = BoundsPen(self.glyphset)
        glyph.draw(bp)
        bx0, by0, bx1, by1 = bp.bounds
        bounds = (x + bx0 * s, baseline - by1 * s, x + bx1 * s, baseline - by0 * s)
        return d, parts, bounds

    def glyph_bbox(self, ch):
        g = self.cmap[ord(ch)]
        bp = BoundsPen(self.glyphset)
        self.glyphset[g].draw(bp)
        return bp.bounds


def union(boxes):
    return (min(b[0] for b in boxes), min(b[1] for b in boxes),
            max(b[2] for b in boxes), max(b[3] for b in boxes))


def make_group(d, fill):
    return f'<path fill="{fill}" d="{d}"/>'
