"""Passe de confort visuel sur les images de l'app tvOS.

- bg2.png : le fond bleu sature (saturation 253/255) avec une croix plus claire
  au milieu est remplace par un degrade charbon lisse.
- tuiles et banniere : desaturees et assombries (la tuile SERIES atteignait
  une luminance moyenne de 204/255, insoutenable sur une dalle OLED).
"""

import pathlib
from PIL import Image, ImageEnhance, ImageStat

RES = pathlib.Path(__file__).resolve().parent.parent / "StbEmuTV" / "Resources"


def fond_charbon(w=1280, h=720):
    """Degrade diagonal charbon + vignettage doux. Aucun bord, aucune couture."""
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            t = (x / w * 0.45 + y / h * 0.55)
            # #12171E en haut a gauche -> #0A0D11 en bas a droite
            r = int(18 - 8 * t)
            g = int(23 - 10 * t)
            b = int(30 - 13 * t)
            # vignettage : on assombrit les coins
            dx = (x - w / 2) / (w / 2)
            dy = (y - h / 2) / (h / 2)
            v = 1.0 - 0.22 * min(1.0, (dx * dx + dy * dy) / 2)
            px[x, y] = (int(r * v), int(g * v), int(b * v))
    return img


def adoucir(nom, saturation=0.60, lumiere=None, contraste=0.92):
    f = RES / nom
    im = Image.open(f).convert("RGB")
    im = ImageEnhance.Color(im).enhance(saturation)
    im = ImageEnhance.Contrast(im).enhance(contraste)
    if lumiere is not None:
        im = ImageEnhance.Brightness(im).enhance(lumiere)
    else:
        # aucune image ne doit depasser 105 de luminance moyenne
        lum = ImageStat.Stat(im.convert("L")).mean[0]
        if lum > 105:
            im = ImageEnhance.Brightness(im).enhance(105 / lum)
    im.save(f, optimize=True)
    st = ImageStat.Stat(im.convert("HSV"))
    print(f"{nom}: sat={st.mean[1]:.0f} val={st.mean[2]:.0f} "
          f"lum={ImageStat.Stat(im.convert('L')).mean[0]:.0f}")


def main():
    fond_charbon().save(RES / "bg2.png", optimize=True)
    print("bg2.png regenere (degrade charbon)")

    for nom in ["tile_tv.png", "tile_vod.png", "tile_series.png",
                "tile_sources.png", "tile_settings.png", "tile_info.png"]:
        adoucir(nom, saturation=0.55)

    adoucir("banner.jpg", saturation=0.55, contraste=0.95)


if __name__ == "__main__":
    main()
