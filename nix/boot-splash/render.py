# Bilder der Boot-Animationen aus dem Rice-Logo (dynamic-island/assets/logo.svg:
# Pille, Ring, zwei Boegen). Alle Teile sind Abstandskurven um dieselbe
# Mittellinie, darum reichen Distanzfelder.  Aufruf: render.py <zielordner>
import sys, os, math
import numpy as np
from PIL import Image

PX = 4.6                         # Pixel je Logo-Einheit (Logo = 96 Einheiten)
W, H = 164, 146                  # Ausschnitt in Einheiten, Logo-Mitte = (48, 48)
TINT = np.array([0x9f, 0xce, 0xdd]) / 255
X, Y = np.meshgrid(48 - W/2 + (np.arange(int(W*PX)) + .5)/PX, 48 - H/2 + (np.arange(int(H*PX)) + .5)/PX)
R, ST = 32.0, 20.0               # aeussere Pille: Radius, gerade Strecke
L = 2*ST + 2*math.pi*R           # Umfang
ARC = math.pi*R/2 + ST           # Laenge eines Logo-Bogens
A0 = ST + math.pi*R + ST + math.pi*R/2   # Start des linken Bogens (6,48), im Uhrzeigersinn ab (38,16)

clamp = lambda v: max(0.0, min(1.0, v))
def ease(v): v = clamp(v); return v*v*(3 - 2*v)
def out(v): return 1 - (1 - clamp(v))**3
def back(v): v = clamp(v) - 1; return 1 + 2.7*v**3 + 1.7*v**2
aa = lambda d: np.clip(.5 - d*PX, 0, 1)
def pill(x0, x1): return np.hypot(X - np.clip(X, x0, x1), Y - 48)
BONE = pill(38, 58)

def s_of():                      # Position entlang des Umfangs
    r = np.where(X > 58, ST + (np.arctan2(Y - 48, X - 58) + math.pi/2)*R, 0)
    l = ST*2 + math.pi*R + (np.arctan2(-(Y - 48), -(X - 38)) + math.pi/2)*R
    m = np.where(Y < 48, X - 38, ST + math.pi*R + (58 - X))
    return np.where(X > 58, r, np.where(X < 38, l, m)) % L
S = s_of()
def at(s):                       # Punkt zu einer Position
    s %= L
    if s < ST: return 38 + s, 16.0
    s -= ST
    if s < math.pi*R: a = s/R - math.pi/2; return 58 + R*math.cos(a), 48 + R*math.sin(a)
    s -= math.pi*R
    if s < ST: return 58 - s, 80.0
    a = (s - ST)/R + math.pi/2
    return 38 + R*math.cos(a), 48 + R*math.sin(a)
def arc(start, length, rad=R, w=3.5):
    if length <= .01: return np.zeros_like(X)
    d = np.where((S - start) % L <= length, np.abs(BONE - rad) - w, 1e3)
    if rad == R:
        for p in (start, start + length):
            x, y = at(p); d = np.minimum(d, np.hypot(X - x, Y - y) - w)
    return aa(d)
def core(g=1.0, w=1.0): return aa(pill(48 - 9*w, 48 + 9*w) - 7*g)*(1 if g > 0 else 0)
def ring(rad=19.0, w=3.5): return aa(np.abs(BONE - rad) - w)
def halo(k, s=9): return k*np.exp(-np.maximum(BONE - 7, 0)/s)
def over(*ls):                   # Deckkraft uebereinander
    a = np.zeros_like(X)
    for l in ls: a = a + l*(1 - a)
    return a

def intro(t):                    # 0..1.4 s: Punkt -> Pille -> Ring -> Boegen
    q = out((t - .7)/.7)*ARC
    k = out((t - .35)/.5)
    return over(core(back(t/.4), ease((t - .2)/.4)), .65*k*ring(7 + 12*k, .5 + 3*k),
                .35*arc(A0, q), .35*arc(A0 + L/2, q), halo(.12*ease(t)))

def welle(t):
    if t < 1.4: return intro(t)
    u = ((t - 1.4)/2.4) % 1
    p = lambda c: math.exp(-((((u - c + .5) % 1) - .5)/.11)**2)
    rip = 1 - out((u - .3)/.7) if u > .3 else 0
    rad = 36 + 34*out((u - .3)/.7)
    return over(core(1 + .07*p(.06)), (.65 + .3*p(.2))*ring(), (.35 + .5*p(.34))*arc(A0, ARC),
                (.35 + .5*p(.34))*arc(A0 + L/2, ARC), .45*rip*ring(rad, .8), halo(.12 + .1*p(.06)))

def orbit(t):
    if t < 1.4: return intro(t)
    u = ((t - 1.4)/1.8) % 1
    q = ARC*(1 - .55*math.sin(math.pi*u)**2); off = L/2*ease(u) + (ARC - q)/2
    g = .35 + .35*math.sin(math.pi*u)**2
    return over(core(1 + .05*math.sin(2*math.pi*u)), .65*ring(), g*arc(A0 + off, q), g*arc(A0 + L/2 + off, q), halo(.14))

