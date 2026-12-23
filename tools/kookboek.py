"""ZatteSchoep Kookboek bijwerken vanaf elke computer, door Claude of door jezelf.

Dit is één los bestand: je hebt de repo niet nodig, alleen Python 3.6 of nieuwer.
Downloaden:
  https://raw.githubusercontent.com/MaTimmermans/zatteschoep-kookboek/main/tools/kookboek.py

Eén keer per computer inloggen (dit typ je zelf, het wachtwoord komt niet in de chat):
  python kookboek.py instellen

Daarna:
  python kookboek.py formaat                    uitleg van het recept-JSON (voor Claude)
  python kookboek.py recept recept.json         recept(en) toevoegen; '-' leest van stdin
  python kookboek.py recept recept.json --vervang   een bestaand recept met dezelfde titel overschrijven
  python kookboek.py controleer recept.json     de bereiding tonen met ingevulde hoeveelheden, zonder iets op te slaan
  python kookboek.py recepten                   alle recepttitels tonen
  python kookboek.py boodschap "1 liter melk"   boodschappen op je eigen lijst zetten
  python kookboek.py lijst                      je openstaande boodschappen tonen
  python kookboek.py uitloggen                  de inloggegevens van deze computer wissen

Inloggegevens zoekt het script in deze volgorde:
  1. de omgevingsvariabelen KOOKBOEK_EMAIL en KOOKBOEK_WACHTWOORD;
  2. een .env in de huidige map, naast dit script of in de map erboven (de repo);
  3. het bestand dat 'instellen' maakt: ~/.zatteschoep-kookboek
"""
import getpass
import json
import os
import re
import sys
import unicodedata
import urllib.error
import urllib.request
from pathlib import Path

# Deze twee staan ook in config.js op de website: ze zijn openbaar. Je data is beschermd door de login.
SUPABASE_URL = "https://tcpfhsvqwpbovumthztm.supabase.co"
SUPABASE_KEY = "sb_publishable_0bD11F4yMYBb2kZhsK5mxw_yRAEI-p0"

HERE = Path(__file__).resolve().parent
LOGIN_FILE = Path.home() / ".zatteschoep-kookboek"
FIELDS = ("title", "servings", "minutes", "tags", "ingredients", "steps", "notes", "source", "about")

