// Voorraadkast: regels als "500 g spaghetti" lezen en een boodschappenlijst verrekenen met wat je in huis hebt.
// Ook: hoeveelheden in de bereiding invullen ("{½ tomaten}", zie stepParts onderaan).
// Gebruikt door index.html (eigen lijst, de tab Voorraadkast, recepten en menu) en project.html (boodschappen en recepten van een project).
// Eenheden zijn dezelfde codes als in de database (parse_ingredient_line): g, ml, pc, clove, bunch, el, tl, blik, ...
(function(root){
  const UNIT_WORDS = {
    g:["g",1], gr:["g",1], gram:["g",1], kg:["g",1000], kilo:["g",1000], ons:["g",100],
    ml:["ml",1], cl:["ml",10], dl:["ml",100], l:["ml",1000], liter:["ml",1000],
    el:["el",1], eetlepel:["el",1], eetlepels:["el",1], tl:["tl",1], theelepel:["tl",1], theelepels:["tl",1],
    teen:["clove",1], teentje:["clove",1], teentjes:["clove",1], tenen:["clove",1],
    bos:["bunch",1], bosje:["bunch",1], bossen:["bunch",1], bosjes:["bunch",1],
    blad:["leaf",1], blaadje:["leaf",1], blaadjes:["leaf",1], knol:["bulb",1], knollen:["bulb",1],
    stuk:["pc",1], stuks:["pc",1], st:["pc",1],
    blik:["blik",1], blikken:["blik",1], blikje:["blik",1], blikjes:["blik",1],
    zak:["zak",1], zakken:["zak",1], zakje:["zakje",1], zakjes:["zakje",1],
    pak:["pak",1], pakken:["pak",1], pakje:["pak",1], pakjes:["pak",1],
    pot:["pot",1], potten:["pot",1], potje:["potje",1], potjes:["potje",1],
    plak:["plak",1], plakken:["plak",1], plakje:["plak",1], plakjes:["plak",1],
    takje:["takje",1], takjes:["takje",1], snuf:["snuf",1], snufje:["snuf",1],
    scheut:["scheut",1], scheutje:["scheut",1], handje:["handje",1], handvol:["handje",1],
    fles:["fles",1], flessen:["fles",1], flesje:["fles",1], flesjes:["fles",1]
  };
  const UNIT_NAMES = {pc:["",""], bunch:["bos","bossen"], clove:["teen","tenen"], leaf:["blad","blaadjes"], bulb:["knol","knollen"],
    el:["el","el"], tl:["tl","tl"], blik:["blik","blikken"], zak:["zak","zakken"], zakje:["zakje","zakjes"], pak:["pak","pakken"],
    pot:["pot","potten"], potje:["potje","potjes"], plak:["plak","plakken"], takje:["takje","takjes"], snuf:["snuf","snufjes"],
    scheut:["scheut","scheutjes"], handje:["handje","handjes"], fles:["fles","flessen"]};
  const FRAC = {"½":0.5, "¼":0.25, "¾":0.75};
  const NUM = "(\\d+\\s?[½¼¾]|\\d+[.,]\\d+|\\d+\\s?\\/\\s?\\d+|\\d+|½|¼|¾)";

  function num(raw){
    raw = raw.replace(/\s/g, "");
    const fr = /^(\d+)([½¼¾])$/.exec(raw);
    if (fr) return +fr[1] + FRAC[fr[2]];
    if (FRAC[raw] != null) return FRAC[raw];
    if (raw.includes("/")){ const [a,b] = raw.split("/"); return +b ? a / b : NaN; }
    return +raw.replace(",", ".");
  }
  function unitOf(rest){
    const word = rest.split(" ")[0].toLowerCase().replace(/\.$/, "");
    const u = UNIT_WORDS[word];
    return u ? { unit: u[0], f: u[1], rest: rest.slice(rest.split(" ")[0].length).trim() } : { unit: "pc", f: 1, rest };
  }
  const cap = s => s ? s[0].toUpperCase() + s.slice(1) : s;

  // "500 g spaghetti", "spaghetti 500 g", "2 teentjes knoflook", "Zout (naar smaak)", "Ui, gesnipperd" -> {qty, unit, name}
  // Zonder getal is qty null: dan geldt het als "genoeg" (in de voorraad) of "naar smaak" (op een lijst).
  function parse(line){
    let s = String(line || "").replace(/\([^)]*\)/g, " ").replace(/\s+/g, " ").trim();
    let qty = null, unit = "", name = s;
    let m = new RegExp("^" + NUM + "\\s*(.*)$").exec(s);
    if (m){
      const n = num(m[1]);
      if (isFinite(n) && n >= 0){ const u = unitOf(m[2]); qty = n * u.f; unit = u.unit; name = u.rest; }
    } else if ((m = new RegExp("^(.*\\D)\\s+" + NUM + "\\s*([a-zA-Z]*)\\.?$").exec(s))){
      // Hoeveelheid achteraan: "bloem 1 kg", "eieren 6"
      const n = num(m[2]), u = m[3] ? UNIT_WORDS[m[3].toLowerCase()] : ["pc", 1];
      if (isFinite(n) && n >= 0 && u){ qty = n * u[1]; unit = u[0]; name = m[1]; }
    }
    name = name.replace(/^(van|aan)\s+/i, "").split(",")[0].trim();
    return { qty, unit: qty == null ? "" : unit, name: cap(name) };
  }

  const trimNum = v => String(+(+v).toFixed(2)).replace(".", ",");
  // Hoeveelheid zoals je hem in je kast hebt (niet afgerond): "1,5 kg", "3 blikken", "6"
  function fmtAmount(qty, unit){
    if (qty == null) return "";
    if (unit === "g" || unit === "ml") return qty >= 1000 ? trimNum(qty / 1000) + (unit === "g" ? " kg" : " L") : trimNum(qty) + " " + unit;
    const names = UNIT_NAMES[unit] || [unit, unit];
    return trimNum(qty) + (names[0] ? " " + (qty === 1 ? names[0] : names[1]) : "");
  }
  const lineOf = p => (p.qty == null ? "" : fmtAmount(p.qty, p.unit) + " ") + p.name;

  // Omrekenen naar een basis om te vergelijken: eetlepels en theelepels tellen als milliliter.
  function base(qty, unit){
    if (unit === "el") return ["ml", qty * 15];
    if (unit === "tl") return ["ml", qty * 5];
    return [unit || "pc", qty];
  }

  // ---------- namen vergelijken ----------
  const SPECIAL = { eieren:"ei", eitje:"ei", eitjes:"ei" };
  function words(name){
    return String(name || "").replace(/\([^)]*\)/g, " ").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
      .replace(/[^a-z0-9]+/g, " ").trim().split(" ").filter(Boolean);
  }
  const squash = w => w.replace(/([aeou])\1/g, "$1").replace(/([^aeiou])\1$/, "$1");
  // Enkelvoud, meervoud en verkleinwoord van een woord: "tomaten" ~ "tomaat", "uien" ~ "ui", "kippen" ~ "kip".
  function forms(w){
    if (SPECIAL[w]) w = SPECIAL[w];
    const out = new Set([w]);
    if (w.length >= 4 && w.endsWith("en")) out.add(w.slice(0, -2));
    if (w.length >= 4 && w.endsWith("s")) out.add(w.slice(0, -1));
    if (w.length >= 5 && w.endsWith("jes")) out.add(w.slice(0, -3));
    if (w.length >= 4 && w.endsWith("je")) out.add(w.slice(0, -2));
    for (const x of [...out]){ out.add(squash(x)); if (x.endsWith("t") && w.endsWith("tje")) out.add(x.slice(0, -1)); }
    return out;
  }
  const wordMatch = (a, b) => { const fb = forms(b); for (const x of forms(a)) if (fb.has(x)) return true; return false; };
  // 2 = zelfde naam, 1 = alle woorden uit de voorraad staan in de boodschap ("kaas" bij "geraspte kaas"), 0 = anders.
  function matchScore(pantryName, needName){
    const p = words(pantryName), n = words(needName);
    if (!p.length || !n.length) return 0;
    const all = p.every(a => n.some(b => wordMatch(a, b)));
    if (!all) return 0;
    return p.length === n.length && n.every(b => p.some(a => wordMatch(a, b))) ? 2 : 1;
  }

  // ---------- zoeken op ingrediënt ----------
  // Ruimer dan matchScore, voor het filteren van recepten: ook samenstellingen tellen mee.
  // "kip" vindt "kippendijen" (begin van het woord), "tomaat" vindt "trostomaten" en "olie" vindt "olijfolie" (vanaf 4 letters overal in het woord).
  function wordHit(tw, nw){
    if (wordMatch(tw, nw)) return true;
    for (const f of forms(tw)){
      if (f.length >= 4 && nw.includes(f)) return true;
      if (f.length === 3 && nw.startsWith(f)) return true;
    }
    return false;
  }
  // Geeft de eerste ingrediëntnaam uit names die bij de zoekterm past, of null.
  function findIngredient(term, names){
    const t = words(term); if (!t.length) return null;
    for (const name of names){
      const n = words(name);
      if (t.every(tw => n.some(nw => wordHit(tw, nw)))) return name;
    }
    return null;
  }

  // ---------- verrekenen ----------
  // needs : [{id, name, qty, unit}] in volgorde van de lijst (qty null = naar smaak)
  // pantry: [{name, qty, unit}] (qty null = genoeg)
  // Geeft per boodschap {need, status, have} met status:
  //   "enough"  genoeg in huis: afstrepen
  //   "partial" wel iets, maar te weinig (have = hoeveel er nog over is)
  //   "unsure"  wel in huis, maar in een andere eenheid (bijv. 1 pak tegenover 500 g): zelf kijken
  //   "none"    niet in de voorraadkast
  // Een voorraad wordt binnen één lijst maar één keer gebruikt: twee recepten met elk 300 g spaghetti passen niet samen in 500 g.
  function settle(needs, pantry){
    const stock = pantry.map(p => ({ p, left: p.qty == null ? null : base(p.qty, p.unit) }));
    return needs.map(need => {
      let best = 0;
      const hits = stock.filter(s => { const sc = matchScore(s.p.name, need.name); if (sc > best) best = sc; s._sc = sc; return sc > 0; })
                        .filter(s => s._sc === best);
      if (!hits.length) return { need, status: "none" };
      if (need.qty == null || hits.some(s => s.left == null)) return { need, status: "enough", from: hits[0].p };
      const [fam, amount] = base(need.qty, need.unit);
      const same = hits.filter(s => s.left[0] === fam);
      if (!same.length) return { need, status: "unsure", from: hits[0].p, have: lineOf(hits[0].p) };
      const total = same.reduce((t, s) => t + s.left[1], 0);
      if (total + 1e-9 >= amount){
        let rest = amount;
        for (const s of same){ const take = Math.min(rest, s.left[1]); s.left = [fam, s.left[1] - take]; rest -= take; }
        return { need, status: "enough", from: same[0].p };
      }
      const famUnit = fam === "ml" && same.every(s => s.p.unit === "el" || s.p.unit === "tl") ? same[0].p.unit : fam;
      const haveQty = famUnit === "el" ? total / 15 : famUnit === "tl" ? total / 5 : total;
      return { need, status: "partial", from: same[0].p, have: haveQty > 0 ? fmtAmount(haveQty, famUnit) : "niets meer (al gebruikt voor iets anders op deze lijst)" };
    });
  }

  // ---------- hoeveelheden in de bereiding ----------
  // In een stap verwijst "{tomaten}" naar de ingrediëntregel met tomaten en "{½ tomaten}" naar de helft ervan.
  // De app zet er de hoeveelheid voor het gekozen aantal personen voor: "Voeg {½ tomaten} toe" -> "Voeg 500 g tomaten toe".
  // Twee regels met hetzelfde ingrediënt? Kies er een met de toelichting: "{olijfolie, voor de saus}" (getoond als "olijfolie").
  // Deel: ½ ¼ ¾ ⅓ ⅔ ⅛, 1/3, 0,5 of een heel getal gevolgd door een spatie ("{2 eieren}" is twee keer de regel).
  const STEP_FRAC = {"½":0.5, "¼":0.25, "¾":0.75, "⅓":1/3, "⅔":2/3, "⅛":0.125};
  const STEP_REF = /\{([^{}\n]+)\}/g;
  // "Voeg {½ tomaten} toe" -> ["Voeg ", {ref:"tomaten", name:"tomaten", frac:0.5}, " toe"]
  function stepParts(step){
    const s = String(step || ""), out = [];
    let last = 0, m;
    STEP_REF.lastIndex = 0;
    while ((m = STEP_REF.exec(s))){
      if (m.index > last) out.push(s.slice(last, m.index));
      const inner = m[1].trim();
      const f = /^(\d+\s?\/\s?\d+|\d+[.,]\d+|\d+(?=\s)|[½¼¾⅓⅔⅛])\s*(\S.*)$/.exec(inner);
      let frac = 1, ref = inner;
      if (f){
        const raw = f[1].replace(/\s/g, "");
        frac = STEP_FRAC[raw] != null ? STEP_FRAC[raw] : raw.includes("/") ? raw.split("/")[0] / raw.split("/")[1] : +raw.replace(",", ".");
        ref = f[2];
      }
      out.push({ ref, name: ref.split(",")[0].trim(), frac: isFinite(frac) && frac > 0 ? frac : 1 });
      last = STEP_REF.lastIndex;
    }
    if (last < s.length) out.push(s.slice(last));
    return out;
  }
  // Welke ingrediëntregel bedoelt de verwijzing? cands: [{name, label}], label = de hele regel of de toelichting.
  // Eerst dezelfde naam ("tomaat" = "Tomaten"), dan alle woorden in de regel ("olijfolie, voor de saus"),
  // dan een deel van een woord ("kip" = "Kippendijen"). Bij gelijke stand de eerste regel. -1 = niet gevonden.
  function findRef(ref, cands){
    let best = -1, score = 0;
    (cands || []).forEach((c, i) => {
      const s = matchScore(ref, c.name) === 2 ? 3 : matchScore(ref, c.label || c.name) ? 2 : findIngredient(ref, [c.name]) ? 1 : 0;
      if (s > score){ score = s; best = i; }
    });
    return best;
  }
  // Enkelvoud of meervoud bij stuks: "1 maïskolf", "2 maïskolven", "½ ui", "3 uien". Alleen het woord dat telt verandert:
  // bij enkelvoud het laatste woord in het meervoud ("1 sneetje brood"), bij meervoud het laatste woord ("2 rode uien").
  const VOWEL = /[aeiouyáéíóúäëïöüàèñ]/;
  function looksPlural(w){
    if (/'s$|jes$|eren$/.test(w)) return true;
    if (/en$/.test(w) && w.length >= 4) return !/[aeou]en$/.test(w) || /ien$/.test(w);   // "tomaten", "uien"; niet "citroen", "teen"
    return /s$/.test(w) && w.length >= 4 && !/[aiousj]s$/.test(w);                      // "courgettes", "pepers"; niet "ananas", "radijs"
  }
  function singular(w){
    if (/^eieren$/.test(w)) return "ei";
    if (/'s$/.test(w)) return w.slice(0, -2);
    if (/jes$/.test(w)) return w.slice(0, -1);
    if (/ien$/.test(w)) return w.slice(0, -2);
    if (/en$/.test(w)){
      let s = w.slice(0, -2);
      if (/([bdfgklmnprst])\1$/.test(s)) return s.slice(0, -1);                       // kippen -> kip
      s = s.replace(/v$/, "f").replace(/z$/, "s");                                       // maïskolven -> maïskolf
      const m = /(^|[^aeiouy])([aou])([^aeiouy])$/.exec(s);                             // tomaten -> tomaat
      return m ? s.slice(0, -1) + m[2] + m[3] : s;
    }
    return w.slice(0, -1);                                                               // courgettes -> courgette
  }
  function plural(w){
    if (w === "ei") return "eieren";
    if (/(ui|ei)$/.test(w)) return w + "en";                                             // uien, preien
    if (/(filet|steak)$/.test(w)) return w + "s";                                        // kipfilets
    if (/forel$/.test(w)) return w + "len";                                              // forellen
    if (/[aiouyáéíóúñ]$/.test(w)) return w + "'s";                                       // paprika's, avocado's
    if (/(e|el|em|je)$/.test(w) || /[^e]er$/.test(w)) return w + "s";                   // courgettes, appels, pepers (peer -> peren)
    if (/([aeiou])\1([^aeiouy])$/.test(w)) return w.slice(0, -2) + w.slice(-1).replace(/f$/, "v").replace(/s$/, "z") + "en";   // tomaat -> tomaten
    if (/(^|[^aeiouy])[aeiou]([bdfgklmnprst])$/.test(w)) return w + w.slice(-1) + "en"; // kip -> kippen, sjalot -> sjalotten
    return w.replace(/f$/, "v").replace(/s$/, "z") + "en";                                // maïskolf -> maïskolven, citroen -> citroenen
  }
  const UNCOUNTED = new Set(["witlof", "spinazie", "sla", "rucola", "prei"]);   // "4 witlof", niet "4 witloffen"
  function countForm(name, r){
    const ws = name.split(" "), one = r <= 1;
    if (UNCOUNTED.has(ws[ws.length - 1].toLowerCase())) return name;
    if (one){
      for (let i = ws.length - 1; i >= 0; i--) if (looksPlural(ws[i].toLowerCase())){ ws[i] = singular(ws[i]); break; }
    } else if (!ws.some(w => looksPlural(w.toLowerCase()))){   // "2 sneetjes brood" blijft zo
      const i = ws.length - 1, w = ws[i];
      if (VOWEL.test(w)) ws[i] = plural(w);
    }
    return ws.join(" ");
  }
  // Hoeveelheid in een stap: afgerond op het dichtstbijzijnde nette getal (een kwart onder 1, een half tot 10, daarboven heel).
  // name (optioneel): de naam erachter; bij stuks in enkelvoud of meervoud ("1 maïskolf", "2 maïskolven").
  function fmtStep(q, unit, name){
    if (unit === "el" && q < 0.9){ q *= 3; unit = "tl"; }   // ⅓ el = 1 tl
    const after = name ? " " + name : "";
    if (unit === "g" || unit === "ml"){
      if (q >= 1000) return trimNum(Math.round(q / 50) * 50 / 1000) + (unit === "g" ? " kg" : " L") + after;
      return (q < 10 ? Math.max(1, Math.round(q)) : q < 100 ? Math.round(q / 5) * 5 : Math.round(q / 10) * 10) + " " + unit + after;
    }
    const r = q < 1 ? Math.max(0.25, Math.round(q * 4) / 4) : q < 10 ? Math.round(q * 2) / 2 : Math.round(q), whole = Math.floor(r), part = r - whole;
    const p = part === 0.25 ? "¼" : part === 0.5 ? "½" : part === 0.75 ? "¾" : "";
    const names = UNIT_NAMES[unit] || [unit, unit];
    return (whole || !p ? String(whole) : "") + p + (names[0] ? " " + (r <= 1 ? names[0] : names[1]) + after : name ? " " + countForm(name, r) : "");
  }
  // Een stap met ingevulde hoeveelheden. cands: [{name, label, qty, unit}], qty al omgerekend (null = naar smaak).
  // Regels met dezelfde naam, eenheid en toelichting tellen samen.
  // Geeft tekststukken en {text, amount} (een hoeveelheid om op te laten vallen) of {text, missing} (geen regel gevonden).
  function stepAmounts(step, cands){
    return stepParts(step).map(p => {
      if (typeof p === "string") return p;
      const i = findRef(p.ref, cands);
      if (i < 0) return { text: p.name, missing: true };
      // Staat hetzelfde ingrediënt er vaker in (bij een draaiboek: voor iedereen en extra voor vegetarische gasten), tel dan op.
      const c = cands[i], same = x => x.name.toLowerCase() === c.name.toLowerCase() && x.unit === c.unit && (x.label || "") === (c.label || "");
      const qty = cands.filter(same).reduce((t, x) => t + (x.qty > 0 ? x.qty : 0), 0);
      if (!(qty > 0)) return { text: p.name };
      return { text: fmtStep(qty * p.frac, c.unit, p.name), amount: true };
    });
  }
  // De verwijzingen in de stappen die bij geen enkele ingrediëntregel passen, bijv. om te waarschuwen bij het opslaan.
  function missingRefs(steps, lines){
    const cands = (lines || []).map(line => ({ name: parse(line).name, label: line }));
    const out = [];
    for (const step of steps || []) for (const p of stepParts(step))
      if (typeof p !== "string" && findRef(p.ref, cands) < 0) out.push("{" + p.ref + "}");
    return out;
  }

  root.Voorraad = { parse, fmtAmount, lineOf, matchScore, settle, words, findIngredient, stepParts, findRef, fmtStep, countForm, stepAmounts, missingRefs };
  if (typeof module !== "undefined") module.exports = root.Voorraad;
})(typeof window !== "undefined" ? window : globalThis);
