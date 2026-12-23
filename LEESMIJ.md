# ZatteSchoep Kookboek

Boodschappenlijst en receptenboek als webapp. Op je telefoon zet je hem als icoon op je beginscherm.
De gegevens staan in Supabase. Claude kan vanaf elke computer recepten toevoegen met `tools/kookboek.py` (zie onderaan).

Je doet dit één keer en bent er ongeveer 15 minuten mee bezig.

## 1. Supabase (de opslag)

1. Maak een gratis account aan op https://supabase.com en kies **New project**. Een naam als `zatteschoep-kookboek` is goed. Kies als regio **West EU** en bewaar het databasewachtwoord ergens; dat heb je verder niet nodig.
2. Ga naar **SQL Editor > New query**, plak de inhoud van `supabase/schema.sql` erin en klik op **Run**.
3. Ga naar **Authentication > Users > Add user > Create new user**. Vul als e-mailadres `jouwnaam@zatteschoep.invalid` in (of een echt e-mailadres) en een wachtwoord, en zet **Auto Confirm User** aan. Je logt straks in met `jouwnaam` (of dat e-mailadres) en dit wachtwoord.
4. Ga naar **Authentication > Sign In / Providers** en zet **Allow new users to sign up** uit. Een account maken kan dan alleen met een uitnodiging van iemand die al een account heeft (zie Uitnodigen hieronder).
5. Ga naar **Project Settings > API** (of **Data API**) en kopieer:
   - de **Project URL**
   - de **anon public** key

## 2. Gegevens invullen

- Open `config.js` en vul de Project URL en de anon key in.
- Kopieer `.env.example` naar `.env` en vul daar dezelfde URL en key in, plus de gebruikersnaam (bij `KOOKBOEK_EMAIL`) en het wachtwoord uit stap 1.3. Dit bestand gebruikt het script op je computer. Het komt niet online.

## 3. GitHub Pages (de website)

De code staat in https://github.com/MaTimmermans/zatteschoep-kookboek. De repository moet **Public** zijn voor gratis Pages. Je recepten staan niet in de code maar in Supabase, achter je login.

1. Ga op GitHub naar **Settings > Pages**, kies bij Source **Deploy from a branch**, branch `main`, map `/ (root)`, en klik op **Save**.
2. Na een minuut staat de app op https://matimmermans.github.io/zatteschoep-kookboek/.
3. Heb je `config.js` ingevuld? Zet de wijziging dan online:
   ```
   git add config.js
   git commit -m "Supabase-gegevens ingevuld"
   git push
   ```
   `.env` gaat nooit mee, want dat bestand staat in `.gitignore`.

## 4. Op je telefoon

Open die link en log in.
- **iPhone (Safari):** tik op Delen en dan op **Zet op beginscherm**.
- **Android (Chrome):** tik op het menu ⋮ en dan op **Toevoegen aan startscherm**.

Je blijft ingelogd, dus de app opent daarna meteen.

## Projecten (zoals het kerstdiner)

Onder **Projecten** in de app staan je diners en feesten. Elk project heeft een eigen pagina (`project.html?event=<slug>`) met menu, planning, keukenspullen en boodschappenlijst. Alle hoeveelheden schalen mee met het aantal gasten, vegetariërs, zwangeren en wijndrinkers. De boodschappenlijst kun je sorteren per ingrediënt (per winkelafdeling) of per gerecht. Een vinkje per ingrediënt vinkt het ingrediënt af in alle gerechten waarin het voorkomt.

- **Nieuw project:** tab Projecten, onderaan. Daarna kom je in **Menu bewerken**: voeg gangen toe en kies per gang recepten uit het kookboek.
- **Delen:** op de projectpagina onder **Delen** vul je een gebruikersnaam in (of het e-mailadres van een ouder account). Heeft diegene al een account, dan wordt diegene meteen lid. Zo niet, dan krijg je een uitnodigingslink (zie hieronder). Alle leden zien hetzelfde menu, dezelfde aantallen en dezelfde vinkjes, live. De eigenaar kan leden weghalen en het project verwijderen; een lid kan zelf weggaan.
- **Wat is van wie:** recepten zijn gedeeld met iedereen die een account heeft. Een project is alleen zichtbaar voor zijn leden. Je boodschappenlijst in de tab Boodschappen is alleen van jou.
- Gewone recepten (zoals "400 g spaghetti" voor 4 personen) worden in een project automatisch per persoon omgerekend. De database haalt daarvoor de hoeveelheid, de eenheid en het ingrediënt uit elke regel.
- `kerstdiner.html` stuurt door naar het kerstdinerproject, dus oude links blijven werken.