FORMAAT = """Een recept is een JSON-object (of een lijst ervan):

{
  "title": "Spaghetti met pesto",            verplicht
  "servings": 4,                              voor hoeveel personen de hoeveelheden zijn
  "minutes": 25,                              bereidingstijd
  "tags": ["vega", "pasta"],                  kleine letters
  "about": "Korte inleiding.",                optioneel
  "ingredients": ["400 g spaghetti", "1 potje pesto", "2 tenen knoflook", "zout en peper"],
  "steps": ["Kook {spaghetti} in ruim gezouten water.", "Bak {½ knoflook} en meng met {pesto}."],
  "notes": "",
  "source": "https://..."
}

Ingrediëntregels: begin met de hoeveelheid voor het hele recept, dan de eenheid, dan het ingrediënt.
Eenheden die het kookboek herkent: g, kg, ml, cl, dl, l, el, tl, teen/tenen, bos, blad, knol, stuk,
blik, zak, zakje, pak, pot, potje, plak, takje, snuf, scheut, handje. Zonder eenheid telt het als stuks.
Breuken mogen: ½, ¼, ¾, 1/2, 1,5. Wat achter een komma staat is uitleg: "1 ui, gesnipperd" koop je als "Ui".
Regels zonder getal ("zout en peper") komen op de lijst zonder hoeveelheid.
Het kookboek rekent hiermee om naar het aantal personen dat je in de app kiest.

Hoeveelheden in de bereiding: zet een ingrediënt tussen accolades en de app vult de hoeveelheid in,
omgerekend naar het gekozen aantal personen. Schrijf dus nooit zelf "de helft van de tomaten".
  {tomaten}            de hele hoeveelheid van die regel:  "Voeg {tomaten} toe" -> "Voeg 1 kg tomaten toe"
  {½ tomaten}          een deel ervan; ook ¼ ¾ ⅓ ⅔ ⅛, 1/3 of 0,5:  -> "500 g tomaten"
  {1/6 korianderpoeder}  kleine lepelhoeveelheden worden theelepels: ⅙ van 2 el -> "1 tl korianderpoeder"
  {olijfolie, voor de saus}   kies tussen twee regels met hetzelfde ingrediënt via de toelichting;
                              de app toont alleen "olijfolie"
Het woord tussen de accolades is wat in de stap komt te staan; het mag enkelvoud/meervoud of een deel
van de naam zijn ({kip} vindt "kippendijen"). Regels zonder getal ("zout en peper") geven alleen de naam.
Bij stuks zet de app het woord zelf in enkelvoud of meervoud: {uien} wordt "1 ui" of "3 uien".
Telt de regel in een woord dat geen eenheid is ("2 sneetjes brood"), neem dat woord dan mee: {sneetjes brood},
anders staat er "2 brood".
Verdeel je een ingrediënt over stappen, laat de delen dan optellen tot het geheel: {½ knoflook} en later
{½ knoflook}, of {⅓ uien} en {⅔ uien}. Water en andere dingen die je niet koopt: gewoon in de stap
("voeg 150 ml water toe"), niet in de ingrediënten.
Het script weigert een recept waarin een {verwijzing} bij geen enkel ingrediënt past.
Controleer vooraf met: python kookboek.py controleer recept.json

Bestaat er al een recept met dezelfde titel, dan slaat het script het over, tenzij je --vervang meegeeft.
Recepten uit een draaiboek (zoals het kerstdiner) kun je niet vervangen: die beheer je in de app."""


def out(text):
    try:
        print(text)
    except UnicodeEncodeError:  # oude Windows-console
        print(text.encode(sys.stdout.encoding or "ascii", "replace").decode(sys.stdout.encoding or "ascii"))


def read_env_file(path):
    env = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            env[k.strip()] = v.strip()
    return env


def credentials():
    email, pw = os.environ.get("KOOKBOEK_EMAIL"), os.environ.get("KOOKBOEK_WACHTWOORD")
    if email and pw:
        return email, pw
    for p in (Path.cwd() / ".env", HERE / ".env", HERE.parent / ".env", LOGIN_FILE):
        if p.is_file():
            env = read_env_file(p)
            if env.get("KOOKBOEK_EMAIL") and env.get("KOOKBOEK_WACHTWOORD"):
                return env["KOOKBOEK_EMAIL"], env["KOOKBOEK_WACHTWOORD"]
    sys.exit("Nog niet ingelogd op deze computer. Voer zelf uit: python kookboek.py instellen")


