"""Kese'nin Play Store görsellerini üretir.

    python tool/store/build_images.py                # tr ve en
    python tool/store/build_images.py --langs tr     # tek dil
    python tool/store/build_images.py --no-capture   # ekranları yeniden çekme
    python tool/store/build_images.py --site         # kuyucu.dev için build/store/site.png

Akış: capture_test.dart uygulamanın gerçek ekranlarını çeker, bu betik onları
8 parçalık tek bir panoramaya yerleştirir ve 1080x1920 parçalara keser. Böylece
arkadaki harcama grafiği bir görselden diğerine kesintisiz akar.

Yazılar captions.json içinde. Çıktı: store/images/<dil>/1.png ... 8.png ve
feature_graphic.png (1024x500). Uygulama yalnızca Türkçe olduğu için İngilizce
görsellerde de ekranlar Türkçedir. Gerekenler: Chrome veya Edge, Pillow, Flutter.
"""
import argparse
import html
import json
import os
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SHOTS = ROOT / "build/store/shots"
OUT = ROOT / "store/images"
CAPTIONS = json.loads((Path(__file__).parent / "captions.json").read_text("utf8"))
W, H, N = 1080, 1920, 8
SHOT_W, SHOT_H = 1200, 2580


def save(im, path):
    """Görüntü aynıysa dosyaya dokunmaz; git ve Play gereksiz değişiklik görmez."""
    im = im.convert("RGB")
    if path.exists():
        with Image.open(path) as old:
            if old.size == im.size and old.convert("RGB").tobytes() == im.tobytes():
                return
    im.save(path)


def capture():
    flutter = shutil.which("flutter")
    if not flutter:
        sys.exit("flutter bulunamadı (PATH).")
    r = subprocess.run([flutter, "test", "--no-pub", "tool/store/capture_test.dart"],
                       cwd=ROOT, capture_output=True, text=True, encoding="utf8", errors="replace")
    if r.returncode:
        print(r.stdout[-3000:], r.stderr[-1000:])
        sys.exit("Ekranlar çekilemedi.")


# ---------------------------------------------------------------- HTML yardımcıları
def uri(p):
    return Path(p).resolve().as_uri()


def rects():
    out = {}
    for f in SHOTS.glob("rects_*.json"):
        out.update(json.loads(f.read_text("utf8")))
    return out


def phone(name, x, y, w, rot=0):
    """Telefon çerçevesi içinde ekran. x, y: sol üst; w: dış genişlik."""
    b = w * 0.026
    h = (w - 2 * b) * SHOT_H / SHOT_W + 2 * b
    return (
        f'<div class="phone" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px;'
        f'border-radius:{w * .135}px;transform:rotate({rot}deg)">'
        f'<div style="position:absolute;inset:{b}px;border-radius:{w * .112}px;'
        f'background:url({uri(SHOTS / (name + ".png"))}) 0 0/100% 100%"></div>'
        f'<i style="left:50%;top:{b + w * .022}px;width:{w * .036}px;height:{w * .036}px;'
        f'margin-left:{-w * .018}px"></i></div>'
    )


def cut(name, part, x, y, w, rot=0):
    """Ekrandaki tek bir kartı kesip büyüterek telefonun önüne koyar."""
    rx, ry, rw, rh = rects()[name][part][0]
    s = w / rw
    return (
        f'<div class="cut" style="left:{x}px;top:{y}px;width:{w}px;height:{rh * s}px;'
        f"border-radius:{60 * s}px;transform:rotate({rot}deg);"
        f"background:url({uri(SHOTS / (name + '.png'))}) "
        f'{-rx * s}px {-ry * s}px/{SHOT_W * s}px {SHOT_H * s}px"></div>'
    )


def head(n, text, sub="", height=350):
    s = f"<p>{html.escape(sub)}</p>" if sub else ""
    return (f'<div class="head" data-h="{height}" style="left:{n * W + 70}px;top:110px">'
            f"<h1>{html.escape(text)}</h1>{s}</div>")


def logo(x, y, w, rot=0):
    """store/icons/logo.svg içindeki cüzdan, arka planı olmadan."""
    svg = (ROOT / "store/icons/logo.svg").read_text("utf8")
    svg = svg.replace('<rect width="1024" height="1024" fill="url(#bg)"/>', "")
    svg = svg.replace('viewBox="0 0 1024 1024" width="1024" height="1024"',
                      f'viewBox="240 290 570 460" style="left:{x}px;top:{y}px;width:{w}px;'
                      f'transform:rotate({rot}deg);filter:drop-shadow(0 34px 44px rgba(0,0,0,.4))"')
    return svg


def coin(x, y, w, rot=0):
    return (f'<div class="coin" style="left:{x}px;top:{y}px;width:{w}px;height:{w}px;'
            f'font-size:{w * .6}px;line-height:{w}px;transform:rotate({rot}deg)">₺</div>')


