# Kinetika (radni naziv)

Izvorna VR fizikalna sandbox igra za **Meta Quest 3S** (i Quest 3): fizičko tijelo i ruke, predmeti s težinom, oružje s ručnim punjenjem, izbornik za stvaranje objekata i alati za gradnju.
Plan razvoja nalazi se u [`PLAN.md`](PLAN.md), popis 3D modela u [`Assets/_Project/Data/manifest.json`](Assets/_Project/Data/manifest.json), a specifikacija okoliša i sučelja u [`SPLINE_TODO.md`](SPLINE_TODO.md).

---

## 1. Potrebno

| Stavka | Napomena |
|---|---|
| **Unity 6 LTS** (6000.0.x ili novija 6.x LTS) preko Unity Huba | Točna verzija upisuje se u `ProjectSettings/ProjectVersion.txt` pri prvom otvaranju. |
| Modul **Android Build Support** s podmodulima **OpenJDK** i **Android SDK & NDK Tools** | Unity Hub → Installs → (verzija) → Add modules. |
| **adb** | Dolazi s Android SDK-om iz Unityja (`<Unity>/Editor/Data/PlaybackEngines/AndroidPlayer/SDK/platform-tools`) ili kao samostalni *platform-tools*; alternativno Meta Quest Developer Hub. |
| **Meta Quest Developer Hub** (preporučeno) | Instalacija APK-a, logovi, OVR Metrics Tool. |
| Meta XR Simulator (opcionalno) | Test bez headseta, samo Windows/macOS (vidi 5.). |
| Git + Git LFS | `git lfs install` prije prvog kloniranja; modeli i teksture spremaju se u LFS. |

## 2. Developer Mode na Questu 3S

1. Na [developers.meta.com](https://developers.meta.com) prijavite se Meta računom i izradite (ili pridružite se) organizaciji; time račun postaje developerski.
2. U mobilnoj aplikaciji **Meta Horizon**: Devices → odaberite Quest 3S → Headset settings → **Developer Mode** → uključite.
3. Ponovno pokrenite headset i spojite ga USB-C kabelom s računalom.
4. U headsetu potvrdite **Allow USB debugging** (po želji „Always allow from this computer").
5. Provjera: `adb devices` mora prikazati uređaj sa statusom `device`.

## 3. Prvo postavljanje projekta

Repozitorij sadrži samo `Assets/` i alate; `Packages/` i `ProjectSettings/` nastaju pri prvom postavljanju i zatim se commitaju.

**Windows (PowerShell):**

```powershell
git clone https://github.com/Svenkomedenko/kinetika.git
cd kinetika
$env:UNITY_EXE = "C:\Program Files\Unity\Hub\Editor\<verzija>\Editor\Unity.exe"
.\Tools\quest.ps1 -Step packages     # 1. instalacija paketa (URP, Input System, XR Management, OpenXR, AI Navigation, glTFast)
.\Tools\quest.ps1 -Step configure    # 2. Android/Quest postavke, URP, OpenXR, slojevi, testna scena
.\Tools\quest.ps1 -Step build        # 3. Builds/Android/Kinetika.apk  (dodajte -Development za profiler)
.\Tools\quest.ps1 -Step install      # 4. adb install + pokretanje na headsetu
```

**macOS / Linux:** `UNITY_EXE=/putanja/do/Unity Tools/quest.sh packages|configure|build|install|all`.

Isti koraci dostupni su u Unity izborniku **Kinetika → Setup / Build**. Logovi se spremaju u `Logs/`.
Opcija `-WithMetaSdk` (odnosno `--with-meta-sdk`) uz korak 1 dodaje Meta XR Core SDK i Meta XR Simulator iz Metina registra paketa.

## 4. Instalacija APK-a na headset

- **adb:** `adb install -r Builds/Android/Kinetika.apk`, zatim u headsetu: Library → *Unknown Sources* → Kinetika.
- **Meta Quest Developer Hub:** Device Manager → *Apps* → **Add Build** → odaberite APK.
- Logovi: `adb logcat -s Unity`; performanse: OVR Metrics Tool (MQDH → Performance Analyzer).

## 5. Test bez headseta (Meta XR Simulator)

Postavite projekt s `-WithMetaSdk`, zatim u Unityju: **Meta → Meta XR Simulator → Activate** i pokrenite Play Mode. Simulator radi samo na Windowsu i macOS-u.

## 6. Dodavanje novih 3D modela

### Mint (rekviziti, oružje, neprijatelji, alati)

1. Dodajte unos u `Assets/_Project/Data/manifest.json` (`id`, `category`, `prompt`, `target_triangles`, `dimensions_m`, `physics`, `grab`, `batch`). Zajednički stil (`style.prompt_suffix`) dodaje se automatski.
2. Model se izrađuje preko Mint konektora (paket asseta, Modeler ili lik s rigom i animacijama), preuzima u `Assets/_Project/Models/<Kategorija>/` i provjerava broj trokuta.
3. Uvoz u Unityju automatski postavlja mjerilo, kolajdere, materijal fizike i definiciju za spawn izbornik, pa nije potrebna promjena koda.

### Spline (okoliš, arhitektura, 3D sučelje)

1. Objekte imenujte prema konvenciji iz `SPLINE_TODO.md` (`col_`, `cover_`, `spawn_`, `nav_`, `ui_`, `grab_`).
2. Izvezite scenu kao GLB (Export → 3D Files → GLB) u `Assets/_Project/Spline/`.
3. Uvoznik iz naziva dodaje kolajdere, NavMesh površine, spawn i cover točke te UI komponente, a zatim bake-a NavMesh.

## 7. Struktura

```
Assets/_Project/
  Scripts/{Core, Physics, Interaction, Player, Weapons, Enemies, Tools, Spawn, UI, Levels, Modes, Save}   (asmdef po modulu)
  Editor/{Bootstrap, Core, XR}   postavljanje projekta, testna scena, build
  Data/ Models/ Spline/ Prefabs/ Scenes/ Materials/ Settings/
Tools/quest.ps1, Tools/quest.sh  postavljanje, build i instalacija
Docs/reports/                    izvještaji po milestoneima
```
