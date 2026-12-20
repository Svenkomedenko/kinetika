# Kinetika (radni naziv)

Izvorna VR fizikalna sandbox igra za **Meta Quest 3S** (i Quest 3): fizičko tijelo i ruke, predmeti s težinom, oružje s ručnim punjenjem, izbornik za stvaranje objekata i alati za gradnju.
Projekt je izrađen u **Godotu 4.8** (OpenXR, Jolt fizika, GDScript). Izvozi se kao izvorna Android aplikacija (APK), bez WebXR-a.

Plan razvoja nalazi se u [`PLAN.md`](PLAN.md), popis 3D modela u [`data/manifest.json`](data/manifest.json), specifikacija okoliša i sučelja u [`SPLINE_TODO.md`](SPLINE_TODO.md), a izvještaji po milestoneima u [`docs/reports/`](docs/reports/).

---

## 1. Instalacija na Quest 3S bez računala

Gotovi APK (`kinetika-quest-*.apk`) ne sprema se u repozitorij. Dostavlja se kao datoteka uz izvještaj svakog milestonea, u razgovoru u aplikaciji Claude, odakle se preuzima izravno na mobitel. Može se izgraditi i skriptom (poglavlje 3). Za instalaciju postoje dva načina.

### A. Android mobitel i USB-C kabel (preporučeno)

