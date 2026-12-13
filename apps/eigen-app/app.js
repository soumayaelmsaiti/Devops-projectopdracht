// er voor zorgen dat elke dag alles van de vorige verwijderd wordt
function vandaagSleutel() {
  const nu = new Date();
  const p = (n) => String(n).padStart(2, "0");
  return `dagplanning_${nu.getFullYear()}-${p(nu.getMonth() + 1)}-${p(nu.getDate())}`;
}
const STORAGE_KEY = vandaagSleutel();

// Planning van vorige dagen opruimen
try {
  for (const sleutel of Object.keys(localStorage)) {
    if (sleutel.startsWith("dagplanning_") && sleutel !== STORAGE_KEY) {
      localStorage.removeItem(sleutel);
    }
  }
} catch {
  // localStorage niet beschikbaar: negeren
}

const START_UUR = 4; // 04:00
const EIND_UUR = 24; // 24:00 (einde van de dag)
const UUR_HOOGTE = 64; // px per uur (moet overeenkomen met --uur-hoogte in style.css)

const form = document.getElementById("blok-form");
const startInput = document.getElementById("start-input");
const eindeInput = document.getElementById("einde-input");
const titelInput = document.getElementById("titel-input");
const prioriteitSelect = document.getElementById("prioriteit-select");
const foutMeldingEl = document.getElementById("fout-melding");
const schemaEl = document.getElementById("dagschema");
const tellerEl = document.getElementById("teller-label");
const datumEl = document.getElementById("datum-label");
const wisKlaarBtn = document.getElementById("wis-klaar-btn");
const filterBtns = document.querySelectorAll(".filter-btn");

let actiefFilter = "alle";
let blokken = laadBlokken();

function zetDatum() {
  const nu = new Date();
  datumEl.textContent = nu.toLocaleDateString("nl-BE", {
    weekday: "long",
    day: "numeric",
    month: "long",
    year: "numeric",
  });
}

function tijdNaarMinuten(tijdStr) {
  const [uren, minuten] = tijdStr.split(":").map(Number);
  return uren * 60 + minuten;
}

function laadBlokken() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    return raw ? JSON.parse(raw) : [];
  } catch {
    return [];
  }
}

function bewaarBlokken() {
  localStorage.setItem(STORAGE_KEY, JSON.stringify(blokken));
}

function berekenKolommen(items) {
  const dagStartMin = START_UUR * 60;
  const dagEindMin = EIND_UUR * 60;

  const metTijden = items
    .map((blok) => {
      const startMin = Math.max(tijdNaarMinuten(blok.start), dagStartMin);
      const eindeMin = Math.max(
        Math.min(tijdNaarMinuten(blok.einde), dagEindMin),
        startMin + 20,
      );
      return { blok, startMin, eindeMin };
    })
    .sort((a, b) => a.startMin - b.startMin || a.eindeMin - b.eindeMin);

  const groepen = [];
  let huidigeGroep = [];
  let groepEinde = -1;

  for (const item of metTijden) {
    if (huidigeGroep.length === 0 || item.startMin < groepEinde) {
      huidigeGroep.push(item);
      groepEinde = Math.max(groepEinde, item.eindeMin);
    } else {
      groepen.push(huidigeGroep);
      huidigeGroep = [item];
      groepEinde = item.eindeMin;
    }
  }
  if (huidigeGroep.length > 0) {
    groepen.push(huidigeGroep);
  }

  const layout = [];
  for (const groep of groepen) {
    const kolomEindTijden = [];
    const geplaatst = [];

    for (const item of groep) {
      let kolomIndex = kolomEindTijden.findIndex(
        (eind) => eind <= item.startMin,
      );
      if (kolomIndex === -1) {
        kolomIndex = kolomEindTijden.length;
        kolomEindTijden.push(item.eindeMin);
      } else {
        kolomEindTijden[kolomIndex] = item.eindeMin;
      }
      geplaatst.push({ ...item, kolomIndex });
    }

    const totaalKolommen = kolomEindTijden.length;
    for (const item of geplaatst) {
      layout.push({ ...item, totaalKolommen });
    }
  }

  return layout;
}

function bouwUurRaster() {
  schemaEl.innerHTML = "";

  for (let uur = START_UUR; uur < EIND_UUR; uur++) {
    const rij = document.createElement("div");
    rij.className = "uur-rij";

    const label = document.createElement("div");
    label.className = "uur-label";
    label.textContent = `${String(uur).padStart(2, "0")}:00`;

    const cel = document.createElement("div");
    cel.className = "uur-cel";
    cel.dataset.uur = String(uur);
    cel.style.cursor = "pointer";
    cel.title = `Klik om een blok vanaf ${String(uur).padStart(2, "0")}:00 in te vullen`;

    cel.addEventListener("click", () => {
      const beginStr = `${String(uur).padStart(2, "0")}:00`;
      const eindUur = uur + 1;
      const eindStr =
        eindUur === 24 ? "23:59" : `${String(eindUur).padStart(2, "0")}:00`;
      startInput.value = beginStr;
      eindeInput.value = eindStr;
      titelInput.focus();
    });

    rij.append(label, cel);
    schemaEl.appendChild(rij);
  }

  const laag = document.createElement("div");
  laag.className = "blokken-laag";
  laag.id = "blokken-laag";
  schemaEl.appendChild(laag);
}

