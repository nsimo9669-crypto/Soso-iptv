"""Passe de confort visuel : remplace les couleurs saturees de l'interface
tvOS par une palette charbon + bleu doux + ambre. Ne touche qu'aux codes
hexadecimaux, donc aux couleurs, jamais a la logique."""

import pathlib
import re

MAP = {
    # --- fonds / cartes : bleu nuit sature -> charbon neutre
    "0x02071C": "0x0B0D10",
    "0x050D2B": "0x12151A",
    "0x051650": "0x14171D",
    "0x061A52": "0x151920",
    "0x061E54": "0x161A21",
    "0x071B4D": "0x141821",
    "0x071F5E": "0x151922",
    "0x08206E": "0x1A1E26",
    "0x0A1A3A": "0x161A20",
    "0x0A2258": "0x171B22",
    "0x0A2F9E": "0x14181D",
    "0x0B2554": "0x181C23",
    "0x0B2A6B": "0x181C24",
    "0x0C2B66": "0x1A1E26",
    "0x0D2F8C": "0x1E232B",
    "0x0F3172": "0x1C2129",
    "0x0F3773": "0x1D222A",
    "0x1036A0": "0x20252E",
    "0x123C96": "0x1F242D",
    "0x123EA8": "0x212630",
    "0x143F86": "0x20252E",
    "0x14418C": "0x20252E",
    # --- aplats d'accent : bleu electrique -> bleu ardoise
    "0x1A54D6": "0x3A6EA5",
    "0x1E63E8": "0x3E76B0",
    "0x1F6FD6": "0x3E74AC",
    "0x236EF0": "0x4078B4",
    "0x2A63DC": "0x3C6FA6",
    "0x3C82FF": "0x4C86BE",
    # --- bleus clairs (textes, liseres)
    "0x5A96FF": "0x6F93BC",
    "0x63B3FF": "0x7FA8CC",
    "0x6EA0FF": "0x7E9CC0",
    "0x6EA3FF": "0x7E9CC0",
    "0x78AAFF": "0x86A2C6",
    "0x82B9FF": "0x8FAACB",
    "0x8FD3FF": "0x9CC0DA",
    "0x9DB0CF": "0xA6B2C4",
    "0x9FD8FF": "0x9FBEDA",
    "0xB9CDF5": "0xB6C1D2",
    "0xCFE0FF": "0xC6CFDC",
    "0xCFE2FF": "0xC9D2DF",
    "0xD7E5FF": "0xD5DCE7",
    "0xDBE8FF": "0xD8DFE9",
    "0xE2ECFF": "0xDDE3EC",
    "0xE6EEFF": "0xE0E5EC",
    "0xEEF4FF": "0xE4E8EE",
    "0xF2F7FF": "0xEDEFF3",
    # --- cyan vif -> cyan eteint
    "0x22D3EE": "0x6FAEC4",
    "0x38BDF8": "0x74AFC9",
    "0x67E8F9": "0x93C0D2",
    "0x6FE3F0": "0x98C2D0",
    "0x7CE0FF": "0x9CC4D8",
    # --- jaune pur -> ambre chaud
    "0xFFC46B": "0xD8A468",
    "0xFFD15C": "0xE3B45C",
    "0xFFD24A": "0xE3B45C",
    "0xFFD700": "0xE0A94A",
    # --- texte pose sur l'ambre : encre presque noire
    "0x0A2A6B": "0x14171C",
    # --- etats
    "0x22C55E": "0x5F9E78",
    "0x9CF0B0": "0xA8C6AE",
    "0xB81F1F": "0xA34A4A",
    "0xFF8A7A": "0xD18C84",
}

racine = pathlib.Path(__file__).resolve().parent.parent / "StbEmuTV"
motif = re.compile(r"0x[0-9A-Fa-f]{6}")
compte = 0
for f in sorted(racine.rglob("*.swift")):
    src = f.read_text(encoding="utf-8")
    def rempl(m):
        global compte
        v = m.group(0)
        cle = v.upper().replace("0X", "0x")
        if cle in MAP:
            compte += 1
            return MAP[cle]
        return v
    neuf = motif.sub(rempl, src)
    if neuf != src:
        f.write_text(neuf, encoding="utf-8")
        print("modifie", f.relative_to(racine.parent))
print("couleurs remplacees :", compte)
