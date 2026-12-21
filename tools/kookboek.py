"""ZatteSchoep Kookboek vanaf de computer bijwerken (gebruikt door Claude of door jezelf).

Gebruik:
  python tools/kookboek.py recept pad/naar/recept.json   recept toevoegen (één object of een lijst)
  python tools/kookboek.py recepten                      alle recepttitels tonen
  python tools/kookboek.py boodschap "1 liter melk" ...  boodschappen toevoegen
  python tools/kookboek.py lijst                         openstaande boodschappen tonen

Een recept-JSON ziet er zo uit:
  {"title": "...", "servings": 4, "minutes": 30, "tags": ["vega"],
   "ingredients": ["400 g spaghetti", "..."], "steps": ["...", "..."],
   "notes": "", "source": "https://..."}

De inloggegevens staan in .env naast deze map (zie .env.example). Alleen standaard-Python nodig.
"""
import json
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FIELDS = ("title", "servings", "minutes", "tags", "ingredients", "steps", "notes", "source")


def load_env():
    env_file = ROOT / ".env"
    if not env_file.exists():
        sys.exit("Geen .env gevonden. Kopieer .env.example naar .env en vul het in.")
    env = {}
    for line in env_file.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            env[k.strip()] = v.strip()
    missing = [k for k in ("SUPABASE_URL", "SUPABASE_ANON_KEY", "KOOKBOEK_EMAIL", "KOOKBOEK_WACHTWOORD") if not env.get(k)]
    if missing:
        sys.exit("Vul in .env nog in: " + ", ".join(missing))
    return env


def call(method, url, key, token=None, body=None, prefer=None):
    headers = {"apikey": key, "Content-Type": "application/json", "Authorization": "Bearer " + (token or key)}
    if prefer:
        headers["Prefer"] = prefer
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read().decode("utf-8")
            return json.loads(raw) if raw else None
    except urllib.error.HTTPError as e:
        sys.exit(f"Supabase gaf een fout ({e.code}): {e.read().decode('utf-8', 'replace')}")


def login(env):
    url = env["SUPABASE_URL"].rstrip("/")
    res = call("POST", url + "/auth/v1/token?grant_type=password", env["SUPABASE_ANON_KEY"],
               body={"email": env["KOOKBOEK_EMAIL"], "password": env["KOOKBOEK_WACHTWOORD"]})
    return url + "/rest/v1", env["SUPABASE_ANON_KEY"], res["access_token"]


def clean_recipe(r):
    if not isinstance(r, dict) or not str(r.get("title", "")).strip():
        sys.exit("Elk recept heeft minstens een 'title' nodig.")
    out = {k: r[k] for k in FIELDS if k in r and r[k] is not None}
    for k in ("tags", "ingredients", "steps"):
        if k in out:
            out[k] = [str(x).strip() for x in out[k] if str(x).strip()]
    if "tags" in out:
        out["tags"] = [t.lower() for t in out["tags"]]
    return out


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    cmd, args = sys.argv[1], sys.argv[2:]
    rest, key, token = login(load_env())

    if cmd == "recept":
        if not args:
            sys.exit("Geef het pad naar een recept-JSON op.")
        data = json.loads(Path(args[0]).read_text(encoding="utf-8"))
        rows = [clean_recipe(r) for r in (data if isinstance(data, list) else [data])]
        saved = call("POST", rest + "/recipes", key, token, rows, prefer="return=representation")
        for r in saved:
            print("Opgeslagen:", r["title"])
    elif cmd == "recepten":
        for r in call("GET", rest + "/recipes?select=title,minutes,servings&order=title", key, token):
            print(f"- {r['title']} ({r.get('minutes') or '?'} min, {r.get('servings') or '?'} pers.)")
    elif cmd == "boodschap":
        if not args:
            sys.exit("Geef minstens één boodschap op.")
        call("POST", rest + "/groceries", key, token, [{"name": a} for a in args])
        print(f"{len(args)} boodschap(pen) toegevoegd.")
    elif cmd == "lijst":
        for g in call("GET", rest + "/groceries?select=name,recipe&done=eq.false&order=created_at", key, token):
            print("- " + g["name"] + (f"  (voor {g['recipe']})" if g.get("recipe") else ""))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