function renderBlokken() {
  bouwUurRaster();
  const laag = document.getElementById("blokken-laag");

  const gefilterd = blokken.filter((b) => {
    if (actiefFilter === "open") return !b.klaar;
    if (actiefFilter === "klaar") return b.klaar;
    return true;
  });

  const openAantal = blokken.filter((b) => !b.klaar).length;
  tellerEl.textContent = `${openAantal} open / ${blokken.length} blokken`;

  const dagStartMin = START_UUR * 60;
  const layoutItems = berekenKolommen(gefilterd);

  for (const {
    blok,
    startMin,
    eindeMin,
    kolomIndex,
    totaalKolommen,
  } of layoutItems) {
    const prio = blok.prioriteit || "normaal";
    const duurMin = Math.max(eindeMin - startMin, 20);

    const topPx = ((startMin - dagStartMin) / 60) * UUR_HOOGTE;
    const hoogtePx = Math.max((duurMin / 60) * UUR_HOOGTE - 2, 26);

    const breedtePct = 100 / totaalKolommen;
    const linksPct = kolomIndex * breedtePct;

    const el = document.createElement("div");
    el.className = `tijd-blok prio-${prio} ${blok.klaar ? "klaar" : ""}`;
    el.style.top = `${topPx}px`;
    el.style.height = `${hoogtePx}px`;
    el.style.left = `calc(${linksPct}% + 4px)`;
    el.style.width = `calc(${breedtePct}% - 8px)`;

    const info = document.createElement("div");
    info.className = "blok-info";

    const meta = document.createElement("div");
    meta.className = "blok-meta";

    const tijdSpan = document.createElement("span");
    tijdSpan.textContent = `${blok.start} – ${blok.einde}`;

    const prioTag = document.createElement("span");
    prioTag.className = "blok-prio-tag";
    prioTag.textContent = prio;

    meta.append(tijdSpan, prioTag);

    const titelSpan = document.createElement("span");
    titelSpan.className = "blok-titel";
    titelSpan.textContent = blok.titel;
    titelSpan.title = `${blok.start} – ${blok.einde} (${prio}): ${blok.titel}`;

    info.append(meta, titelSpan);

    const acties = document.createElement("div");
    acties.className = "blok-acties";

    const checkbox = document.createElement("input");
    checkbox.type = "checkbox";
    checkbox.checked = blok.klaar;
    checkbox.title = "Markeer als afgerond";
    checkbox.addEventListener("change", () => {
      blok.klaar = checkbox.checked;
      bewaarBlokken();
      renderBlokken();
    });

    const verwijderBtn = document.createElement("button");
    verwijderBtn.type = "button";
    verwijderBtn.className = "verwijder-btn";
    verwijderBtn.textContent = "Verwijder";
    verwijderBtn.addEventListener("click", () => {
      blokken = blokken.filter((b) => b.id !== blok.id);
      bewaarBlokken();
      renderBlokken();
    });

    acties.append(checkbox, verwijderBtn);
    el.append(info, acties);
    laag.appendChild(el);
  }
}

form.addEventListener("submit", (e) => {
  e.preventDefault();
  foutMeldingEl.textContent = "";

  const start = startInput.value;
  const einde = eindeInput.value;
  const titel = titelInput.value.trim();
  const prioriteit = prioriteitSelect.value;

  if (!start || !einde || !titel) return;

  const startMin = tijdNaarMinuten(start);
  const eindeMin = tijdNaarMinuten(einde);

  if (eindeMin <= startMin) {
    foutMeldingEl.textContent = "De eindtijd moet later zijn dan de begintijd.";
    return;
  }

  if (startMin < START_UUR * 60 || eindeMin > EIND_UUR * 60) {
    foutMeldingEl.textContent = "Kies een begintijd vanaf 04:00.";
    return;
  }

  blokken.push({
    id: crypto.randomUUID ? crypto.randomUUID() : String(Date.now()),
    start,
    einde,
    titel,
    prioriteit,
    klaar: false,
  });

  bewaarBlokken();
  titelInput.value = "";
  titelInput.focus();
  renderBlokken();
});

wisKlaarBtn.addEventListener("click", () => {
  blokken = blokken.filter((b) => !b.klaar);
  bewaarBlokken();
  renderBlokken();
});

for (const btn of filterBtns) {
  btn.addEventListener("click", () => {
    actiefFilter = btn.dataset.filter;
    for (const b of filterBtns) b.classList.remove("active");
    btn.classList.add("active");
    renderBlokken();
  });
}

zetDatum();
renderBlokken();