def fortschritt(t):              # Grundbild; der Ring selbst ist fuellung()
    k = out(t); tr = .12*ease((t - .7)/.3)*ring(R)
    if t < 1: return over(core(back(t/.4), ease((t - .2)/.4)), .65*k*ring(7 + 12*k, .5 + 3*k), tr, halo(.12*k))
    b = math.sin(2*math.pi*(t - 1)/2)
    return over(core(1 + .025*b), (.65 + .1*b)*ring(), tr, halo(.12 + .03*b))

def fuellung(f):                 # Ring von oben nach beiden Seiten, f = 0..1
    top = ST/2; q = L/2*f
    return .8*np.maximum(arc(top, q), arc(top - q, q))

# Netz: Sechseck-Raster, aus dem sich das Logo schaelt (angelehnt an hexagon_dots)
G = 7.0
PTS = [(48 + G*(i + .5*(j % 2)), 48 + G*.866*j) for j in range(-9, 10) for i in range(-11, 12)]
PTS = [p for p in PTS if math.hypot((p[0] - 48)/1.15, p[1] - 48) < 52]
rng = np.random.default_rng(39)
DEL = [.15 + math.hypot(x - 48, y - 48)/52*1.9 + rng.uniform(0, .5) for x, y in PTS]
EDGES = [(a, b) for a in range(len(PTS)) for b in range(a) if math.dist(PTS[a], PTS[b]) < G*1.05]
EDGES = [EDGES[k] for k in rng.permutation(len(EDGES))[:int(len(EDGES)*.45)]]
def dot(a, x, y, r, al):
    i0, i1 = int((x - r - 1 - X[0,0])*PX), int((x + r + 1 - X[0,0])*PX) + 1
    j0, j1 = int((y - r - 1 - Y[0,0])*PX), int((y + r + 1 - Y[0,0])*PX) + 1
    c = np.s_[max(j0,0):j1, max(i0,0):i1]; a[c] = np.maximum(a[c], al*aa(np.hypot(X[c] - x, Y[c] - y) - r))
def line(a, p, q, al, w=.22):
    c = np.s_[max(int((min(p[1],q[1]) - 1 - Y[0,0])*PX),0):int((max(p[1],q[1]) + 1 - Y[0,0])*PX) + 1, max(int((min(p[0],q[0]) - 1 - X[0,0])*PX),0):int((max(p[0],q[0]) + 1 - X[0,0])*PX) + 1]
    dx, dy = q[0] - p[0], q[1] - p[1]; h = np.clip(((X[c]-p[0])*dx + (Y[c]-p[1])*dy)/(dx*dx + dy*dy), 0, 1)
    a[c] = np.maximum(a[c], al*aa(np.hypot(X[c]-p[0]-h*dx, Y[c]-p[1]-h*dy) - w))
def netz(t):
    a = np.zeros_like(X); m = ease((t - 2.4)/1.0); dim = 1 - .82*m
    for (i, j) in EDGES:
        z = t - max(DEL[i], DEL[j])
        if z <= 0: continue
        flick = .9*math.exp(-z/.45)
        if t > 3.4:
            w = math.hypot(PTS[i][0] - 48, PTS[i][1] - 48)/52
            flick = max(flick, .4*math.exp(-((((t - 3.4)/2.4 - w*.6) % 1 - .25)/.1)**2))
        if flick > .02: p, q = PTS[j], PTS[i]; h = out(z/.2); line(a, p, (p[0] + (q[0]-p[0])*h, p[1] + (q[1]-p[1])*h), flick)
    for p, d in zip(PTS, DEL):
        if t > d: dot(a, *p, .55 + .9*math.exp(-(t - d)/.18), dim)
    u = ((t - 3.4)/2.4) % 1 if t > 3.4 else 0
    b = .5 - .5*math.cos(2*math.pi*u)
    return over(m*core(1 + .05*b), m*(.65 + .2*b)*ring(), m*(.35 + .3*b)*arc(A0, ARC*m), m*(.35 + .3*b)*arc(A0 + L/2, ARC*m), a, halo(.12*m))

def save(a, pfad, w=126, h=110):  # w, h: Ausschnitt um die Mitte, spart Speicher beim Booten
    y, x, j, i = a.shape[0]//2, a.shape[1]//2, int(h*PX/2), int(w*PX/2)
    a = a[max(y - j, 0):y + j, max(x - i, 0):x + i]
    a = (np.clip(a, 0, 1)*255 + .5).astype(np.uint8)
    rgb = np.broadcast_to((TINT*255 + .5).astype(np.uint8), a.shape + (3,))
    Image.fromarray(np.dstack([rgb, a])).save(pfad)

# Bildzahlen (25 Bilder/s) stehen auch in default.nix
if __name__ == "__main__":
    for name, (f, n, *groesse) in dict(netz=(netz, 145), welle=(welle, 95, W, H), orbit=(orbit, 80), fortschritt=(fortschritt, 75)).items():
        d = f"{sys.argv[1]}/{name}"; os.makedirs(d, exist_ok=True)
        for k in range(n): save(f(k/25), f"{d}/{k}.png", *groesse)
    for k in range(120): save(fuellung(k/119), f"{sys.argv[1]}/fortschritt/ring{k}.png")
