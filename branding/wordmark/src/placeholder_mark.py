"""Temporary D-shaped folding book-lamp mark used ONLY to lay out the wordmark system.
The lead/mark-designer's selected mark replaces this via src/swap_mark.py.
All ids are prefixed dgph- so they stay unique when inlined.
"""
import math, os

INK='#15202e'
PREFIX='dgph'

def num(v):
    s=f'{v:.2f}'.rstrip('0').rstrip('.')
    return '0' if s in ('-0','') else s

def defs(prefix=PREFIX):
    return f'''<defs>
<linearGradient id="{prefix}-page" x1="20.5" y1="30.5" x2="46" y2="30.5" gradientUnits="userSpaceOnUse">
  <stop offset="0" stop-color="#FFC96F"/><stop offset=".33" stop-color="#F7DBA0"/><stop offset=".72" stop-color="#F7E9CC"/><stop offset="1" stop-color="#FFF8E9"/>
</linearGradient>
<radialGradient id="{prefix}-glow" cx="20.5" cy="30.5" r="16" gradientUnits="userSpaceOnUse">
  <stop offset="0" stop-color="#FFE9B0" stop-opacity=".92"/><stop offset=".5" stop-color="#FFC66A" stop-opacity=".48"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/>
</radialGradient>
<linearGradient id="{prefix}-tile" x1="8" y1="4" x2="52" y2="60" gradientUnits="userSpaceOnUse">
  <stop offset="0" stop-color="#1C3049"/><stop offset=".5" stop-color="#12243a"/><stop offset="1" stop-color="#0A1624"/>
</linearGradient>
<clipPath id="{prefix}-bowlclip"><path d="M20.5 5 A25.5 25.5 0 0 1 20.5 56 Z"/></clipPath>
</defs>'''

def bare_group(prefix=PREFIX):
    return f'''<g id="mark-bare">
  <path d="M20.5 5 A25.5 25.5 0 0 1 20.5 56 Z" fill="url(#{prefix}-page)"/>
  <g clip-path="url(#{prefix}-bowlclip)">
    <path d="M20.5 30.5 L30 7 M20.5 30.5 L40 15 M20.5 30.5 L46 30.5 M20.5 30.5 L40 46 M20.5 30.5 L30 54" fill="none" stroke="#3A2E1D" stroke-opacity=".24" stroke-width=".55"/>
    <circle cx="20.5" cy="30.5" r="17" fill="url(#{prefix}-glow)"/>
  </g>
  <path d="M20.5 5 A25.5 25.5 0 0 1 20.5 56" fill="none" stroke="#15202e" stroke-width="2.15" stroke-linecap="round"/>
  <rect x="9.2" y="4" width="11.6" height="52.5" rx="2.7" fill="#15202e"/>
  <rect x="19" y="8.5" width="1.15" height="43.5" rx=".58" fill="#F5C878" opacity=".9"/>
  <rect x="10.4" y="10.2" width="3.7" height="40" rx="1.85" fill="#FFF6E2" opacity=".075"/>
  <path d="M12.4 54.5 h5.1 v8 l-2.55 -2.15 L12.4 62.5 Z" fill="#D74C20"/>
</g>'''

def badge_inner(prefix=PREFIX):
    return f'<g transform="translate(32 32) scale(.80) translate(-27.5 -33.3)">{bare_group(prefix)}</g>'

def badge_group(prefix=PREFIX, ring=.30):
    return f'''<g id="mark-badge">
  <rect x="3" y="3" width="58" height="58" rx="14" fill="url(#{prefix}-tile)"/>
  <rect x="3.5" y="3.5" width="57" height="57" rx="13.5" fill="none" stroke="#F5C878" stroke-opacity="{ring}" stroke-width="1"/>
  {badge_inner(prefix)}
</g>'''

def svg(doc, title='DengUI placeholder mark'):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" role="img" aria-label="{title}">\n{defs()}\n{doc}\n</svg>\n'

def icon(radius=0, halo=True, name='icon'):
    clip = '<clipPath id="dgph-iconclip"><rect width="64" height="64"' + (f' rx="{radius}"' if radius else '') + '/></clipPath>'
    halo_def = ''
    halo_use = ''
    if halo:
        halo_def = '<radialGradient id="dgph-iconhalo" cx="34" cy="32" r="24" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#FFC66A" stop-opacity=".22"/><stop offset="1" stop-color="#FFC66A" stop-opacity="0"/></radialGradient>'
        halo_use = '<circle cx="34" cy="32" r="24" fill="url(#dgph-iconhalo)"/>'
    d = defs().replace('</defs>', clip + halo_def + '</defs>')
    inner = f'<g transform="translate(32 34) scale(.88) translate(-27.5 -33.3)">{bare_group()}</g>'
    body = f'''<g clip-path="url(#dgph-iconclip)">
  <rect width="64" height="64" fill="#0C1828"/>
  <rect x="-8" y="-8" width="80" height="80" fill="url(#dgph-tile)"/>
  {halo_use}
  {inner}
</g>'''
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64">\n{d}\n{body}\n</svg>\n'

if __name__=='__main__':
    out='branding/wordmark/mark/placeholder'
    os.makedirs(out, exist_ok=True)
    open(f'{out}/mark-bare-light.svg','w').write(svg(bare_group()))
    open(f'{out}/mark-badge.svg','w').write(svg(badge_group()))
    open(f'{out}/mark-badge-dark.svg','w').write(svg(badge_group(ring=.42)))
    open(f'{out}/mark-icon-square.svg','w').write(icon(0))
    open(f'{out}/mark-icon-rounded.svg','w').write(icon(14))
    print('placeholder mark written')