## Menu

In de tab **Menu** zet je de gerechten voor een etentje thuis: een klein privé-project zonder gasten, planning of wijn. Je kunt meerdere menu's bewaren (bijv. "Zaterdag met Sanne" en "Kerstavond"): bovenaan de tab kies je een menu, maak je een nieuw menu, wijzig je de naam of verwijder je het. Kies een recept bovenaan de tab, of open een recept, kies het menu en kies **Op dit menu** (met één menu: **Op mijn menu**). Tijdens het koken tik je een gerecht open en zie je meteen de ingrediënten (omgerekend naar het aantal personen) en de bereiding. Per gerecht kun je het aantal personen aanpassen, de volgorde veranderen en het als klaar markeren. **Alles op boodschappenlijst** zet de ingrediënten van alle gerechten van dat menu op je lijst. Je menu's zijn alleen van jou.

Eén keer instellen: voer `supabase/menu.sql` uit in de **SQL Editor** (na `projecten.sql`).

## Hoeveelheden in de bereiding

In de bereiding kun je naar een ingrediënt verwijzen in plaats van zelf een hoeveelheid te schrijven. Zet het ingrediënt tussen accolades. De app vult dan de hoeveelheid in voor het aantal personen dat je gekozen hebt, en zet die vet. Zo hoef je tijdens het koken niet terug te scrollen naar de ingrediënten of zelf te delen.

| Je schrijft | Ingrediënt | Voor 6 personen (recept) | Voor 3 personen |
|---|---|---|---|
| `Voeg {tomaten} toe.` | 800 g tomaten | Voeg **800 g tomaten** toe. | Voeg **400 g tomaten** toe. |
| `Bak {½ knoflook}.` | 6 tenen knoflook | Bak **3 tenen knoflook**. | Bak **1½ tenen knoflook**. |
| `Meng {1/6 korianderpoeder} erdoor.` | 2 el korianderpoeder | Meng **1 tl korianderpoeder** erdoor. | Meng **½ tl korianderpoeder** erdoor. |
| `Verhit {olijfolie, voor de saus}.` | 3 el olijfolie, voor de saus | Verhit **3 el olijfolie**. | Verhit **1½ el olijfolie**. |

- Een deel schrijf je vóór de naam: ½, ¼, ¾, ⅓, ⅔, ⅛, 1/3 of 0,5. Minder dan een eetlepel wordt theelepels.
- De naam mag enkelvoud of meervoud zijn, of een deel van de naam: `{kip}` vindt "kippendijen". Wat tussen de accolades staat, komt in de tekst.
- Bij stuks zet de app het woord zelf in enkelvoud of meervoud: `{uien}` wordt "1 ui" of "3 uien". Telt de regel in een woord dat geen eenheid is, zoals "2 sneetjes brood", neem dat woord dan mee: `{sneetjes brood}`.
- Staat hetzelfde ingrediënt er twee keer in (olie voor de marinade en voor de saus), kies dan met de toelichting achter de komma: `{olijfolie, voor de saus}`.
- Hoeveelheden in de stappen zijn afgerond op een net getal (onder 1 op een kwart, tot 10 op een half, daarboven heel; gram en milliliter op 5 of 10). Het boodschappenlijstje rondt naar boven af.
- Past een verwijzing bij geen enkel ingrediënt, dan toont de app alleen de naam. Bij het opslaan in het formulier krijg je daar een melding van.
- Dit werkt op de receptpagina, in de tab **Menu** en op de receptpagina's van een project (daar met het aantal gasten van die regel, dus ook voor vegetarische of zwangere gasten). Een database-aanpassing is niet nodig.

## Reviews

Onder elk recept kun je een review schrijven: 0 tot 5 sterren voor hoe lekker het was, 0 (heel makkelijk) tot 5 (heel moeilijk) voor hoe moeilijk, opmerkingen en tips, en eventueel een foto. Je schrijft één review per recept en kunt die later aanpassen of verwijderen. Iedereen met een account ziet alle reviews en foto's; zonder account zie je niets.

In de receptenlijst staat bij elk recept het gemiddelde (bijv. ★ 4,5, moeilijkheid 2,5, 2 reviews). Met **Sorteren** zet je de lekkerste, de makkelijkste of de recepten met de meeste reviews bovenaan; met **Laten zien** kies je bijv. alleen recepten met minstens 4 sterren, makkelijke recepten of recepten die nog geen review hebben. Dit werkt samen met zoeken en het filter op ingrediënten.

