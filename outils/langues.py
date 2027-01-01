"""Textes du jeu et traductions.

  langues.py liste            les textes sans traduction, numérotés (et gardés dans le fichier donné par --vers)
  langues.py ajouter LOT      range un lot traduit : une ligne « numéro|en|es|de|it|ru|zh », formes du pluriel séparées par ~
  langues.py monde            pays et massifs de la carte, repris de Natural Earth (domaine public)
  langues.py police           réduit Noto Sans SC aux caractères utilisés
  langues.py verifier         échoue s'il manque une traduction ou si un repère diffère
"""
import argparse, collections, json, pathlib, re, struct, sys, zipfile

RACINE = pathlib.Path(__file__).resolve().parent.parent
JEU = RACINE / "game"
DOSSIER = JEU / "langues"
LANGUES = ["en", "es", "de", "it", "ru", "zh"]
PLURIELS = {
    "en": "nplurals=2; plural=(n != 1);", "es": "nplurals=2; plural=(n != 1);", "de": "nplurals=2; plural=(n != 1);",
    "it": "nplurals=2; plural=(n != 1);", "zh": "nplurals=1; plural=0;",
    "ru": "nplurals=3; plural=(n%10==1 && n%100!=11 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);",
}
# Fichiers en plein travail ailleurs : signalés, sans faire échouer le contrôle.
CHANTIER = ("ui/", "activities/courses", "activities/concours", "activities/direct", "activities/identites", "activities/depart",
            "activities/stade", "activities/dossard", "player/figures", "core/replay", "world/pnj")
JETON = re.compile(r'#[^\n]*|&?\^?"""(?:[^\\]|\\.)*?"""|[&^$r]?"(?:[^"\\\n]|\\.)*"', re.S)
REPERE = re.compile(r"%%|%[+\-0-9.]*[sdfx]|\{\w+\}")
SEP = "\x04"        # contexte + SEP + texte, comme gettext


# ---------------------------------------------------------------- lire le jeu

def lignes_de(nom):
    lignes = (DOSSIER / nom).read_text("utf8").splitlines()
    return {l for l in lignes if l and not l.startswith("# ")}


def affichable(s):
    if re.search(r"res://|user://|^https?:|/root/|\.json|\.bin|shader_type|void fragment", s):
        return False
    if re.fullmatch(r"[0-9a-f]{6}( [0-9a-f]{6})*", s):
        return False
    if re.search(r"[à-üÀ-Ü«»œ’…]", s):
        return True
    if re.fullmatch(r"[\W\d_]*(?:%[\d.+]*[sdf][\W\d_]*)*", s) or re.fullmatch(r"[a-z0-9_./:*%#@,-]+", s):
        return False
    return bool(re.search(r"[A-Za-z]{2}", s))


def du_code():
    """(fichier, ligne, clé, pluriel ou None, problème ou None)"""
    for p in sorted(JEU.rglob("*.gd")):
        rel = p.relative_to(JEU).as_posix()
        if rel.startswith("tests/") or ".godot" in rel or "addons/" in rel:
            continue
        src = p.read_text("utf8")
        # « # contexte : touche » vaut pour les textes jusqu'à l'accolade ou au crochet fermant en début de ligne
        zones = [(m.start(), re.compile(r"\n[}\]]").search(src, m.start()).start(), m.group(1)) for m in re.finditer(r"# contexte : (\w+)", src)]
        saute = -1
        for m in JETON.finditer(src):
            s = m.group()
            if s[0] in "#&^$r" or s.startswith('"""') or m.start() < saute:
                continue
            s = s[1:-1]
            avant, apres = src[max(0, m.start() - 24):m.start()], src[m.end():m.end() + 160]
            ligne = src.count("\n", 0, m.start()) + 1
            if re.search(r"(push_warning|push_error|print|printerr|assert)\([^\n]*$", src[src.rfind("\n", 0, m.start()):m.start()]):
                continue
            pl = re.search(r"Langue\.n\($", avant)
            if pl:
                second = re.match(r'\s*,\s*"((?:[^"\\]|\\.)*)"', apres)
                saute = m.end() + second.end()
                yield rel, ligne, s, second.group(1), None
                continue
            appel = re.search(r"Langue\.(?:t|bas)\((?:[^\n\"]* (?:if|else) )?$", src[max(0, m.start() - 90):m.start()])
            if not appel and not affichable(s):
                continue
            ctx = next((c for a, b, c in zones if a < m.start() < b), "")
            if appel:
                c = re.match(r'\s*,.{0,60}?,\s*"(touche|risque)"\)', apres)
                ctx = c.group(1) if c else ctx
            pb = None
            if not appel and re.match(r"\s*%\s", apres):
                pb = "rempli sans Langue.t"
            elif not appel and (re.match(r"\s*\+\s", apres) or re.search(r"\s\+\s$", avant)):
                pb = "morceau collé"
            yield rel, ligne, (ctx + SEP if ctx else "") + s, None, pb


