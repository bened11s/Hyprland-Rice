# Bilder fuer Ausschalten und Neustart, 25 pro Sekunde, gleiche Formen wie die
# Boot-Animation.  Aufruf: ausschalten.py <zielordner>
from render import *

def arcr(start, length, rad=R, w=3.5):           # wie arc(), runde Enden bei jedem Radius
    if length <= .01: return np.zeros_like(X)
    d = np.where((S - start) % L <= length, np.abs(BONE - rad) - w, 1e3)
    for p in (start, start + length):
        x, y = at(p); c = min(max(x, 38), 58)
        d = np.minimum(d, np.hypot(X - c - (x - c)*rad/R, Y - 48 - (y - 48)*rad/R) - w)
    return aa(d)
SOLID = over(core(), .65*ring(), .35*arc(A0, ARC), .35*arc(A0 + L/2, ARC))
REST = over(SOLID, halo(.12))
DIST = np.array([math.hypot(x - 48, y - 48)/52 for x, y in PTS])
JIT = rng.uniform(0, 1, len(PTS))

def einblenden(t): return REST*ease(t/.25)

# ---- Ausschalten: u = Zeit ab Beginn der Bewegung
def punkte(u):                                   # Netz rueckwaerts: Logo -> Punkte -> von aussen nach innen aus
    a = np.zeros_like(X); m = 1 - ease(u/.4)
    on = JIT*.22; off = .42 + (1 - DIST)*.75 + JIT*.1
    for i, j in EDGES:
        z = min(off[i], off[j]) - u
        if u > max(on[i], on[j]) + .1 and z > 0: line(a, PTS[i], PTS[j], .75*math.exp(-z/.16))
    for p, b, e in zip(PTS, on, off):
        if b < u < e: dot(a, *p, (.55 + .9*math.exp(-(e - u)/.06))*out((u - b)/.15), 1)
    e = (u - 1.22)/.3
    fin = core(.28*(1 - ease(e)), .12)*(u > .9)*ease((u - .9)/.2) if e < 1 else 0*X
    return over(m*REST, a, fin)

FP = [(48 + 2.3*(i + .5*(j % 2)), 48 + 2.0*j) for j in range(-18, 19) for i in range(-20, 21)]
def probe(x, y): return SOLID[int((y - Y[0, 0])*PX), int((x - X[0, 0])*PX)]
FP = [(x, y, probe(x, y)) for x, y in FP if probe(x, y) > .2]
def wann(x, y): return (x - 6)/84*.5 + .09*(np.sin(x*.31 + y*.17) + np.sin(y*.41 - x*.13) + 2)/2
FR = rng.uniform(0, 1, (len(FP), 3))
def staub(u):                                    # von links nach rechts zu Staub, der wegweht
    a = np.zeros_like(X)
    for (x, y, al), (r1, r2, r3) in zip(FP, FR):
        z = (u - wann(x, y))/(.45 + .35*r3)
        if not 0 < z < 1: continue
        dot(a, x + (14 + 22*r1)*z**1.6, y + (-12 + 16*r2)*z**1.4 + 2*math.sin(6*z + 9*r1)*z,
            1.25*(1 - z)**.8, min(1, al + .25)*(1 - z*z))
    return over(SOLID*np.clip((wann(X, Y) - u)/.05 + .5, 0, 1) + (REST - SOLID)*(1 - ease(u/.5)), a)