Foto's: de app verkleint een foto op je telefoon voordat hij hem uploadt (ongeveer 1280 pixels, zo'n 100 tot 300 KB, plus een klein plaatje voor de lijst). Zo past er veel in de gratis 1 GB van Supabase. Foto's staan in de opslagmap `review-fotos`, die niet openbaar is.

Eén keer instellen: voer `supabase/reviews.sql` uit in de **SQL Editor** (na `schema.sql`). Dat maakt de tabel en de opslagmap voor de foto's.

## Voorraadkast

In de tab **Voorraadkast** zet je wat je al in huis hebt, één ding per keer: `500 g spaghetti`, `6 eieren`, `bloem 1 kg` of gewoon `zout`. Zonder hoeveelheid geldt iets altijd als genoeg. Typ je iets dat er al in staat, dan telt de app het erbij op. Je voorraadkast is alleen van jou.

Op je boodschappenlijst en op de boodschappenlijst van een project staat de knop **Verreken met voorraad**. Die streept af wat je genoeg in huis hebt:
- Op je eigen lijst komt het onder **Al in huis**, apart van wat in je mandje ligt. Vink je het weer uit, dan staat het weer op je lijst.
- In een project wordt het afgevinkt, voor alle leden.
- Wat je wel hebt maar te weinig, blijft op de lijst. Staat het er in een andere maat (1 pak tegenover 500 g), dan zegt de app dat je zelf moet kijken.
- Binnen één lijst gebruikt de app je voorraad maar één keer. Je voorraad zelf verandert niet door verrekenen.
- Namen worden ruim vergeleken: `tomaat` past bij `tomaten`, en `kaas` bij `geraspte kaas`. Na het verrekenen zie je precies wat er is afgestreept, met een knop **Ongedaan maken**.

Eén keer instellen: voer `supabase/voorraad.sql` uit in de **SQL Editor** (na `projecten.sql`). De logica staat in `voorraad.js`; die gebruiken beide pagina's.

## Boodschappenlijst per afdeling

Je boodschappenlijst staat per winkelafdeling: groente bij groente, zuivel bij zuivel. De database bepaalt de afdeling zelf bij elke nieuwe boodschap, ook als Claude iets toevoegt met `tools/kookboek.py`: eerst via de ingrediëntenlijst (`ingredients`), anders geraden aan de naam. Staat iets verkeerd, tik dan onder de lijst op **Afdeling wijzigen** en kies per boodschap de juiste afdeling.

In **Instellingen** zet je de afdelingen in de volgorde waarin je door je supermarkt loopt. Die volgorde geldt ook voor de boodschappenlijst van een project, op hetzelfde apparaat. Wil je liever de volgorde waarin je dingen toevoegde, zet dan **Per winkelafdeling sorteren** uit.

Eén keer instellen: voer `supabase/afdelingen.sql` uit in de **SQL Editor** (na `projecten.sql`).

## Gastenlijst

Onder **Gasten** in een project houd je bij wie er komt. Gasten hebben geen account en zien het project niet; de leden vullen de lijst in.

- Labels maak je per project zelf, bijvoorbeeld Vegetarisch, Zwanger, Drinkt of Notenallergie. Een gast kan meerdere labels hebben.
- Bij een label kies je of het meetelt voor de recepten: **Vegetarisch** (de vegetarische porties), **Zwanger** (de porties voor zwangere gasten) of **Drinkt wijn** (het aantal flessen). Elk doel hangt aan hooguit één label. Andere labels zijn alleen ter informatie.
- Staan er gasten op de lijst, dan komen de aantallen in de gastenbalk uit de lijst en kun je ze daar niet meer zelf invullen. Iemand die vegetarisch én zwanger is, telt bij allebei mee, en één keer bij de gerechten voor vegetarische en zwangere gasten samen. Zonder label voor wijn rekent de app met alle gasten behalve de zwangere.
- Maak je de lijst weer leeg, dan blijven de laatste aantallen staan en vul je ze weer zelf in.

Eén keer instellen: voer `supabase/gasten.sql` uit in de **SQL Editor** (na `projecten.sql`).

## Kosten

Onder **Kosten** in een project zet je wat iemand heeft betaald: omschrijving, bedrag, wie betaalde (een gast van de gastenlijst), eventueel een datum, en over wie het verdeeld wordt.