def call(method, path, token=None, body=None, prefer=None):
    headers = {"apikey": SUPABASE_KEY, "Content-Type": "application/json", "Authorization": "Bearer " + (token or SUPABASE_KEY)}
    if prefer:
        headers["Prefer"] = prefer
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(SUPABASE_URL + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read().decode("utf-8")
            return json.loads(raw) if raw else None
    except urllib.error.HTTPError as e:
        detail = e.read().decode("utf-8", "replace")
        if path.startswith("/auth/") and e.code in (400, 401):
            sys.exit("Inloggen lukt niet: controleer gebruikersnaam en wachtwoord (python kookboek.py instellen).")
        sys.exit("Supabase gaf een fout ({}): {}".format(e.code, detail))
    except urllib.error.URLError as e:
        sys.exit("Geen verbinding met Supabase: {}".format(e.reason))


def login_email(naam):
    # Een gebruikersnaam is in Supabase naam@zatteschoep.invalid; een echt e-mailadres blijft zoals het is.
    naam = naam.strip().lower()
    return naam if "@" in naam else naam + "@zatteschoep.invalid"


def login(email, pw):
    return call("POST", "/auth/v1/token?grant_type=password", body={"email": login_email(email), "password": pw})["access_token"]


def instellen():
    out("Log in met je account van het ZatteSchoep Kookboek.")
    out("Nog geen account? Laat iemand je uitnodigen via de app (Projecten > Iemand uitnodigen).")
    email = input("Gebruikersnaam: ").strip()
    pw = getpass.getpass("Wachtwoord (je ziet niet wat je typt): ")
    login(email, pw)
    LOGIN_FILE.write_text("KOOKBOEK_EMAIL={}\nKOOKBOEK_WACHTWOORD={}\n".format(email, pw), encoding="utf-8")
    try:
        os.chmod(str(LOGIN_FILE), 0o600)
    except OSError:
        pass
    out("Gelukt. De inloggegevens staan in {} (alleen voor jouw gebruiker).".format(LOGIN_FILE))


def clean_recipe(r):
    if not isinstance(r, dict) or not str(r.get("title", "")).strip():
        sys.exit("Elk recept heeft minstens een 'title' nodig. Zie: python kookboek.py formaat")
    unknown = [k for k in r if k not in FIELDS]
    if unknown:
        out("Let op, deze velden worden genegeerd: " + ", ".join(unknown))
    rec = {k: r[k] for k in FIELDS if k in r and r[k] is not None}
    rec["title"] = str(rec["title"]).strip()
    for k in ("tags", "ingredients", "steps"):
        if k in rec:
            if isinstance(rec[k], str):
                rec[k] = rec[k].splitlines()
            rec[k] = [str(x).strip() for x in rec[k] if str(x).strip()]
    if "tags" in rec:
        rec["tags"] = [t.lower() for t in rec["tags"]]
    for k in ("servings", "minutes"):
        if k in rec:
            try:
                rec[k] = int(rec[k])
            except (TypeError, ValueError):
                sys.exit("'{}' moet een heel getal zijn in '{}'.".format(k, rec["title"]))
    return rec


# ---------- hoeveelheden in de bereiding ----------
# Dezelfde regels als stepParts/findRef/fmtStep in voorraad.js (de app); houd ze gelijk.
UNIT_WORDS = {
    "g": ("g", 1), "gr": ("g", 1), "gram": ("g", 1), "kg": ("g", 1000), "kilo": ("g", 1000), "ons": ("g", 100),
    "ml": ("ml", 1), "cl": ("ml", 10), "dl": ("ml", 100), "l": ("ml", 1000), "liter": ("ml", 1000),
    "el": ("el", 1), "eetlepel": ("el", 1), "eetlepels": ("el", 1), "tl": ("tl", 1), "theelepel": ("tl", 1), "theelepels": ("tl", 1),
    "teen": ("clove", 1), "teentje": ("clove", 1), "teentjes": ("clove", 1), "tenen": ("clove", 1),
    "bos": ("bunch", 1), "bosje": ("bunch", 1), "bossen": ("bunch", 1), "bosjes": ("bunch", 1),
    "blad": ("leaf", 1), "blaadje": ("leaf", 1), "blaadjes": ("leaf", 1), "knol": ("bulb", 1), "knollen": ("bulb", 1),
    "stuk": ("pc", 1), "stuks": ("pc", 1), "st": ("pc", 1),
    "blik": ("blik", 1), "blikken": ("blik", 1), "blikje": ("blik", 1), "blikjes": ("blik", 1),
    "zak": ("zak", 1), "zakken": ("zak", 1), "zakje": ("zakje", 1), "zakjes": ("zakje", 1),
    "pak": ("pak", 1), "pakken": ("pak", 1), "pakje": ("pak", 1), "pakjes": ("pak", 1),
    "pot": ("pot", 1), "potten": ("pot", 1), "potje": ("potje", 1), "potjes": ("potje", 1),
    "plak": ("plak", 1), "plakken": ("plak", 1), "plakje": ("plak", 1), "plakjes": ("plak", 1),
    "takje": ("takje", 1), "takjes": ("takje", 1), "snuf": ("snuf", 1), "snufje": ("snuf", 1),
    "scheut": ("scheut", 1), "scheutje": ("scheut", 1), "handje": ("handje", 1), "handvol": ("handje", 1),
    "fles": ("fles", 1), "flessen": ("fles", 1), "flesje": ("fles", 1), "flesjes": ("fles", 1)}
UNIT_NAMES = {"pc": ("", ""), "bunch": ("bos", "bossen"), "clove": ("teen", "tenen"), "leaf": ("blad", "blaadjes"),
              "bulb": ("knol", "knollen"), "el": ("el", "el"), "tl": ("tl", "tl"), "blik": ("blik", "blikken"),
              "zak": ("zak", "zakken"), "zakje": ("zakje", "zakjes"), "pak": ("pak", "pakken"), "pot": ("pot", "potten"),
              "potje": ("potje", "potjes"), "plak": ("plak", "plakken"), "takje": ("takje", "takjes"),
              "snuf": ("snuf", "snufjes"), "scheut": ("scheut", "scheutjes"), "handje": ("handje", "handjes"), "fles": ("fles", "flessen")}
FRAC = {"½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1 / 3, "⅔": 2 / 3, "⅛": 0.125}
NUM = r"(\d+\s?[½¼¾]|\d+[.,]\d+|\d+\s?/\s?\d+|\d+|[½¼¾])"
STEP_REF = re.compile(r"\{([^{}\n]+)\}")


def _num(raw):
    raw = re.sub(r"\s", "", raw)
    m = re.match(r"^(\d+)([½¼¾])$", raw)
    if m:
        return int(m.group(1)) + FRAC[m.group(2)]
    if raw in FRAC:
        return FRAC[raw]
    if "/" in raw:
        a, b = raw.split("/")
        return int(a) / int(b) if int(b) else float("nan")
    return float(raw.replace(",", "."))


def parse_line(line):
    """'500 g spaghetti, gekookt' -> (500, 'g', 'Spaghetti'); zonder getal is qty None."""
    s = re.sub(r"\s+", " ", re.sub(r"\([^)]*\)", " ", str(line or ""))).strip()
    qty, unit, name = None, "", s
    m = re.match("^" + NUM + r"\s*(.*)$", s)
    if m:
        n = _num(m.group(1))
        word = m.group(2).split(" ")[0].lower().rstrip(".")
        u = UNIT_WORDS.get(word)
        qty, unit = n * (u[1] if u else 1), (u[0] if u else "pc")
        name = m.group(2)[len(m.group(2).split(" ")[0]):].strip() if u else m.group(2)
    name = re.sub(r"^(van|aan)\s+", "", name, flags=re.I).split(",")[0].strip()
    return qty, unit, name[:1].upper() + name[1:]


def _words(name):
    s = unicodedata.normalize("NFD", re.sub(r"\([^)]*\)", " ", str(name or "")).lower())
    s = "".join(c for c in s if not unicodedata.combining(c))
    return [w for w in re.sub(r"[^a-z0-9]+", " ", s).split() if w]


def _squash(w):
    return re.sub(r"([^aeiou])\1$", r"\1", re.sub(r"([aeou])\1", r"\1", w))


def _forms(w):
    w = {"eieren": "ei", "eitje": "ei", "eitjes": "ei"}.get(w, w)
    out = {w}
    if len(w) >= 4 and w.endswith("en"):
        out.add(w[:-2])
    if len(w) >= 4 and w.endswith("s"):
        out.add(w[:-1])
    if len(w) >= 5 and w.endswith("jes"):
        out.add(w[:-3])
    if len(w) >= 4 and w.endswith("je"):
        out.add(w[:-2])
    for x in list(out):
        out.add(_squash(x))
        if x.endswith("t") and w.endswith("tje"):
            out.add(x[:-1])
    return out


def _word_match(a, b):
    return bool(_forms(a) & _forms(b))


def _match_score(a_name, b_name):
    a, b = _words(a_name), _words(b_name)
    if not a or not b or not all(any(_word_match(x, y) for y in b) for x in a):
        return 0
    return 2 if len(a) == len(b) and all(any(_word_match(x, y) for x in a) for y in b) else 1


def _word_hit(t, n):
    if _word_match(t, n):
        return True
    return any((len(f) >= 4 and f in n) or (len(f) == 3 and n.startswith(f)) for f in _forms(t))


def find_ref(ref, cands):
    """Index van de ingrediëntregel waar {ref} naar verwijst, of -1. cands: [(naam, hele regel)]."""
    best, score = -1, 0
    for i, (name, label) in enumerate(cands):
        t, n = _words(ref), _words(name)
        s = 3 if _match_score(ref, name) == 2 else 2 if _match_score(ref, label or name) else \
            1 if t and n and all(any(_word_hit(x, y) for y in n) for x in t) else 0
        if s > score:
            best, score = i, s
    return best


def step_refs(step):
    """'Voeg {½ tomaten} toe' -> [('{½ tomaten}', 'tomaten', 0.5)]"""
    refs = []
    for m in STEP_REF.finditer(str(step or "")):
        inner, frac = m.group(1).strip(), 1.0
        f = re.match(r"^(\d+\s?/\s?\d+|\d+[.,]\d+|\d+(?=\s)|[½¼¾⅓⅔⅛])\s*(\S.*)$", inner)
        if f:
            raw = re.sub(r"\s", "", f.group(1))
            try:
                frac = FRAC[raw] if raw in FRAC else (int(raw.split("/")[0]) / int(raw.split("/")[1]) if "/" in raw else float(raw.replace(",", ".")))
            except (ValueError, ZeroDivisionError):
                frac = 1.0
            inner = f.group(2)
        refs.append((m.group(0), inner, frac if frac > 0 else 1.0))
    return refs


def _trim(v):
    return ("%.2f" % v).rstrip("0").rstrip(".").replace(".", ",")


UNCOUNTED = {"witlof", "spinazie", "sla", "rucola", "prei"}


def _looks_plural(w):
    if re.search(r"'s$|jes$|eren$", w):
        return True
    if w.endswith("en") and len(w) >= 4:
        return not re.search(r"[aeou]en$", w) or w.endswith("ien")
    return w.endswith("s") and len(w) >= 4 and not re.search(r"[aiousj]s$", w)


def _singular(w):
    if w == "eieren":
        return "ei"
    if w.endswith("'s"):
        return w[:-2]
    if w.endswith("jes"):
        return w[:-1]
    if w.endswith("ien"):
        return w[:-2]
    if w.endswith("en"):
        s = w[:-2]
        if re.search(r"([bdfgklmnprst])\1$", s):
            return s[:-1]
        s = re.sub(r"v$", "f", re.sub(r"z$", "s", s))
        m = re.search(r"(^|[^aeiouy])([aou])([^aeiouy])$", s)
        return s[:-1] + m.group(2) + m.group(3) if m else s
    return w[:-1]


def _plural(w):
    if w == "ei":
        return "eieren"
    if re.search(r"(ui|ei)$", w):
        return w + "en"
    if re.search(r"(filet|steak)$", w):
        return w + "s"
    if w.endswith("forel"):
        return w + "len"
    if re.search(r"[aiouyáéíóúñ]$", w):
        return w + "'s"
    if re.search(r"(e|el|em|je)$", w) or re.search(r"[^e]er$", w):
        return w + "s"
    if re.search(r"([aeiou])\1([^aeiouy])$", w):
        return w[:-2] + re.sub(r"s$", "z", re.sub(r"f$", "v", w[-1])) + "en"
    if re.search(r"(^|[^aeiouy])[aeiou]([bdfgklmnprst])$", w):
        return w + w[-1] + "en"
    return re.sub(r"s$", "z", re.sub(r"f$", "v", w)) + "en"


def count_form(name, r):
    """Enkelvoud of meervoud bij stuks, zoals countForm in voorraad.js: '1 maïskolf', '2 maïskolven'."""
    ws = name.split(" ")
    if ws[-1].lower() in UNCOUNTED:
        return name
    if r <= 1:
        for i in range(len(ws) - 1, -1, -1):
            if _looks_plural(ws[i].lower()):
                ws[i] = _singular(ws[i])
                break
    elif re.search(r"[aeiouyáéíóúäëïöüàèñ]", ws[-1]) and not any(_looks_plural(w.lower()) for w in ws):
        ws[-1] = _plural(ws[-1])
    return " ".join(ws)


def fmt_step(q, unit, name=""):
    after = " " + name if name else ""
    if unit == "el" and q < 0.9:
        q, unit = q * 3, "tl"
    rnd = lambda x: int(x + 0.5)  # zoals Math.round in de app
    if unit in ("g", "ml"):
        if q >= 1000:
            return _trim(rnd(q / 50) * 50 / 1000) + (" kg" if unit == "g" else " L") + after
        return str(max(1, rnd(q)) if q < 10 else rnd(q / 5) * 5 if q < 100 else rnd(q / 10) * 10) + " " + unit + after
    r = max(0.25, rnd(q * 4) / 4) if q < 1 else rnd(q * 2) / 2 if q < 10 else rnd(q)
    whole, part = int(r), r - int(r)
    p = {0.25: "¼", 0.5: "½", 0.75: "¾"}.get(part, "")
    names = UNIT_NAMES.get(unit, (unit, unit))
    if names[0]:
        return (str(whole) if whole or not p else "") + p + " " + (names[0] if r <= 1 else names[1]) + after
    return (str(whole) if whole or not p else "") + p + (" " + count_form(name, r) if name else "")


def fill_steps(rec):
    """De stappen zoals de app ze toont voor het aantal personen van het recept, en de verwijzingen zonder ingrediënt."""
    lines = rec.get("ingredients") or []
    parsed = [parse_line(l) for l in lines]
    cands = [(p[2], l) for p, l in zip(parsed, lines)]
    shown, missing = [], []
    for step in rec.get("steps") or []:
        text = step
        for whole, ref, frac in step_refs(step):
            name = ref.split(",")[0].strip()
            i = find_ref(ref, cands)
            if i < 0:
                missing.append(whole)
                rep = "?" + name + "?"
            else:
                # Regels met dezelfde naam, eenheid en toelichting tellen samen (zoals in de app).
                qty = sum(p[0] for p, c in zip(parsed, cands) if p[0] and p[0] > 0 and p[1] == parsed[i][1]
                          and c[0].lower() == cands[i][0].lower() and c[1] == cands[i][1])
                rep = "[" + fmt_step(qty * frac, parsed[i][1], name) + "]" if qty > 0 else name
            text = text.replace(whole, rep, 1)
        shown.append(text)
    return shown, missing


def read_recipes(source):
    raw = sys.stdin.read() if source == "-" else Path(source).read_text(encoding="utf-8")
    try:
        data = json.loads(raw)
    except ValueError as e:
        sys.exit("Geen geldige JSON: {}".format(e))
    return [clean_recipe(r) for r in (data if isinstance(data, list) else [data])]


def check_refs(rows):
    """Stopt als een {verwijzing} in de bereiding bij geen enkel ingrediënt past; dan wordt niets opgeslagen."""
    bad = []
    for rec in rows:
        missing = fill_steps(rec)[1]
        if missing:
            bad.append("  {}: {}".format(rec["title"], ", ".join(dict.fromkeys(missing))))
    if bad:
        sys.exit("Niets opgeslagen. Deze verwijzingen in de bereiding passen bij geen ingrediënt:\n" + "\n".join(bad) +
                 "\nGebruik een woord uit de ingrediëntnaam, of zet het ingrediënt erbij. Zie: python kookboek.py formaat")


def controleer(source):
    rows = read_recipes(source)
    for rec in rows:
        shown, missing = fill_steps(rec)
        out("== {} (voor {} personen)".format(rec["title"], rec.get("servings") or 4))
        for i, s in enumerate(shown, 1):
            out("  {}. {}".format(i, s))
        if missing:
            out("  LET OP, geen ingrediënt voor: " + ", ".join(dict.fromkeys(missing)))
    out("\n[..] = hoeveelheid die de app invult en meerekent met het aantal personen; ?..? = niet gevonden.")


def add_recipes(token, source, replace):
    rows = read_recipes(source)
    check_refs(rows)
    existing = call("GET", "/rest/v1/recipes?select=id,title,ingredients_source", token)
    by_title = {r["title"].strip().lower(): r for r in existing}
    for rec in rows:
        old = by_title.get(rec["title"].lower())
        if old and not replace:
            out("Overgeslagen, bestaat al: {} (gebruik --vervang om te overschrijven)".format(rec["title"]))
        elif old and old.get("ingredients_source") == "structured":
            out("Overgeslagen: {} hoort bij een draaiboek; pas het aan in de app.".format(rec["title"]))
        elif old:
            changed = call("PATCH", "/rest/v1/recipes?id=eq." + old["id"], token, rec, prefer="return=representation")
            if changed:
                out("Vervangen: " + rec["title"])
            else:
                out("Overgeslagen: {} is van iemand anders; alleen de maker of een beheerder kan het vervangen.".format(rec["title"]))
        else:
            saved = call("POST", "/rest/v1/recipes?select=id,title,ingredients_source", token, [rec], prefer="return=representation")
            by_title[rec["title"].lower()] = saved[0]
            out("Opgeslagen: " + rec["title"])


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = [a for a in sys.argv[1:] if a.startswith("--")]
    if not args or args[0] in ("help", "hulp", "-h"):
        sys.exit(__doc__)
    cmd, rest = args[0], args[1:]
    if cmd == "formaat":
        return out(FORMAAT)
    if cmd == "instellen":
        return instellen()
    if cmd == "controleer":
        if not rest:
            sys.exit("Geef het pad naar een recept-JSON op, of '-' om van stdin te lezen.")
        return controleer(rest[0])
    if cmd == "uitloggen":
        if LOGIN_FILE.exists():
            LOGIN_FILE.unlink()
        return out("Inloggegevens van deze computer gewist.")

    token = login(*credentials())
    if cmd == "recept":
        if not rest:
            sys.exit("Geef het pad naar een recept-JSON op, of '-' om van stdin te lezen.")
        add_recipes(token, rest[0], "--vervang" in flags)
    elif cmd == "recepten":
        for r in call("GET", "/rest/v1/recipes?select=title,minutes,servings&order=title", token):
            out("- {} ({} min, {} pers.)".format(r["title"], r.get("minutes") or "?", r.get("servings") or "?"))
    elif cmd == "boodschap":
        if not rest:
            sys.exit("Geef minstens één boodschap op.")
        call("POST", "/rest/v1/groceries", token, [{"name": a} for a in rest])
        out("{} boodschap(pen) op je lijst gezet.".format(len(rest)))
    elif cmd == "lijst":
        for g in call("GET", "/rest/v1/groceries?select=name,recipe&done=eq.false&order=created_at", token):
            out("- " + g["name"] + ("  (voor {})".format(g["recipe"]) if g.get("recipe") else ""))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