def roehre(u):                                   # alter Bildschirm: Strich -> Punkt -> dunkel
    if u < .3:
        k = ease(u/.3)**1.5; sy, sx = 1 - .975*k, 1 + .3*k
        h, w = REST.shape
        im = Image.fromarray(REST.astype(np.float32)).resize((int(w*sx), max(2, int(h*sy))), Image.BOX if sy < .5 else Image.BILINEAR)
        out_ = Image.new('F', (w, h)); out_.paste(im, ((w - im.width)//2, (h - im.height)//2))
        return np.clip(np.asarray(out_)*(1 + 2.2*k), 0, 1)
    k = out((u - .3)/.45); n = 52*(1 - k); f = 1 - ease((u - .72)/.55)
    d = np.hypot(np.maximum(np.abs(X - 48) - n, 0), Y - 48)
    return np.clip(aa(d - (1.0 + .5*k)*f)*(f > .02) + .45*f*np.exp(-d/(3 + 5*(1 - k))), 0, 1)

def einklappen(u):                               # Aufbau rueckwaerts: Boegen -> Ring -> Pille -> Punkt
    if u < 1.0: return intro(1.4*(1 - u/1.0*.82))
    z = (u - 1.0)/.22
    return core(.9*(1 + .35*math.sin(math.pi*min(z*1.6, 1)))*(1 - ease(z)), 0) if z < 1 else 0*X

def sog(u):                                      # Boegen stuerzen kreisend in die Mitte, Welle laeuft hinaus
    k = clamp(u/.8)**2; rad = R - (R - 7)*k
    g = 1 + .3*ease((u - .55)/.25) - 1.3*ease((u - .82)/.16)
    o = L*1.1*k; z = out((u - .84)/.6)
    v = [core(max(g, 0)), halo((.12 + .25*k)*(1 - ease((u - .8)/.3)))]
    if u < .84: v += [(.35 + .4*k)*arcr(A0 + o + h, ARC*(1 - .55*k), rad, 3.5 - 2*k) for h in (0, L/2)] + [.65*(1 - k)*ring(19 - 10*k)]
    else: v += [.75*(1 - z)**1.3*ring(7 + 46*z, 1.8*(1 - z) + .2)]
    return over(*v)

# ---- Neustart: t = 0..3, Schleife
def kreisel(t):                                  # Boegen strecken sich fast zum Ring und drehen eine Runde
    u = t/3; s = math.sin(math.pi*u)**2
    q = ARC + (L/2 - 11 - ARC)*s; o = L*1.5*ease(u) + (ARC - q)/2
    return over(core(1 + .06*s), (.65 - .2*s)*ring(19 - 1.5*s), *[(.35 + .45*s)*arcr(A0 + o + h, q) for h in (0, L/2)], halo(.12 + .08*s))

def neuaufbau(t):                                # klappt zum Punkt zusammen und baut sich neu auf
    if t < .3: return REST
    if t < 1.15: return intro(1.4*(1 - ease((t - .3)/.85)*.8))
    if t < 1.5: return intro(.28 - .16*math.sin(math.pi*(t - 1.15)/.35))
    return intro(.28 + (t - 1.5))

def netzwelle(t):                                # zerfaellt ins Netz, eine Welle laeuft durch, Logo kommt zurueck
    a = np.zeros_like(X); m = 1 - ease((t - .2)/.45) + ease((t - 1.75)/.6)
    vis = ease((t - .2)/.4)*(1 - ease((t - 2.2)/.6)); w = (t - .55)/1.1
    pulse = [math.exp(-((w*1.3 - .15 - d)/.16)**2) for d in DIST]
    for i, j in EDGES:
        al = max(pulse[i], pulse[j])*.8*vis
        if al > .03: line(a, PTS[i], PTS[j], al)
    if vis > 0:
        for p, d in zip(PTS, pulse): dot(a, *p, .55 + .95*d, vis*(.5 + .5*d))
    return over(m*REST, a)

# Bildzahlen stehen auch in default.nix
if __name__ == "__main__":
    for f in (punkte, staub, roehre, einklappen, sog):
        d = f"{sys.argv[1]}/aus-{f.__name__}"; os.makedirs(d, exist_ok=True)
        for k in range(55): save(einblenden(k/25) if k < 12 else f(k/25 - .48), f"{d}/{k}.png", W, H)
    for f in (kreisel, neuaufbau, netzwelle):
        d = f"{sys.argv[1]}/neustart-{f.__name__}"; os.makedirs(d, exist_ok=True)
        for k in range(75): save(f(k/25), f"{d}/{k}.png")