def fiche(t):
    """Comme Langue.fiche : morceaux entre virgules, nombres mis à part."""
    return [" ".join("%s" if re.fullmatch(r"\d+(,\d+)?", w) else w for w in m.split(" ")) for m in t.split(", ")]


def des_donnees():
    lire = lambda n: json.loads((JEU / "data" / n).read_text("utf8"))
    for f in lire("legendes.json"):
        for c in ("vie", "specialite", "lieu", "indice"):
            yield "data/legendes.json", f[c]
        yield "data/legendes.json", f["faits"][0][0]
    for f in lire("secrets.json"):
        for c in ("nom", "lieu", "indice", "texte"):
            yield "data/secrets.json", f[c]
    for lot in lire("objectifs.json").values():
        for o in lot:
            yield "data/objectifs.json", o["titre"]
    c = lire("concurrents.json")
    for p in c["pays"].values():
        yield "data/concurrents.json", p[0]
        for i in (1, 2):
            yield "data/concurrents.json", "gens" + SEP + p[i]        # Italien, l'homme, n'est pas Italien, l'Italie en allemand
    for g in c["gens"]:
        yield "data/concurrents.json", g[-1]
    m = lire("materiel.json")
    for f in m["familles"]:
        yield "data/materiel.json", f["nom"]
        for a in f["articles"]:
            for x in fiche(a.get("detail", "")):
                yield "data/materiel.json", x
            if not a.get("marque"):
                yield "data/materiel.json", a.get("modele", "")
            for k in a.get("coloris", []):
                yield "data/materiel.json", k["nom"]
    for t in m["tenues"]:
        yield "data/materiel.json", t["nom"]
    for s in lire("monde/stations.json").values():
        for k in ("country", "region", "tagline", "continent"):
            yield "data/monde/stations.json", s.get(k, "")
    for sorte in lire("monde/carte.json")["noms"].values():
        for n in sorte:
            yield "data/monde/carte.json", n[0]


def textes():
    """clé -> {ou, pluriel}, dans l'ordre du jeu, et la liste des problèmes d'écriture."""
    non, out, soucis = lignes_de("ignorer.txt"), collections.OrderedDict(), []
    for rel, ligne, cle, pluriel, pb in du_code():
        if cle.split(SEP)[-1] in non:
            continue
        cle, pluriel = cle.replace("\\u00a0", "\u00a0"), pluriel and pluriel.replace("\\u00a0", "\u00a0")   # un .po n'a pas ce code
        if pb:
            soucis.append((rel, ligne, cle, pb))
            if pb == "morceau collé":
                continue
        e = out.setdefault(cle, {"ou": [], "pluriel": pluriel})
        e["pluriel"] = e["pluriel"] or pluriel
        if rel not in e["ou"]:
            e["ou"].append(rel)
    for rel, t in list(des_donnees()) + [("langues/ajouts.txt", t) for t in sorted(lignes_de("ajouts.txt"))]:
        t = t.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
        if t and t not in non and re.search(r"[^\W\d_]", t.replace("%s", "")):
            e = out.setdefault(t, {"ou": [], "pluriel": None})
            if rel not in e["ou"]:
                e["ou"].append(rel)
    return out, soucis


# ---------------------------------------------------------------- fichiers .po

def lire_po(code):
    p = DOSSIER / (code + ".po")
    out = collections.OrderedDict()
    if not p.exists():
        return out
    for bloc in p.read_text("utf8").split("\n\n")[1:]:
        champs = dict(re.findall(r'^(msg\w+(?:\[\d\])?) "(.*)"$', bloc, re.M))
        if "msgid" in champs:
            cle = (champs["msgctxt"] + SEP if "msgctxt" in champs else "") + champs["msgid"]
            out[cle] = [v for k, v in champs.items() if k.startswith("msgstr")]
    return out


