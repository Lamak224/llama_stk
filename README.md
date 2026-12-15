# llama_stk

> Kompletní RP systém technických kontrol (STK) pro FiveM
> **ESX + ox_lib + ox_target + ox_inventory + oxmysql**

Script přidává do hry celý koloběh STK: mechanik prohlédne vozidlo, vystaví protokol, hráč ho na úřadě nebo v samoobslužném kiosku vymění za kartu STK. Policie umí STK lustrovat a odebrat, blackmarket zase vyrábí padělané karty.

---

## ✨ Funkce

- 🔧 **Prohlídka u mechanika** — zahájení přes ox_target, 4 kontrolní body (motor, brzdy a kola, emise, skla a karoserie), diagnostika vozidla (motor a karoserie) a vyplnění protokolu
- 🏢 **Úřad STK** — NPC úředník, výměna protokolu za kartu, vystavení duplikátu, přehled vlastních vozidel a archív prohlídek
- 🖥️ **E-Kiosek** — samoobslužná varianta úřadu s příplatkem
- 🚔 **Policie** — lustrace SPZ, archív prohlídek a odebrání technické způsobilosti (STK)
- 🕶️ **Blackmarket** — výroba padělané karty STK za špinavé peníze
- 🪪 **NUI karta osvědčení** — hezké okno s razítkem `PLATNÉ` / `PODMÍNĚNÉ` / `PROŠLÉ` / `ZABAVENO` a možností ukázat kartu hráči poblíž
- ⏰ **Upozornění při nástupu do auta** — chybějící, propadlá, zabavená nebo brzy vypršící STK (do 24 hodin)
- 📝 **Discord webhooky** — logy pro vystavení, zamítnutí, úřad, zabavení i blackmarket
- 🔌 **Exporty a statebag** — `GetVehicleSTK` pro ostatní scripty (MDT, ANPR, lakovny…)

---

## 📦 Požadavky

| Resource | Účel |
|---|---|
| `es_extended` | ESX framework |
| `ox_lib` | UI, callbacky, notifikace |
| `ox_target` | interakce s vozidly, NPC a kioskem |
| `ox_inventory` | protokoly a karty STK |
| `oxmysql` | databáze |
| `esxlogs90bad830` | anticheat (zůstává zapojený v `fxmanifest.lua`) |

---

## 🚀 Instalace

1. Naklonuj nebo stáhni resource do složky `resources/`.
2. Spusť SQL soubor **[`sql/lama_stk.sql`](sql/lama_stk.sql)** — vytvoří tabulky `lama_stk_active` a `lama_stk_history`.
3. Přidej předměty do `ox_inventory/data/items.lua`:

```lua
['stk_protocol'] = {
    label = 'Protokol STK',
    weight = 100,
    image = 'stk_protocol.png',
    consume = 0,
    description = 'Protokol z technické prohlídky k vyzvednutí karty.'
},
['stk_card'] = {
    label = 'Osvědčení STK',
    weight = 50,
    image = 'stk_card.png',
    consume = 0,
    description = 'Platné osvědčení o technické kontrole.',
    client = {
        export = 'llama_stk.useSTKCard'
    }
},
['fake_stk_card'] = {
    label = 'Osvědčení STK',
    weight = 50,
    image = 'stk_card.png',
    consume = 0,
    description = 'Padělané osvědčení o technické kontrole.',
    client = {
        export = 'llama_stk.useSTKCard'
    }
}
```

4. V `server/webhooks.lua` vyplň `Webhooks.Default` (a případně jednotlivé kanály `Webhooks.Channels`).
5. V `config.lua` nastav joby, ceny a NPC.
6. Přidej resource do `server.cfg` a nastartuj.

```cfg
ensure llama_stk
```

---

## 🎮 Jak to funguje

### Mechanik

1. Přijdi k vozidlu a přes **ox_target** zvol **„Zahájit STK prohlídku“**.
2. Teprve poté se objeví 4 kontrolní body:
   - 🔧 motor
   - 🛞 brzdy a kola
   - 💨 emise / výfuk
   - 🚗 skla a karoserie
3. Po dokončení všech čtyř bodů se zpřístupní **„Vypsat protokol STK“**.
4. Zobrazí se diagnostika vozidla (stav motoru a karoserie) a formulář na protokol. Název auta se doplní sám podle vozidla.
5. Mechanikovi se do inventáře přidá **`stk_protocol`**, který předá zákazníkovi.