# Grafiğin geçtiği noktalar: (x, y). Telefonların arasında görünecek şekilde iner, çıkar.
LINE = [(-60, 1690), (330, 1560), (900, 1640), (1130, 1180), (1500, 1330), (2050, 1010), (2330, 1420),
        (2900, 1560), (3230, 1130), (3700, 1290), (4270, 900), (4500, 1330), (5000, 1500), (5390, 1060),
        (5800, 1240), (6450, 960), (6800, 1390), (7250, 1480), (7580, 1020), (8000, 1180), (8720, 640)]


def chart(points, width, height, stroke=10):
    """Uygulamadaki harcama eğrisi; altı saydamlaşarak dolar."""
    d = f"M{points[0][0]} {points[0][1]}"
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        m = (x0 + x1) / 2
        d += f"C{m} {y0} {m} {y1} {x1} {y1}"
    grid = "".join(f'<path d="M0 {y}H{width}" stroke="#fff" stroke-opacity=".06" stroke-width="3" '
                   'stroke-dasharray="6 18"/>' for y in range(int(height * .3), height, int(height * .13)))
    return (f'<svg style="left:0;top:0" width="{width}" height="{height}"><defs>'
            '<linearGradient id="area" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#C7D2FE" '
            'stop-opacity=".34"/><stop offset="1" stop-color="#C7D2FE" stop-opacity="0"/></linearGradient></defs>'
            f'{grid}<path d="{d}V{height}H{points[0][0]}Z" fill="url(#area)"/>'
            f'<path d="{d}" fill="none" stroke="#C7D2FE" stroke-width="{stroke}" stroke-linecap="round"/></svg>')


STYLE = """
@font-face{font-family:R;font-weight:900;src:url(%(black)s)}
@font-face{font-family:R;font-weight:500;src:url(%(medium)s)}
*{margin:0;box-sizing:border-box}
html,body{overflow:hidden;background:#1E1B4B}
body{position:relative;font-family:R;color:#fff}
body>*,.phone *{position:absolute}
.head{width:940px;text-align:center}
h1{font-weight:900;font-size:112px;line-height:1.04;letter-spacing:-.022em;text-wrap:balance}
p{font-weight:500;font-size:44px;margin-top:26px;opacity:.86;text-wrap:balance}
.phone{background:#0B0B10;box-shadow:0 0 0 3px #6a70a8,0 50px 90px rgba(0,0,0,.45)}
.phone i{background:#0B0B10;border-radius:50%%}
.cut{box-shadow:0 0 0 2px rgba(255,255,255,.14),0 34px 70px rgba(0,0,0,.5)}
.coin{border-radius:50%%;text-align:center;font-weight:900;color:#B45309;
background:radial-gradient(circle at 35%% 28%%,#FEF08A,#FACC15 45%%,#F59E0B);
box-shadow:inset 0 0 0 .09em #FBBF24,inset 0 0 0 .13em #D97706,0 18px 34px rgba(0,0,0,.35)}
"""
FIT = """<script>document.fonts.ready.then(()=>{for(const b of document.querySelectorAll('.head')){
const h=b.querySelector('h1');let s=parseFloat(getComputedStyle(h).fontSize);
while(s>50&&(b.offsetHeight>+b.dataset.h||h.scrollWidth>h.clientWidth))h.style.fontSize=(s-=2)+'px'}})</script>"""


def panorama(lang):
    t = CAPTIONS[lang]
    stops = [("#1B1F4B", 0), ("#312E81", 11), ("#4F46E5", 26), ("#4338CA", 40), ("#0F766E", 55),
             ("#047857", 66), ("#4338CA", 82), ("#1E1B4B", 100)]
    grad = ",".join(f"{c} {p}%" for c, p in stops)
    p = [f'<div style="left:0;top:0;width:{W * N}px;height:{H}px;background:linear-gradient(90deg,{grad})"></div>',
         chart(LINE, W * N, H)]
    page = lambda n: n * W

    p += [head(0, t["hero"], t["hero_sub"], 430),
          phone("home_dark", 395, 640, 620, 5), logo(25, 850, 390, -8), coin(110, 1330, 150, -14)]
    p += [head(1, t["import"], t["import_sub"], 400),
          phone("import", page(1) + 195, 570, 690, -3), coin(page(1) + 940, 1500, 210, 16)]
    p += [head(2, t["analysis"]),
          phone("analysis", page(2) + 195, 530, 690, 3), cut("analysis", "why", page(2) + 60, 900, 960, -2)]
    p += [head(3, t["transactions"]), phone("transactions", page(3) + 195, 530, 690)]
    p += [head(4, t["subscriptions"]), phone("subscriptions", page(4) + 195, 530, 690, -3),
          cut("subscriptions", "card", page(4) + 70, 1230, 940, -3), coin(page(4) - 90, 1560, 180, -12)]
    p += [head(5, t["budgets"]), phone("budgets", page(5) + 195, 530, 690, 3)]
    p += [head(6, t["accounts"]), phone("accounts", page(6) + 195, 530, 690, -3),
          cut("accounts", "card", page(6) + 60, 760, 960, -2), coin(page(6) + 900, 1590, 170, 14)]
    p += [head(7, t["themes"]), phone("home_light", page(7) + 95, 560, 560, -7),
          phone("home_dark", page(7) + 450, 690, 560, 7)]
    return "".join(p)