- Een uitgave wordt gelijk verdeeld over alle gasten, of alleen over de gasten met één label. Zo verdeel je de wijn over wie Drinkt heeft.
- Wie een label heeft waarbij **Betaalt niet mee** aan staat (bijvoorbeeld Kok), betaalt nergens aan mee. Dat zet je bij het label onder Gasten.
- Per gast zie je wat diegene betaalde, zijn of haar aandeel, en of diegene nog moet betalen of geld terugkrijgt. De losse centen gaan naar steeds andere gasten, zodat het totaal precies klopt. Met **Kopieer overzicht** neem je de saldo's mee naar je eigen app om af te rekenen.
- Alle leden van het project mogen kosten invoeren, wijzigen en verwijderen. Een gast die iets heeft betaald, kun je pas verwijderen als die uitgaven weg of gewijzigd zijn.

Eén keer instellen: voer `supabase/kosten.sql` uit in de **SQL Editor** (na `gasten.sql`).

## Planning aanpassen

Onder **Planning** in een project staan de taken uit de recepten per dag. Je past ze aan voor dit project; de recepten zelf blijven hetzelfde.

- **Slepen**: pak een taak aan het bolletjesrijtje (⠿) en sleep hem naar een andere plek of een andere dag. Dat werkt met de muis en met je vinger. Met het toetsenbord kies je het bolletjesrijtje en gebruik je pijltje omhoog en omlaag.
- **Wijzig** bij een taak: kies een andere dag. Een verschoven recepttaak zet je daar ook weer terug zoals in het recept.
- **+ Taak toevoegen** onder een dag: een eigen taak, bijvoorbeeld "Tafel dekken". Standaard staat zo'n taak los (**Eigen taak**); je kunt hem ook aan een gerecht van het menu koppelen. Dan staat hij bij dat gerecht, ook op de receptpagina van dit project. Het recept zelf verandert niet. Eigen taken kun je wijzigen (ook het gerecht) en verwijderen.
- **Dag toevoegen** onderaan: een lege dag, tot 14 dagen vooraf of tot 3 dagen na het diner. Een lege toegevoegde dag haal je weer weg met **Dag weghalen**.
- Op de receptpagina en in het menu staan de taken op de dag waar je ze in de planning hebt gezet.
- Alle leden van het project mogen de planning aanpassen.

Eén keer instellen: voer `supabase/planning.sql` uit in de **SQL Editor** (na `projecten.sql`).

## Zonder internet

De app werkt ook zonder bereik, bijvoorbeeld achter in de supermarkt. `sw.js` bewaart de app op je telefoon en de app bewaart je laatste boodschappenlijst, recepten, voorraad, menu's en geopende projecten. Zonder verbinding zie je bovenaan een melding met de tijd van je laatste lijst.

- Afvinken, toevoegen, verwijderen en verrekenen op je boodschappenlijst werkt gewoon. Die wijzigingen wachten op je telefoon en gaan naar de database zodra je weer verbinding hebt.
- Vinkjes op de boodschappenlijst van een project werken ook zo.
- Recepten bewerken, reviews, menu's, je voorraad en projecten aanpassen kan alleen met verbinding.
- Bij uitloggen wist de app alles wat hij op het apparaat had bewaard.

Voeg je later een bestand toe aan de app (een plaatje, een script), zet het dan in `SHELL` in `sw.js` en verhoog `VERSION`.

### Gebruikersnamen

Je logt in met een gebruikersnaam en wachtwoord. Het kookboek stuurt nooit mail. Supabase kent alleen inloggen met e-mail, dus achter de schermen is gebruikersnaam `piet` het account `piet@zatteschoep.invalid`. Dat adres bestaat niet (`.invalid` is daarvoor bedoeld) en de app laat overal alleen de naam zien. Inloggen kan met of zonder hoofdletters; getoond wordt de naam zoals iemand hem koos (`Piet`), bewaard in de user metadata als `naam`. Accounts met een echt e-mailadres blijven werken: daar log je in met het hele adres. Wachtwoord vergeten? Zet een nieuw wachtwoord in Supabase onder **Authentication > Users**.

### Beheer: wie mag uitnodigen en recepten aanpassen

Nieuwe mensen uitnodigen mag standaard alleen een beheerder. De eerste beheerder is het oudste account. Een beheerder ziet in **Instellingen** het blok **Beheer** met de schakelaar **Iedereen mag nieuwe mensen uitnodigen**. Zet je die aan, dan kan iedereen met een account links maken. Zet je hem weer uit, dan blijven de links die al gemaakt zijn wel werken. Een bestaand account aan een project toevoegen (Delen) kan elk lid van dat project altijd.