def ecrire_po(code, trad, tous):
    bouts = ['msgid ""\nmsgstr ""\n"Language: %s\\n"\n"Content-Type: text/plain; charset=UTF-8\\n"\n"Plural-Forms: %s\\n"' % (code, PLURIELS[code])]
    for cle, e in tous.items():
        if cle not in trad:
            continue
        ctx, _, texte = cle.rpartition(SEP)
        l = ["#: " + " ".join(e["ou"])]
        if ctx:
            l.append('msgctxt "%s"' % ctx)
        l.append('msgid "%s"' % texte)
        if e["pluriel"]:
            l.append('msgid_plural "%s"' % e["pluriel"])
            l += ['msgstr[%d] "%s"' % x for x in enumerate(trad[cle])]
        else:
            l.append('msgstr "%s"' % trad[cle][0])
        bouts.append("\n".join(l))
    (DOSSIER / (code + ".po")).write_text("\n\n".join(bouts) + "\n", "utf8", newline="\n")


# ---------------------------------------------------------------- commandes

def liste(a):
    tous, _ = textes()
    fait = {c: lire_po(c) for c in LANGUES}
    reste = [k for k in tous if any(k not in fait[c] for c in LANGUES)]
    if a.vers:
        pathlib.Path(a.vers).write_text(json.dumps(reste, ensure_ascii=False), "utf8")
    vu = None
    for i, k in enumerate(reste):
        if tous[k]["ou"][0] != vu:
            vu = tous[k]["ou"][0]
            print("##", vu)
        print(i, k.replace(SEP, " @ ")[::1] + (" ~ " + tous[k]["pluriel"] if tous[k]["pluriel"] else ""))


def ajouter(a):
    tous, _ = textes()
    cles = json.loads(pathlib.Path(a.vers).read_text("utf8"))
    fait = {c: lire_po(c) for c in LANGUES}
    n = 0
    for l in pathlib.Path(a.lot).read_text("utf-8-sig").replace("\\u00a0", "\u00a0").splitlines():
        if not l.strip() or l.startswith("#"):
            continue
        c = l.split("|")
        if c[0].isdigit():
            cle = cles[int(c[0])].replace("\\u00a0", "\u00a0")
        else:
            cle = c[0].replace(" @ ", SEP)
        if len(c) == 2:
            c = [c[0]] + [c[1]] * 6        # même texte partout
        if len(c) != 7:
            sys.exit("Ligne mal formée : " + l)
        for code, v in zip(LANGUES, c[1:]):
            fait[code][cle] = v.split("~") if tous.get(cle, {}).get("pluriel") else [v]
        n += 1
    for code in LANGUES:
        ecrire_po(code, fait[code], tous)
    print(n, "textes rangés")


def dbf(chemin):
    z = zipfile.ZipFile(chemin)
    b = z.read(next(n for n in z.namelist() if n.endswith(".dbf")))
    nb, tete, large = struct.unpack("<IHH", b[4:12])
    champs, p = [], 32
    while b[p] != 13:
        champs.append((b[p:p + 11].split(b"\0")[0].decode(), b[p + 16]))
        p += 32
    for i in range(nb):
        o, r = tete + i * large + 1, {}
        for k, l in champs:
            r[k] = b[o:o + l].decode("utf8", "replace").strip(" \0")
            o += l
        yield r


def monde(a):
    tous, _ = textes()
    fait = {c: lire_po(c) for c in LANGUES}
    ou = pathlib.Path(a.cache) / "monde"
    for z in ("ne_10m_admin_0_countries.zip", "ne_10m_geography_regions_polys.zip"):
        for r in dbf(ou / z):
            fr = r["NAME_FR"]
            if fr in tous:
                for c in LANGUES:
                    v = r["NAME_" + c.upper()] or r["NAME_EN"] or fr
                    fait[c].setdefault(fr, [v])
    for c in LANGUES:
        ecrire_po(c, fait[c], tous)