def feature(lang):
    t = CAPTIONS[lang]
    line = [(-20, 440), (150, 400), (330, 430), (520, 320), (700, 350), (880, 190), (1060, 120)]
    return ('<div style="left:0;top:0;width:1024px;height:500px;'
            'background:radial-gradient(circle at 75% 30%,#4F46E5,#1B1F4B 75%)"></div>'
            + chart(line, 1024, 500, 6) + logo(610, 90, 350, -6) + coin(560, 330, 84, -14) + coin(905, 56, 64, 12)
            + '<div class="head" data-h="280" style="left:64px;top:120px;width:500px;text-align:left">'
              '<h1 style="font-size:130px">Kese</h1>'
              f'<p style="font-size:34px;margin-top:12px">{html.escape(t["tagline"])}</p></div>')


def site():
    """Yatay tanıtım resmi. Site kenarları kırptığı için içerik x=180-1700 arasındadır."""
    line = [(-40, 960), (300, 860), (700, 930), (1100, 640), (1500, 720), (1960, 260)]
    return ('<div style="left:0;top:0;width:1920px;height:1080px;'
            'background:radial-gradient(circle at 28% 40%,#4F46E5,#1B1F4B 80%)"></div>'
            + chart(line, 1920, 1080, 8) + logo(205, 230, 440, -6) + coin(600, 560, 110, 14)
            + '<div class="head" data-h="190" style="left:160px;top:690px;width:540px">'
              '<h1 style="font-size:150px">Kese</h1></div>'
            + phone("budgets", 1270, 250, 370, 9) + phone("analysis", 750, 250, 370, -9)
            + phone("home_dark", 990, 90, 415))


# ---------------------------------------------------------------- çizim
def browser():
    for c in (os.environ.get("CHROME"), shutil.which("chrome"), shutil.which("google-chrome"),
              r"C:\Program Files\Google\Chrome\Application\chrome.exe",
              r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
              "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"):
        if c and Path(c).exists():
            return c
    sys.exit("Chrome veya Edge bulunamadı; CHROME ortam değişkeniyle yolunu verin.")


def render(body, w, h, out):
    fonts = Path(shutil.which("flutter")).resolve().parent / "cache/artifacts/material_fonts"
    style = STYLE % {"black": uri(fonts / "roboto-black.ttf"), "medium": uri(fonts / "roboto-medium.ttf")}
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        page = Path(tmp) / "page.html"
        page.write_text(f'<!doctype html><meta charset="utf8"><style>{style}</style>'
                        f'<body style="width:{w}px;height:{h}px">{body}{FIT}', "utf8")
        subprocess.run([browser(), "--headless=new", "--hide-scrollbars", "--allow-file-access-from-files",
                        "--force-device-scale-factor=1", f"--window-size={w},{h}",
                        "--virtual-time-budget=8000", f"--user-data-dir={tmp}/profile",
                        f"--screenshot={out}", page.as_uri()],
                       check=True, capture_output=True, timeout=120)


def build(lang):
    out = OUT / lang
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        pano, feat = Path(tmp) / "pano.png", Path(tmp) / "feature.png"
        render(panorama(lang), W * N, H, pano)
        render(feature(lang), 1024, 500, feat)
        im = Image.open(pano)
        for i in range(N):
            save(im.crop((i * W, 0, (i + 1) * W, H)), out / f"{i + 1}.png")
        save(Image.open(feat), out / "feature_graphic.png")
    return lang


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--langs", default=",".join(CAPTIONS))
    a.add_argument("--no-capture", action="store_true")
    a.add_argument("--site", action="store_true")
    o = a.parse_args()
    langs = o.langs.split(",")
    if missing := [x for x in langs if x not in CAPTIONS]:
        sys.exit(f"captions.json içinde yok: {', '.join(missing)}")
    if not o.no_capture:
        capture()
    if o.site:
        out = ROOT / "build/store/site.png"
        render(site(), 1920, 1080, out)
        print("hazır:", out)
        return
    with ThreadPoolExecutor(2) as pool:
        for lang in pool.map(build, langs):
            print("hazır:", OUT / lang)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf8")
    main()