Recepten: iedereen kan alle recepten lezen en nieuwe recepten maken. Een recept bewerken of verwijderen kan alleen wie het maakte, of een beheerder. Bij andermans recept zie je de knoppen Bewerken en Verwijderen niet. Met de schakelaar **Iedereen mag alle recepten bewerken en verwijderen** geef je dat vrij voor iedereen. Recepten van vóór deze regel staan op naam van de eerste beheerder. De regels staan in `supabase/recepten-rechten.sql`.

Nog een beheerder erbij: in Supabase, SQL Editor, `insert into public.beheerders (user_id) select id from auth.users where email = 'naam@zatteschoep.invalid';`. De database controleert de rechten zelf (`mag_uitnodigen()` in `supabase/uitnodigingen.sql`), dus een handige gebruiker kan de knop in de app niet omzeilen.

### Uitnodigen

Alleen wie is uitgenodigd kan een account maken. Uitnodigen kan op twee plekken:
- in de app onder **Instellingen > Iemand uitnodigen**, voor het kookboek zelf. Je klikt op **Maak link**, eventueel met een naam erbij zodat je weet voor wie de link is. Wie de link opent, kiest zelf een gebruikersnaam; daarmee logt diegene voortaan in;
- op een projectpagina onder **Delen**, op gebruikersnaam: bestaat die al, dan wordt diegene meteen lid. Zo niet, dan krijg je een link voor precies die naam, en komt de nieuwe gebruiker meteen in het project.

Je krijgt een persoonlijke link (`…/#uitnodiging=…`) die je zelf doorstuurt, bijvoorbeeld via WhatsApp. Supabase stuurt dus geen mail. Wie de link opent, kiest een gebruikersnaam (of ziet de uitgenodigde naam), kiest een wachtwoord en is daarna meteen ingelogd. Een link werkt 14 dagen en maar één keer. Openstaande uitnodigingen kun je weer intrekken.

Het account wordt gemaakt door de Edge Function `accept-invite` (`supabase/functions/accept-invite/index.ts`). Die controleert de uitnodiging en maakt het account met de geheime service-sleutel van Supabase. Die sleutel staat alleen in Supabase, niet op de website. De functie staat op "Verify JWT" uit, want wie de link opent heeft nog geen account. De geheime link is het bewijs.

Eén keer instellen: open in Supabase de **SQL Editor** en voer na elkaar uit:
1. `supabase/draaiboek.sql`: de tabellen (ingrediënten, receptregels, planning, projecten, vinkjes).
2. `supabase/projecten.sql`: leden, delen, je eigen boodschappenlijst, en het automatisch omzetten van ingrediëntregels.
3. `supabase/kerstdiner-seed.sql`: het kerstdiner zelf. Het komt bij de eerste gebruiker van het project terecht.
4. `supabase/uitnodigingen.sql`: uitnodigingen, beheerders en de beheer-schakelaars.
5. `supabase/recepten-rechten.sql`: wie recepten mag bewerken en verwijderen (na `uitnodigingen.sql`).

Publiceer daarna de Edge Function: `supabase functions deploy accept-invite --no-verify-jwt`, of laat Claude dat doen.

Al deze bestanden mag je later opnieuw draaien; je vinkjes, leden en gastenaantallen blijven staan.
`supabase/kerstdiner-seed.sql` wordt gemaakt met `node tools/kerstdiner-naar-sql.mjs` uit de oude, statische versie in `archief/kerstdiner-origineel.html`.