def police(a):
    from fontTools import subset, ttLib
    from fontTools.varLib import instancer
    # Les caractères des traductions, ceux du code (crédits, noms de lieux) et des fiches de station.
    s = "".join(p.read_text("utf8") for p in list(DOSSIER.glob("*.po")) + list(JEU.rglob("*.gd")) + list((JEU / "data/stations").glob("*/station.json"))
                if ".godot" not in str(p))
    voulu = {ord(c) for c in s if ord(c) >= 0x2e80} | set(range(0x3000, 0x3020)) | set(range(0xff01, 0xff5f))
    for gras in (500, 800):
        f = ttLib.TTFont(a.source)
        instancer.instantiateVariableFont(f, {"wght": gras}, inplace=True)
        o = subset.Options(layout_features=["kern", "locl", "vert"], name_IDs=[0, 1, 2, 3, 4, 5, 6, 13, 14], hinting=False)
        u = subset.Subsetter(o)
        u.populate(unicodes=voulu)
        u.subset(f)
        vers = JEU / "fonts" / ("NotoSansSC-%d.ttf" % gras)
        f.save(vers)
        print(vers.name, len(f.getBestCmap()), "caractères,", vers.stat().st_size // 1024, "Ko")


def reperes(s):
    """Les %s gardent leur ordre, les {nom} peuvent en changer."""
    r = REPERE.findall(s)
    return [x for x in r if x[0] == "%"] + sorted(x for x in r if x[0] == "{")


def verifier(_a):
    tous, soucis = textes()
    fautes, chantier = [], []
    for rel, ligne, cle, pb in soucis:
        (chantier if rel.startswith(CHANTIER) else fautes).append("%s:%d %s : %s" % (rel, ligne, pb, cle))
    trad = {c: lire_po(c) for c in LANGUES}
    for c in LANGUES:
        for cle, e in tous.items():
            fr = cle.split(SEP)[-1]
            if cle not in trad[c]:
                ici = chantier if all(o.startswith(CHANTIER) for o in e["ou"]) else fautes
                ici.append("%s : manque « %s » (%s)" % (c, fr, e["ou"][0]))
                continue
            formes = trad[c][cle]
            if e["pluriel"] and len(formes) != int(PLURIELS[c][9]):
                fautes.append("%s : %d formes de pluriel pour « %s »" % (c, len(formes), fr))
            for v in formes:
                if not v.strip():
                    fautes.append("%s : vide « %s »" % (c, fr))
                if reperes(v) != reperes(e["pluriel"] or fr):
                    fautes.append("%s : repères %s au lieu de %s dans « %s » (%s)" % (c, reperes(v), reperes(e["pluriel"] or fr), v, fr))
                if v.count("\\n") != fr.count("\\n"):
                    fautes.append("%s : retours à la ligne différents dans « %s »" % (c, v))
                # Un Label traduit à nouveau ce qu'on lui donne : le résultat ne doit pas être une autre clé.
                if cle == fr != v and v in trad[c] and trad[c][v][0] != v and v in tous:
                    fautes.append("%s : « %s » donne « %s », qui se traduit encore en « %s »" % (c, fr, v, trad[c][v][0]))
    noms = collections.Counter()
    for p in (JEU / "data/stations").glob("*/station.json"):
        d = json.loads(p.read_text("utf8"))
        for k in ("pistes", "lifts", "poi"):
            for x in d[k]:
                if x["name"] in tous and any(trad[c].get(x["name"], [x["name"]])[0] != x["name"] for c in LANGUES):
                    noms["%s (%s, %s)" % (x["name"], k, p.parent.name)] += 1
    for f in fautes:
        print("FAUTE", f)
    print("%d textes, %d langues, %d fautes. En chantier : %d. Noms propres semblables à un texte : %s"
          % (len(tous), len(LANGUES) + 1, len(fautes), len(chantier), ", ".join(noms) or "aucun"))
    if _a.tout:
        print("\n".join(chantier))
    sys.exit(1 if fautes else 0)


if __name__ == "__main__":
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("commande", choices=["liste", "ajouter", "monde", "police", "verifier"])
    a.add_argument("lot", nargs="?")
    a.add_argument("--vers", default="", help="fichier qui garde les numéros entre « liste » et « ajouter »")
    a.add_argument("--cache", default="D:/OpenSkiTour/cache-donnees")
    a.add_argument("--source", default="", help="NotoSansSC.ttf complet")
    a.add_argument("--tout", action="store_true", help="montre aussi les fichiers en chantier")
    a = a.parse_args()
    globals()[a.commande](a)