1. **Developer Mode:** na [developers.meta.com](https://developers.meta.com) prijavite se Meta računom i izradite organizaciju. Zatim u mobilnoj aplikaciji **Meta Horizon** odaberite Devices → Quest 3S → Headset settings → **Developer Mode** i uključite ga. Nakon toga ponovno pokrenite headset.
2. Na mobitel instalirajte aplikaciju za ADB preko USB-a, primjerice **Bugjaeger** (Google Play).
3. Preuzmite APK na mobitel (datoteka iz razgovora u aplikaciji Claude).
4. Spojite mobitel i headset kabelom **USB-C na USB-C** (podatkovni kabel, ne samo za punjenje).
5. U headsetu potvrdite **Allow USB debugging**.
6. U aplikaciji za ADB odaberite instalaciju APK-a i zatim datoteku `kinetika-quest-*.apk`.
7. U headsetu: Library → filter **Unknown Sources** → **Kinetika**.

### B. Meta Developer Dashboard (bez kabela)

1. Na [developers.meta.com](https://developers.meta.com) izradite aplikaciju tipa Meta Horizon Store (ostaje privatna).
2. U kanal za izdanja **ALPHA** učitajte APK i u popis testera dodajte svoj račun.
3. Igra se pojavljuje u trgovini na headsetu i instalira kao svaka druga aplikacija.
   Učitavanje APK-a provodi Meta, pa ovaj način može zahtijevati dodatna polja u prijavi (ikone, opis).
   Kanali trgovine ne primaju debug APK (`kinetika-quest-debug.apk`): potreban je release build potpisan
   vlastitim ključem (`tools/build_apk.sh release`). Taj ključ treba trajno čuvati, jer se svako ažuriranje
   mora potpisati istim ključem.

Logovi bez računala: Bugjaeger → *Logcat*, filter `godot`.

## 2. Upravljanje

| Radnja | Kontroler |
|---|---|
| Hodanje | lijeva palica (smjer prema pogledu ili prema lijevom kontroleru, prema postavci) |
| Trčanje | klik lijeve palice tijekom hodanja |
| Okret | desna palica lijevo/desno: skokovito (30°, 45° ili 15°) ili glatko |
| Skok | tipka **A** |
| Čučanj | tipka **B** (uključi/isključi); stvarno čučanje također spušta tijelo |
| Hvatanje i držanje | tipka **grip** (pritisak iznad 60 %, otpuštanje ispod 40 %) |
| Bacanje | zamah i otpuštanje tipke grip |
| Dvoručni hvat | obje ruke na istom predmetu; teret se dijeli |
| Penjanje | grip na zidu, rubu ili podu (bez predmeta u blizini) i povlačenje ruke prema dolje; ruke se izmjenjuju |
| Postavke udobnosti | ploča „UDOBNOST" desno od početnog mjesta: dodirnite gumb rukom |
| Izbornik za stvaranje | tipka **izbornik** (≡) na lijevom kontroleru otvara i zatvara ploču iznad lijeve ruke |
| Odabir u izborniku | dodirnite gumb vrhom desne ruke (kartice, predmet, `<` `>`, Poništi, Očisti sve, Zatvori) |
| Stvaranje predmeta | nakon odabira ispred desne ruke lebdi hologram: tirkizni znači slobodno mjesto, crveni zauzeto; **okidač** desne ruke stvara predmet (može više puta) |
| Odustajanje od holograma | klik desne palice |
| Poništi / Očisti sve | gumbi u izborniku; Poništi vraća do 50 zadnjih radnji, Očisti sve traži drugi pritisak unutar 2 s i također se može poništiti |

Fizičke ruke ne prolaze kroz zidove ni stol. Ako ruka zapne više od 0,6 m od kontrolera dulje od pola sekunde, vraća se na kontroler. Tijelo je fizičko: ako stvarno zakoračite u zid, pogled se zaustavlja na zidu. Pri umjetnom kretanju i okretanju rubovi slike tamne (vinjeta, podesiva na ploči).

## 3. Build (za razvoj)

Build radi na Linuxu bez grafičkog sučelja, pa se može izvoditi u cloud okruženju.

| Alat | Verzija |
|---|---|
| Godot | **4.8 stable** + izvozni predlošci 4.8 (Android) |
| JDK | 17 ili noviji (provjereno s OpenJDK 21) |
| Android SDK | `platform-tools`, `build-tools;36.1.0`, `platforms;android-36` |
| OpenXR Vendors | 5.2.1-stable (u repozitoriju: `addons/godotopenxrvendors`) |

```bash
export GODOT=/putanja/Godot_v4.8-stable_linux.x86_64
export ANDROID_HOME=/putanja/android-sdk
tools/run_tests.sh             # headless testovi (ruke, hvatanje, tijelo, kretanje, penjanje, izbornik)
tools/build_apk.sh debug       # build/kinetika-quest-debug.apk
# Slike scene bez headseta (programski Vulkan renderer, paket mesa-vulkan-drivers):
xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --xr-mode off --rendering-driver vulkan \
  --resolution 1600x900 --path . --script res://tools/capture_screenshots.gd -- docs/images m5
```

Za release build postavite `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` i `_PASSWORD` i pokrenite `tools/build_apk.sh release`. Ključevi i lozinke nikad se ne commitaju (`*.keystore` i `.env` su u `.gitignore`).

Izvozni profil **Meta Quest** (`export_presets.cfg`): Gradle build, arm64-v8a, min SDK 32, XR način OpenXR, Meta dodatak uključen, Quest 2/3/3S/Pro.

## 4. Struktura

```
project.godot                 postavke: OpenXR, Jolt, mobilni renderer, slojevi fizike
export_presets.cfg            izvozni profil "Meta Quest"
openxr_action_map.tres        OpenXR mapa akcija (Touch kontroleri)
addons/godotopenxrvendors/    Metin OpenXR loader (GDExtension)
scripts/
  core/        kinetika.gd (autoload: OpenXR, frekvencija), comfort_settings.gd, layers.gd, palette.gd
  physics/     stable_pd.gd (stabilni PD regulator)
  interaction/ physics_hand.gd, hand_grabber.gd, grabbable.gd, grab_point.gd
  player/      player_rig.gd (XROrigin, kamera, kontroleri, ulaz, okret), player_body.gd (fizičko tijelo),
               comfort_vignette.gd
  spawn/       spawnable_definition.gd, spawn_catalog.gd (katalog iz data/*.json), spawn_factory.gd
               (tijelo, kolajder i model ili privremeni oblik), spawn_service.gd (stvaranje, poništavanje,
               očisti sve, najviše 150 predmeta), spawn_preview.gd (hologram)
  ui/          comfort_panel.gd (privremena ploča postavki udobnosti), wrist_menu.gd (izbornik na zapešću)
  levels/      test_room.gd (testna soba: stol, stepenice, rampa, izbočina za penjanje)
scenes/main.tscn              glavna scena
tests/test_m1.gd, test_m2.gd, test_m5.gd  headless testovi
tools/                        run_tests.sh, build_apk.sh, capture_screenshots.gd (slike bez headseta)
docs/images/                  slike scene po milestoneima
data/manifest.json            popis svih 3D modela (Mint)
data/blocks.json              građevni blokovi izbornika (dimenzije, masa, oblik; modeli iz Splinea)
models/  spline/              uvezeni GLB modeli (Git LFS)
docs/reports/                 izvještaji po milestoneima
```

## 5. Dodavanje novih 3D modela

### Mint (rekviziti, oružje, neprijatelji, alati)

1. Dodajte unos u `data/manifest.json` (`id`, `category`, `prompt`, `target_triangles`, `dimensions_m`, `physics`, `grab`, `batch`). Zajednički stil (`style.prompt_suffix`) dodaje se automatski.
2. Model se izrađuje preko Mint konektora (paket asseta, Modeler ili lik s rigom i animacijama) i sprema kao GLB u `models/<kategorija>/`.
3. Uvoz postavlja mjerilo, kolajdere, materijal fizike i unos u spawn izborniku (od M3), pa nije potrebna promjena koda.

### Spline (okoliš, arhitektura, 3D sučelje)

1. Objekte imenujte prema konvenciji iz `SPLINE_TODO.md` (`col_`, `cover_`, `spawn_`, `nav_`, `ui_`, `grab_`).
2. Izvezite scenu kao GLB (Export → 3D Files → GLB) u `spline/`.
3. Uvoznik (od M4) iz naziva dodaje kolajdere, navigacijske površine, spawn i cover točke te UI elemente.

Konvencija osi: +Y gore, 1 jedinica = 1 m. Modeli (glTF) gledaju prema **+Z** (`Vector3.MODEL_FRONT`), a čvorovi i kamere u Godotu prema -Z. Mjere u manifestu su u metrima.