Hoe het in de database zit:
- `ingredients`: producten die je koopt, met winkelafdeling en verpakking (fles, bol, potje).
- `recipes`: recepten, met stappen, keukenspullen en aanpassingen voor vegetarische en zwangere gasten. Bij recepten uit het kerstdiner zijn de ingrediëntregels (`ingredients`) een leesbare kopie voor 4 personen. De bron is `recipe_ingredients`, en dat zie je aan `ingredients_source = 'structured'`.
- `recipe_ingredients`: per recept de hoeveelheid **per persoon** en voor wie (iedereen, vleeseters, vegetariërs, ...).
- `recipe_plan`: wanneer je wat doet (D-5 tot en met het diner).
- `events`, `event_courses`, `course_recipes`: de projecten, de gangen met wijn, en welke recepten bij welke gang horen.
- `project_members`: wie lid is van welk project.
- `beheerders` en `app_instellingen`: wie beheerder is, en of iedereen mag uitnodigen.
- `invitations`: uitnodigingen, met geheime token, verloopdatum, eventueel de inlognaam (als e-mailadres), een naam (voor wie) en een project.
- `event_checks`: de vinkjes van een project.
- `project_labels`, `project_guests`, `project_guest_labels`: de gastenlijst van een project, de labels die je zelf instelt (met `role` veg, preg of drinks als het label meetelt voor de recepten), en welke gast welke labels heeft. Een trigger houdt de aantallen in `events` gelijk met de lijst. `exempt` op een label betekent: betaalt niet mee aan de kosten.
- `project_expenses`: de kosten van een project, in centen, met de betaler (een gast) en eventueel het label waarover de uitgave verdeeld wordt (leeg = iedereen).
- `event_tasks`, `event_plan_moves`, `event_plan_days`: de planning van een project. Eigen taken (met `recipe_id` als de taak bij een gerecht hoort), recepttaken die naar een andere dag of plek zijn geschoven (de recepten veranderen niet), en toegevoegde lege dagen. Een dag is een code: `D-1` tot `D-60`, `D0-morning`, `D0-afternoon`, `D0-service`, `D+1` tot `D+30`.
- `groceries`: je persoonlijke boodschappenlijst (per gebruiker). `in_stock` betekent: afgestreept omdat het in je voorraadkast staat. `category` is de winkelafdeling (zie `afdelingen.sql`).
- `menus`: je menu's (per gebruiker), met een naam.
- `menu_items`: per menu welk recept, voor hoeveel personen, volgorde en of het klaar is.
- `recipe_reviews`: reviews van recepten (iedereen leest, je schrijft alleen je eigen): sterren voor lekker en moeilijk, opmerkingen en het pad naar de foto in de opslagmap `review-fotos`.
- `pantry`: je voorraadkast (per gebruiker), met naam, hoeveelheid en eenheid. Een lege hoeveelheid betekent genoeg.

## Recepten laten toevoegen door Claude

`tools/kookboek.py` is één los bestand. Het werkt ook op een computer zonder deze repo, met Python 3.6 of nieuwer.

**Op een andere computer, één keer:**

1. Download het script:
   ```
   curl -O https://raw.githubusercontent.com/MaTimmermans/zatteschoep-kookboek/main/tools/kookboek.py
   ```
2. Log in. Dit doe je zelf in een terminal, zodat je wachtwoord niet in een chat met Claude komt:
   ```
   python kookboek.py instellen
   ```
   Je inloggegevens komen in `.zatteschoep-kookboek` in je gebruikersmap. Met `python kookboek.py uitloggen` wis je ze weer.
   Gebruikt iemand anders die computer? Geef diegene dan een eigen account via een uitnodiging.

**Daarna vraag je Claude bijvoorbeeld:**
"Zoek een recept voor een snelle Thaise curry voor 2. Lees eerst `python kookboek.py formaat` en zet het recept dan met dat script in mijn ZatteSchoep Kookboek."

Claude maakt dan een recept-JSON en voert `python kookboek.py recept recept.json` uit (of `recept -` om de JSON direct door te geven). Bestaat er al een recept met dezelfde titel, dan slaat het script het over, tenzij je `--vervang` meegeeft. `--vervang` past het bestaande recept aan, zodat het op je menu's en bij de reviews blijft staan. Recepten uit een draaiboek, zoals het kerstdiner, vervangt het nooit.

In de bereiding gebruikt Claude verwijzingen als `{½ tomaten}` in plaats van "de helft van de tomaten" (zie [Hoeveelheden in de bereiding](#hoeveelheden-in-de-bereiding); `formaat` legt het ook uit). Het script controleert die vóór het opslaan: past een verwijzing bij geen enkel ingrediënt, dan slaat het niets op en zegt het welke. Met `controleer` zie je de bereiding zoals de app hem toont, zonder iets op te slaan en zonder in te loggen:

```
python kookboek.py controleer recept.json
```

Een bestaand recept omzetten naar verwijzingen: vraag Claude het recept op te halen, de stappen te herschrijven en het met `--vervang` terug te zetten.

Andere opdrachten:

```
python kookboek.py recepten
python kookboek.py boodschap "1 liter melk" "6 eieren"
python kookboek.py lijst
```

In deze repo kan het ook met `python tools/kookboek.py ...`. Dan gebruikt het script ook een ingevulde `.env` (zie stap 2).
