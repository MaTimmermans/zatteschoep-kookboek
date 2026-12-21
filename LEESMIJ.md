# ZatteSchoep Kookboek

Boodschappenlijst en receptenboek als webapp. Op je telefoon zet je hem als icoon op je beginscherm.
De gegevens staan in Supabase. Claude kan vanaf je computer recepten toevoegen met `tools/kookboek.py`.

Je doet dit één keer en bent er ongeveer 15 minuten mee bezig.

## 1. Supabase (de opslag)

1. Maak een gratis account aan op https://supabase.com en kies **New project**. Een naam als `zatteschoep-kookboek` is goed. Kies als regio **West EU** en bewaar het databasewachtwoord ergens; dat heb je verder niet nodig.
2. Ga naar **SQL Editor > New query**, plak de inhoud van `supabase/schema.sql` erin en klik op **Run**.
3. Ga naar **Authentication > Users > Add user > Create new user**. Vul je e-mailadres en een wachtwoord in en zet **Auto Confirm User** aan. Met deze gegevens log je straks in.
4. Ga naar **Authentication > Sign In / Providers** en zet **Allow new users to sign up** uit. Dan kan niemand anders een account aanmaken.
5. Ga naar **Project Settings > API** (of **Data API**) en kopieer:
   - de **Project URL**
   - de **anon public** key

## 2. Gegevens invullen

- Open `config.js` en vul de Project URL en de anon key in.
- Kopieer `.env.example` naar `.env` en vul daar dezelfde URL en key in, plus het e-mailadres en wachtwoord uit stap 1.3. Dit bestand gebruikt het script op je computer. Het komt niet online.

## 3. GitHub Pages (de website)

1. Maak een gratis account aan op https://github.com en maak een nieuwe repository, bijvoorbeeld `zatteschoep-kookboek`. Kies **Public**; dat is nodig voor gratis Pages. Je recepten staan niet in de code maar in Supabase achter je login.
2. Klik op **uploading an existing file** en sleep deze bestanden erin: `index.html`, `config.js`, `manifest.webmanifest`, `icon-192.png`, `icon-512.png`. Upload **niet** het bestand `.env`.
3. Ga naar **Settings > Pages**, kies bij Source **Deploy from a branch**, branch `main`, map `/ (root)`, en klik op **Save**.
4. Na een minuut staat de app op `https://JOUWNAAM.github.io/zatteschoep-kookboek/`.

## 4. Op je telefoon

Open die link en log in.
- **iPhone (Safari):** tik op Delen en dan op **Zet op beginscherm**.
- **Android (Chrome):** tik op het menu ⋮ en dan op **Toevoegen aan startscherm**.

Je blijft ingelogd, dus de app opent daarna meteen.

## Recepten laten toevoegen door Claude

Open deze map in Claude Code op je computer en vraag bijvoorbeeld:
"Zoek een recept voor een snelle Thaise curry voor 2 en zet het in mijn ZatteSchoep Kookboek."
Claude maakt dan een recept-JSON en voert `python tools/kookboek.py recept recept.json` uit.

Andere opdrachten:

```
python tools/kookboek.py recepten
python tools/kookboek.py boodschap "1 liter melk" "6 eieren"
python tools/kookboek.py lijst
```
