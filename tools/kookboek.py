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
import sys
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
  "steps": ["Kook de pasta.", "Meng met de pesto."],
  "notes": "",
  "source": "https://..."
}

Ingrediëntregels: begin met de hoeveelheid voor het hele recept, dan de eenheid, dan het ingrediënt.
Eenheden die het kookboek herkent: g, kg, ml, cl, dl, l, el, tl, teen/tenen, bos, blad, knol, stuk,
blik, zak, zakje, pak, pot, potje, plak, takje, snuf, scheut, handje. Zonder eenheid telt het als stuks.
Breuken mogen: ½, ¼, ¾, 1/2, 1,5. Wat achter een komma staat is uitleg: "1 ui, gesnipperd" koop je als "Ui".
Regels zonder getal ("zout en peper") komen op de lijst zonder hoeveelheid.
Het kookboek rekent hiermee om naar het aantal personen dat je in de app kiest.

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


def add_recipes(token, source, replace):
    raw = sys.stdin.read() if source == "-" else Path(source).read_text(encoding="utf-8")
    try:
        data = json.loads(raw)
    except ValueError as e:
        sys.exit("Geen geldige JSON: {}".format(e))
    rows = [clean_recipe(r) for r in (data if isinstance(data, list) else [data])]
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
