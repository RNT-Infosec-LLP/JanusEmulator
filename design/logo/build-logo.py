"""Generates the Janus logo SVGs (app icon + day/night marks). Edit here, then run scripts in README of design/logo."""
SHELL = ("M512 236 L604 244 L682 280 L730 342 L748 430 L742 520 L720 596 "
         "L686 656 L632 716 L568 762 L512 776 Z")              # right half of helmet, front view
PLATE = ("M512 368 L616 376 L684 414 L676 500 L636 548 L610 622 "
         "L568 676 L512 694")                                   # faceplate seam, right half
ANT   = (604, 248, 676, 150)                                   # antenna: base x,y -> tip x,y (right side)
EYE   = (606, 452, 30)                                         # cx, cy, r (right side)


def defs(glow):
    g = '''<filter id="glow" x="-30%" y="-30%" width="160%" height="160%">
      <feGaussianBlur stdDeviation="12" result="b"/>
      <feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge>
    </filter>''' if glow else ''
    return f'''<defs>
    <linearGradient id="left" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#A8EEFF"/><stop offset="1" stop-color="#B8F5D8"/></linearGradient>
    <linearGradient id="right" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#D2C6FF"/><stop offset="1" stop-color="#FFC8DE"/></linearGradient>
    <radialGradient id="plate" cx="0.5" cy="0.4" r="0.75"><stop offset="0" stop-color="#232741"/><stop offset="1" stop-color="#0F111C"/></radialGradient>
    {g}
  </defs>'''

def half(fill, ink, outline, ant_color):
    bx,by,tx,ty = ANT; cx,cy,r = EYE
    o = f' stroke="{ink}" stroke-width="12" stroke-linejoin="round"' if outline else ''
    ant_under = f'<line x1="{bx}" y1="{by}" x2="{tx}" y2="{ty}" stroke="{ink}" stroke-width="40" stroke-linecap="round"/>' if outline else ''
    return f'''{ant_under}<line x1="{bx}" y1="{by}" x2="{tx}" y2="{ty}" stroke="{ant_color}" stroke-width="24" stroke-linecap="round"/>
      <path d="{SHELL}" fill="url(#{fill})"{o}/>'''

def details(ink, glow):
    cx,cy,r = EYE
    g = ' filter="url(#glow)"' if glow else ''
    plate = PLATE + " Z"
    def side(eye_color):
        return f'''<path d="{plate}" fill="{ink}" stroke="{ink}" stroke-width="10" stroke-linejoin="round"/>
      <circle cx="{cx}" cy="{cy}" r="{r}" fill="{eye_color}"{g}/>
      <line x1="706" y1="540" x2="688" y2="586" stroke="{ink}" stroke-width="12" stroke-linecap="round" opacity="0.55"/>
      <line x1="560" y1="626" x2="532" y2="626" stroke="{eye_color}" stroke-width="10" stroke-linecap="round" opacity="0.8"/>'''
    return f'''<g>{side("#F2EEFF")}</g>
    <g transform="translate(1024 0) scale(-1 1)">{side("#E8FBFF")}</g>'''

def mark(ink, outline, glow):
    g = ' filter="url(#glow)"' if glow else ''
    return f'''<g{g}>
    <g>{half("right", ink, outline, "#D2C6FF")}</g>
    <g transform="translate(1024 0) scale(-1 1)">{half("left", ink, outline, "#A8EEFF")}</g>
  </g>
  <rect x="505" y="236" width="14" height="540" fill="{ink}"/>
  {details(ink, glow)}'''

icon = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <title>Janus Emulator — app icon</title>
  {defs(True)}
  <rect x="100" y="100" width="824" height="824" rx="186" fill="url(#plate)"/>
  <g transform="translate(512 548) scale(0.92) translate(-512 -463)">
  {mark("#0F111C", False, True)}
  </g>
</svg>
'''
vb = 'viewBox="220 120 584 680" width="584" height="680"'
night = f'<svg xmlns="http://www.w3.org/2000/svg" {vb}>\n  <title>Janus Emulator — mark (night)</title>\n  {defs(True)}\n  {mark("#0F111C", False, True)}\n</svg>\n'
day   = f'<svg xmlns="http://www.w3.org/2000/svg" {vb}>\n  <title>Janus Emulator — mark (day)</title>\n  {defs(False)}\n  {mark("#2A2D45", True, False)}\n</svg>\n'
for name, svg in [("janus-icon.svg", icon), ("janus-mark-night.svg", night), ("janus-mark-day.svg", day)]:
    open(name, "w").write(svg)