Cena prohlídky se strhne zákazníkovi poblíž (nebo mechanikovi), mechanik dostane svůj podíl a zbytek jde na firemní účet.

### Úřad a e-Kiosek

- Výměna protokolu za kartu STK (poplatek + příplatek na kiosku)
- Vystavení duplikátu karty k aktivní platné STK
- Přehled vlastních vozidel se stavem a archívem prohlídek

### Policie

- `/checkstk [SPZ]` nebo ox_target → **„Lustrace STK v registru“**
- Zobrazí stav STK, detail karty a celý archív prohlídek
- **„Zabavit technickou způsobilost (STK)“** — STK se označí jako `revoked`, karta hráče se zneplatní (nebo odebere, viz `Config.RemoveCardOnRevoke`)

### Blackmarket

- Padělaná karta za špinavé peníze
- V registru neexistuje — na policejní lustraci se projeví jako **NENALEZENO**

---

## ⚙️ Konfigurace (`config.lua`)

| Volba | Popis |
|---|---|
| `Config.AccentColor` | barva NUI karty |
| `Config.MechanicJobs` | joby a minimální grade mechaniků |
| `Config.MechanicSocieties` | firemní účty pro podíl z prohlídky |
| `Config.InspectionPrice` | cena prohlídky |
| `Config.MechanicCommissionPercent` | procento pro mechanika |
| `Config.ChargeClosestPlayer` | strhnout cenu nejbližšímu hráči |
| `Config.UseSkillCheck` | zapnout skillcheck u kontrol |
| `Config.StrictPlateCheck` | vyžadovat shodu zadané SPZ s vozidlem |
| `Config.RequireOwnedVehicle` | vyžadovat vozidlo v `owned_vehicles` |
| `Config.VehicleTypes` / `VehicleColors` | nabídka ve formuláři |
| `Config.ValidityOptions` | délky platnosti (3 / 14 / 30 dní) |
| `Config.OfficeFees` | poplatky úřadu a kiosku |
| `Config.OfficeNPCs` / `Config.Kiosks` | pozice NPC a kiosek |
| `Config.PoliceJobs` | joby policie |
| `Config.RemoveCardOnRevoke` | odebrat kartu při zabavení |
| `Config.Blackmarket` | model, pozice, cena, měna a povolené joby |
| `Config.ExpiryWarningHours` | okno pro varování před vypršením |
| `Config.Items` | názvy předmětů v ox_inventory |

---

## 🗄️ Databázové tabulky

- **`lama_stk_active`** — aktuální stav STK pro každou SPZ (serial, stav, platnost, mechanik, případné zabavení)
- **`lama_stk_history`** — kompletní archív všech prohlídek včetně diagnostiky a důvodu zabavení

---

## 🔌 Exporty

### Client

```lua
local stk = exports.llama_stk:GetVehicleSTK(plateOrEntity)
-- vrací { valid = true/false, status = 'missing'|'active'|'expired'|'revoked'|'pending_pickup', expiresAt = 1234567890 }
```

### Server

```lua
local stk = exports.llama_stk:GetVehicleSTK(plate)
```

Na entitě vozidla je navíc synchronizovaný statebag:

```lua
local stk = Entity(veh).state.lama_stk
```

---

## 🔔 Webhooky

Kategorie v `server/webhooks.lua`:

| Kategorie | Událost |
|---|---|
| `issued` | vystavení protokolu |
| `failed` | zamítnutá STK |
| `office` | vydání karty, duplikát |
| `revoked` | policejní zabavení |
| `blackmarket` | výroba padělané karty |

Když kanál není vyplněný, použije se `Webhooks.Default`.

---

## 📁 Struktura

```
llama_stk/
├── client/
│   ├── main.lua                # společné funkce, NUI karta, varování při nástupu
│   ├── mechanic.lua            # prohlídka a protokol
│   ├── office.lua              # úřad a e-kiosek
│   └── police_blackmarket.lua  # lustrace, zabavení, blackmarket
├── server/
│   ├── main.lua                # logika, callbacky, databáze
│   └── webhooks.lua            # Discord logy
├── html/                       # NUI osvědčení (HTML / CSS / JS)
├── sql/
│   └── lama_stk.sql            # tabulky
├── config.lua                  # konfigurace
└── fxmanifest.lua
```

---

## 👤 Autor

**Lama224** — [github.com/Lamak224](https://github.com/Lamak224)
