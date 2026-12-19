# PLAN — Kinetika (radni naziv)

Izvorna VR fizikalna sandbox igra za **Meta Quest 3S** (kompatibilna s Quest 3), izvorna Android aplikacija (APK, sideload).
Osjećaj igre: fizičko tijelo i ruke, predmeti s težinom, oružje s ručnim punjenjem te slobodni sandbox s izbornikom za stvaranje objekata i alatima za gradnju.
Ne koriste se nikakvi asseti, nazivi ni kod iz postojećih igara.

> Status: plan potvrđen 19. 12. 2026.; **M1 u tijeku** (kod napisan, čeka build i test, vidi `Docs/reports/M1.md`). Ništa se ne generira (Mint/Spline krediti) prije potvrde.
>
> **Odluka 19. 12. 2026.:** sve 3D modele umjesto Meshyja izrađuje **Mint** (Mint MCP konektor). Spline ostaje za okoliš, arhitekturu i sučelje.

---

## 1. Stanje okruženja i ograničenja

Ovaj rad se odvija u privremenom cloud kontejneru (Linux). Utvrđeno stanje:

| Sastavnica | Stanje | Posljedica |
|---|---|---|
| Unity Editor | Nije instaliran u kontejneru; Unity MCP nije spojen | Pišem C# kod i editorske skripte. Build (`-batchmode -executeMethod BuildScript.BuildQuestAPK`) mora se pokrenuti na računalu s Unityjem. |
| Android SDK/NDK, `adb` | Nisu u kontejneru | Instalacija APK-a i testiranje na uređaju odvijaju se na Vašem računalu. |
| Quest 3S | Nije dostupan iz oblaka | Test na uređaju radite Vi ili ja preko priključenog računala (vidi niže). |
| Meta XR Simulator | Radi na Windowsu/macOS-u, ne u Linux kontejneru | Test u simulatoru također na Vašem računalu. |
| **Spline MCP** | **Spojen** | Scene (hub, sandbox, arena, blokovi, UI) mogu izraditi izravno u Splineu. **Ograničenje:** MCP ne može preuzeti 3D datoteke, pa GLB izvoz (Export → 3D Files → GLB) radite Vi, jedan klik po datoteci. |
| **Mint MCP** | **Spojen**, prijava preko OAuth-a, sve potrebne dozvole; **stanje kredita: 0** | Modeli, paketi asseta, rig i animacije izrađuju se izravno preko Minta, bez API ključa u projektu. Generiranje je moguće tek kad se dodaju krediti; prije svake serije dajem procjenu i tražim potvrdu. |
| Mint CDN (`cdn.mint.gg`) | Mrežne postavke okruženja ga trenutačno ne dopuštaju | Potreban za preuzimanje gotovih modela; dopuštenje se traži kroz postavke okruženja. |
| Git | Lokalni repozitorij u `/home/user/kinetika`, kontejner je privremen | Za trajnost potreban je udaljeni GitHub repozitorij. |
| Python 3, Node 22, Git LFS, Chromium/Playwright | Dostupni | Skripte za preuzimanje i provjeru Mint modela te pregledne renderinge GLB modela (sličice + broj trokuta) mogu se izvoditi ovdje, bez Unityja. |

**Predloženi način rada (potrebna je Vaša odluka):**

- **A (preporučeno) – priključivanje Vašeg računala (Remote Control u aplikaciji Claude desktop):** na Vašem računalu pokrećem Unity u batch modu, čitam log, radim build i `adb install` na headset spojen USB-om. Ciklus „build → test → popravak" tada je automatiziran.
- **B – ručni build:** ja pišem kod i skripte (`Tools/build.ps1`, `Tools/build.sh`) i guram ih na GitHub; Vi povlačite promjene, pokrećete build i šaljete mi `Editor.log` / `adb logcat`.

---

## 2. Tehnološki stog

| Područje | Izbor | Napomena |
|---|---|---|
| Engine | Unity 6 LTS (6000.x LTS) | Točna verzija fiksira se u M1 (`ProjectSettings/ProjectVersion.txt`) i u README-u. |
| Render | URP, mobilni/Quest profil | Forward, MSAA 4x, bez HDR-a i post-procesiranja, single-pass instanced, FFR (razina „High"), dinamička rezolucija isključena na početku. |
| XR | Unity OpenXR plugin (Meta Quest Support, Touch / Touch Plus profili); Meta XR Core SDK i Meta XR Simulator opcionalno (`-WithMetaSdk`) | Runtime kod koristi ugrađeni XR InputDevices API i ne ovisi o paketima; vlastiti fizički grab sustav (sekcija 3.3). Meta SDK postaje obvezan tek ako zatreba funkcija koju OpenXR ne pokriva. |
| Fizika | PhysX: Rigidbody, ConfigurableJoint; ArticulationBody samo ako mjerenja pokažu prednost (npr. ragdoll) | |
| Navigacija | Unity AI Navigation (NavMeshSurface, NavMeshAgent) | |
| Uvoz GLB | glTFast (`com.unity.cloud.gltfast`) | Spline i Mint GLB. Rigani likovi kao FBX (Humanoid avatar); ako Mint ponudi samo GLB, pretvorba u FBX u M3. |
| Ulaz | Touch Plus (OpenXR interaction profile), opcijski hand tracking | Haptika preko OpenXR haptic impulse. |
| Pohrana | JSON (`JsonUtility`/Newtonsoft) u `Application.persistentDataPath` | |
| Verzioniranje | Git + Git LFS (`*.glb, *.fbx, *.png, *.tga, *.psd, *.exr, *.wav, *.ogg, *.asset` iznad 1 MB) | `.env` i ključevi u `.gitignore`. |

---

## 3. Arhitektura

### 3.1 Struktura mapa

```
Assets/_Project/
  Scripts/
    Core/          bootstrap, servisi, event bus, pooling, postavke
    Physics/       PD regulatori, joint pomoćnici, PhysicsMaterialProfile, impact sustav
    Player/        PhysicsRig (tijelo), lokomocija, okret, čučanj, penjanje, vinjeta
    Interaction/   PhysicsHand, Grabbable, GrabPoint, dvoručni hvat, bacanje, haptika, snap zone
    Weapons/       Firearm, Magazine, MagazineWell, Slide/Pump, Chamber, recoil, holsteri
    Enemies/       ActiveRagdoll, HitZone, Health, Armour, AI state machine, projektili
    Tools/         ToolGun (modovi), PhysicsGun
    Spawn/         SpawnCatalog, SpawnService, undo stog, preview
    UI/            wrist menu, 3D gumbi/slideri, hologrami
    Levels/        runtime dio Spline markera (spawn/cover/zone točke)
    Modes/         Sandbox, Arena (valovi, bodovi, high score)
    Save/          serijalizacija gradnji, export/import
  Editor/          uvoz Mint/Spline, postprocessori, build skripta, alati za prefabove
  Prefabs/  Models/<Kategorija>/  Spline/  Data/  Scenes/
Tools/             asset-tools (preuzimanje iz Minta, provjera trokuta, render sličica), build skripte
Docs/reports/      izvještaji po milestoneima
```

### 3.2 Assembly definicije

`Kinetika.Core` ← `Physics` ← `Interaction` ← `Player` (ovisi o Core, Physics, Interaction)
`Weapons`, `Tools`, `Enemies` ovise o Core, Physics, Interaction.
`Spawn` ovisi o Core (+ samo sučelja ostalih modula); `UI` o Core i Spawn; `Levels` o Core; `Modes` o Core, Spawn, Enemies, Levels; `Save` o Core i Spawn.
`Kinetika.Editor` (samo Editor platforma) ovisi o svima. Ciklusi su zabranjeni; komunikacija prema „višim" modulima ide preko sučelja i eventova u Core.

### 3.3 Ključni sustavi

- **Fizičke ruke:** svaka ruka je Rigidbody (≈1 kg, `Continuous Speculative`, povećane solver iteracije) povezan ConfigurableJointom s kinematičkim „ciljem" koji prati pozu kontrolera. Slerp/linearni drive s ograničenom maksimalnom silom: ruka ne prolazi kroz zidove, a teški predmeti zaostaju. Sigurnosni „reset" ako udaljenost ruke od cilja prijeđe 0,6 m dulje od 1 s.
- **Hvatanje:** `Grabbable` + `GrabPoint` (primarni/sekundarni, poza prstiju). Pri hvatu nastaje joint ruka–predmet; masa predmeta se ne skriva, pa je za teške predmete (oznaka `two_handed`) potrebna druga ruka. Bacanje koristi prosjek brzine ruke kroz zadnjih ~5 fizikalnih koraka. Haptika na dodir, hvat i udar (jačina prema impulsu).
- **Fizičko tijelo:** lokomocijska kugla (trenje, pokreće se kutnom brzinom) + kapsula trupa povezana opružnim jointom („koljeno") čija ciljna visina prati visinu glave (stvarno čučanje) i tipku za čučanj. Glatka lokomocija lijevom palicom, snap/smooth okret desnom, skok, penjanje: ruka uhvaćena za statičku geometriju vuče tijelo. Vinjeta za udobnost (podesiva jačina).
- **Spawn izbornik:** izbornik na zapešću (lijeva ruka, okrenuti dlan), kategorije: rekviziti, građevni blokovi, oružje, neprijatelji, vozila, alati. Pregled (hologram) prije stvaranja, poništavanje (undo stog) i „očisti sve". Sadržaj se puni isključivo iz `SpawnCatalog` (ScriptableObjecti).
- **Tool gun:** modovi weld (FixedJoint), rope (ConfigurableJoint s linearnim limitom + LineRenderer), hinge (HingeJoint), thruster, balloon, resize, freeze, remove. Hologram aktivnog moda iznad zaslona alata.
- **Physics gun:** zraka, hvat na daljinu (PD sila prema točki na zraci), rotacija, guranje/povlačenje po zraci, zamrzavanje.
- **Oružje:** `Firearm` stanje (spremnik, metak u ležištu, zatvarač), `MagazineWell` snap zona s tolerancijom (≤3 cm, ≤20°), zatvarač/pumpa kao linearni joint s limitima, hitscan raycast + kratki tracer, trzaj kao impuls na Rigidbody ruke (jednoručni hvat puške nestabilan), plamen na cijevi, izbačene čahure (pool), prostorni zvuk, brojač metaka na oružju.
- **Neprijatelji:** aktivni ragdoll = nevidljivi animirani kostur + fizički kostur s ConfigurableJointima koji prate lokalne rotacije animacije (targetRotation). Stanja: animiran → posrtanje → pad → ustajanje; smrt = puni ragdoll koji se može uhvatiti i baciti. Zone pogotka (glava ×3, trup, udovi), skidljivi oklop teškog robota. Efekti bez krvi: iskre, krhotine, dim, ulje; plastični komadići i prašina na lutkama.
- **AI:** state machine idle/patrol → uočavanje (line of sight) → približavanje / zaklon (`cover_*`) → uzvraćanje vatre (spori projektili s tragom, mogu se izbjeći) → povlačenje pri oštećenju. NavMeshAgent na bake-anom NavMeshu.
- **Melee:** šteta = f(relativna brzina udara, masa predmeta), s pragom ispod kojeg nema štete.

### 3.4 Postavke fizike

- `Time.fixedDeltaTime = 1 / osvježavanje zaslona` (72 Hz zadano, 90 Hz opcija; postavlja se pri pokretanju i pri promjeni frekvencije).
- Interpolacija na vidljivim Rigidbodyjima; ruke i držani predmeti `Continuous Speculative`.
- Slojevi: `Environment, PlayerBody, PlayerHand, Held, Props, Enemy, EnemyRagdoll, Projectile, UI, Trigger`, s matricom sudara (npr. tijelo igrača ne sudara se s predmetom koji drži).
- Ograničenja za mobilni CPU: najviše ~6 aktivnih ragdolla istovremeno, spavanje Rigidbodyja, pooling čahura/efekata.

### 3.5 Podatkovni model (ScriptableObjecti)

- `SpawnableDefinition` (osnova): id, naziv, ikona, kategorija, prefab, masa, `PhysicsMaterialProfile`, tip kolajdera, grab točke.
- `PropDefinition`, `WeaponDefinition` (način paljbe, brzina paljbe, šteta, kapacitet, trzaj, tip punjenja, holster), `EnemyDefinition` (HP, zone, oklop, AI parametri, efekti), `ToolDefinition`.
- `PhysicsMaterialProfile`: PhysicMaterial + zvuk i efekt udara (metal, drvo, plastika, guma, beton).
- `SpawnCatalog`: popis svih definicija; editorski alat generira definicije iz `manifest.json` i uvezenih modela, pa **novi Mint asset ne traži promjenu koda**.

### 3.6 Scene

`Bootstrap` (servisi, postavke, učitavanje) → `Hub` (odabir moda, streljana, vježba penjanja) → `Sandbox` / `Arena`.

---

## 4. Asset pipeline

### 4.1 Mint (svi organski, detaljni i animirani modeli)

1. Izvor istine: `Assets/_Project/Data/manifest.json` (64 asseta: 24 rekvizita, 2 vozila, 12 dijelova oružja, 5 metaka/čahura, 5 komada opreme, 2 dijela ruke, 5 alata, 9 neprijateljskih dijelova). Svaki unos ima prompt, ciljni broj trokuta, stvarne dimenzije u metrima, fiziku, grab točke, milestone, seriju (`batch`), a likovi rig i animacije.
2. **Tri načina rada u Mintu:**
   - **Paket asseta** (`start_asset_pack_generation`, 2–25 predmeta) sa zajedničkim `style_guide` (= `style.prompt_suffix`). Zadani način za statične modele jer daje ujednačen stil cijele serije.
   - **Modeler** (`start_modeler_generation`, razina *low* = 2.000 kredita): pojedinačni statični GLB, samo za ponovnu izradu jednog odbijenog predmeta.
   - **Lik** (`start_model_generation` s `riggable_character`: T-poza, prazne ruke) → `animate_generated_model` s točnim ID-jevima animacija (najviše 10 po zahtjevu).
3. **Serije** (`generation_batches` u manifestu), da se krediti troše postupno:

| Serija | Milestone | Način | Asseta |
|---|---|---|---|
| B1 rekviziti | M3 | paket | 23 |
| B2 ruke igrača | M3 | paket | 2 |
| B3 alati i vozila | M6 | paket | 7 |
| B4 pištolj i oprema | M7 | paket | 10 |
| B5 SMG, sačmarica, puška | M8 | paket | 12 |
| B6 oklop, dron, kutija streljiva | M11 | paket | 7 |
| C1 lutka | M9 | lik + 5 animacija | 1 |
| C2 borbeni robot | M10 | lik + 10 animacija | 1 |
| C3 teški robot | M11 | lik + 6 animacija | 1 |

4. **Animacije** (Mintov katalog, ID-jevi provjereni 19. 12. 2026.): idle 0, walk 613, run 659, hit reaction 178/179, knockdown 187, paljba u napredovanju 690, paljba u povlačenju 680, paljba iz niskog zaklona 104, čučanj u stranu 623, hod teškog robota 610. Katalog **nema animaciju ustajanja**: ustajanje iz ragdolla radi se proceduralno (opruge zglobova postupno se pojačavaju prema pozi idle). Ciljanje se dodaje preko Animation Rigginga.
5. **Naknadna obrada:** ako model prelazi `target_triangles`, koristi se `optimize_generated_model` ili `retopologize_generated_model`; konačan broj trokuta provjerava se na preuzetom GLB-u, a decimacija u `Tools/asset-tools` samo kao zadnja mjera.
6. **Preuzimanje:** `get_asset_artifact_manifest` / `get_model_animation_artifact_manifest` daju trajne URL-ove (`cdn.mint.gg`); `Tools/asset-tools` preuzima datoteke u `Assets/_Project/Models/<Kategorija>/`, preskače postojeće i vodi `generation_log.json` (ID-jevi, krediti, trokuti).
7. Oružje se izrađuje u dijelovima (tijelo, zatvarač/pumpa, spremnik, okidač) i sklapa u prefab preko točaka pričvršćenja (`assemblies` u manifestu).
8. Ruke igrača: segmentirana robotska ruka (dlan + 15 segmenata prstiju), pa nije potrebno skinning ni rigging prstiju; desna ruka nastaje zrcaljenjem mesha pri uvozu.
9. Autentifikacija ide isključivo preko Mint konektora (OAuth); u projektu, varijablama okruženja i gitu nema ključeva.
10. **Pregled:** nakon svake serije dobivate popis novih asseta s brojem trokuta i sliku svakog modela (render u ovom kontejneru preko headless preglednika; u Unityju dodatno testna scena `AssetReview`), uz poveznicu na model u Mintu. Odobravate ili tražite ponovnu izradu.

### 4.2 Spline (okoliš, arhitektura, sučelje)

Specifikacija je u `SPLINE_TODO.md`. Budući da je Spline MCP spojen, nakon Vaše potvrde scene gradim izravno u Splineu; GLB izvoz radite Vi i spremate u `Assets/_Project/Spline/`. Do tada se koriste placeholderi s istim nazivima (označeni `TODO`).

### 4.3 Uvoz i obrada u Unityju (editorske skripte)

- `SplineSceneProcessor` (AssetPostprocessor + izbornik): čita prefikse `col_ / cover_ / spawn_ / nav_ / ui_ / grab_` i dodaje kolajdere, NavMesh oznake, spawn i cover točke, interaktivne UI komponente; zatim bake NavMesha.
- `MintAssetProcessor`: skaliranje na `dimensions_m`, ispravak orijentacije, ASTC, mipmape, Read/Write isključen, kompresija mesha, LOD grupe za neprijatelje i rekvizite, konveksni MeshCollider ili složeni primitivni kolajderi, izrada `SpawnableDefinition` uz prefab.
- `BuildScript.BuildQuestAPK` za batch build.

---

## 5. Proračuni performansi (Quest 3S, XR2 Gen 2)

| Stavka | Ograničenje |
|---|---|
| Frekvencija | stabilnih 72 fps (90 Hz opcija) |
| Trokuti | oružje ≤ 10k, neprijatelj ≤ 15k, rekvizit ≤ 5k, scena ≤ 300k vidljivih |
| Draw callovi | < 150 (GPU instancing, dijeljeni materijali, statičko batchiranje okoliša) |
| Svjetla | bake-ana rasvjeta + light probe; najviše 1 dinamičko svjetlo (bez sjena ili s jednom kaskadom) |
| Teksture | ASTC 6x6 (rekviziti), 4x4 (oružje u ruci), max 1024², za male predmete 512² |
| Fizika | cilj ≤ 3 ms po koraku; ≤ 6 aktivnih ragdolla; pooling |
| Čestice | ≤ 50 po efektu, ≤ 500 ukupno |
| Alati | OVR Metrics Tool, Unity Profiler (deep profile samo u Development buildu), Frame Debugger |

---

## 6. Milestonei

Svaki milestone završava buildom, testom (simulator ili headset), izvještajem u `Docs/reports/Mx.md` i git commitom.

| # | Opseg | Kriterij prihvaćanja |
|---|---|---|
| **M1** | Unity projekt za Quest 3S: URP (Quest profil), OpenXR + Meta XR SDK, Android build (ARM64, IL2CPP, min API prema Meta zahtjevima), asmdef struktura, Bootstrap scena, fizičke ruke (placeholder ruke, `TODO`), jedna kocka za hvatanje (placeholder primitiv, `TODO`), `BuildScript`, README, `.gitignore`, Git LFS | APK se instalira i pokreće na headsetu; ruke prate kontrolere, ne prolaze kroz pod/zid; kocka se hvata i baca; 72 fps u praznoj sceni |
| **M2** | Fizičko tijelo i lokomocija: kugla + kapsula, glatko kretanje, snap/smooth okret, skok, čučanj (tipka + stvarni), penjanje rukama, vinjeta, izbornik postavki udobnosti | Kretanje bez trzanja na 72 Hz; penjanje na rub od 1,5 m; tijelo se ne zaglavljuje na stepenicama/rampama od 30° |
| **M3** | Mint pipeline (`Tools/asset-tools`, render sličica), `MintAssetProcessor`, serije B1 i B2 (23 rekvizita + ruke); definicije u `SpawnCatalog` | Svi M3 asseti uvezeni, unutar proračuna trokuta, ispravne mjere i mase; Vaše odobrenje sličica |
| **M4** | Uvoz Spline scena (hub, sandbox, arena, blokovi, UI kit), `SplineSceneProcessor`, bake NavMesha, scene Hub/Sandbox/Arena | Kolajderi, spawn/cover točke i NavMesh nastaju automatski iz naziva; ponovni uvoz ne kvari ručne izmjene |
| **M5** | Spawn izbornik na zapešću: kategorije, pregled prije stvaranja, undo, očisti sve | Svaki unos iz kataloga stvara se ispravno; undo vraća zadnjih 50 radnji |
| **M6** | Tool gun (8 modova + hologram), physics gun, vozila (buggy, kolica), serija B3 iz Minta | Konstrukcija od zavarenih dasaka s balonima i potisnicima ponaša se stabilno |
| **M7** | Pištolj s potpunim ručnim punjenjem: izbacivanje spremnika, novi spremnik iz torbice, snap u ležište, povlačenje zatvarača, metak u ležištu, brojač; holsteri (kuk, leđa), pojas | Cijeli ciklus punjenja izvediv bez ijednog gumba osim „magazine release"; vađenje iz holstera posezanjem |
| **M8** | SMG, sačmarica (pumpa, punjenje metak po metak), puška (dvoručni hvat, nestabilan jednoručni) | Sva četiri oružja iz `WeaponDefinition`; nijedno ne traži poseban kod izvan tipa punjenja |
| **M9** | Lutka za vježbu: aktivni ragdoll, zone pogotka, posrtanje/pad/ustajanje, smrt → ragdoll za bacanje, efekti plastike i prašine, melee šteta | Pogodak u glavu ×3; lutka se ustaje nakon pada; mrtva lutka se može podići i baciti |
| **M10** | Borbeni robot: AI state machine, NavMesh, zakloni, spori projektili, povlačenje | Robot koristi `cover_*` točke, izbjegavanje projektila je moguće; ≥ 4 robota na 72 fps |
| **M11** | Teški robot (skidljivi oklop), dron, Arena: valovi, bodovi, kutije streljiva između valova, lokalni high score | Moguće je odigrati 10 valova; high score se čuva nakon ponovnog pokretanja |
| **M12** | Spremanje/učitavanje gradnji (JSON, export/import), optimizacija za Quest 3S (OVR Metrics, profiler) | 72 fps u Areni s punim valom i u Sandboxu s 150 predmeta; spremanje/učitavanje bez gubitka jointova |

---

## 7. Postupak nakon svakog milestonea

1. Build APK-a (batch mode) i provjera loga.
2. Test u Meta XR Simulatoru ili na headsetu (`adb install -r`, `adb logcat -s Unity`).
3. Popravak pogrešaka.
4. Kratki izvještaj `Docs/reports/Mx.md`: što radi, što ne radi, izmjerene performanse, otvorena pitanja.
5. Git commit (i push na udaljeni repozitorij).

---

## 8. Rizici i mjere

| Rizik | Mjera |
|---|---|
| Dijelovi oružja iz Minta ne pristaju jedan uz drugi | Stvarne mjere u manifestu, skaliranje pri uvozu, ručno podesive točke pričvršćenja; po potrebi ponovno generiranje samo jednog dijela |
| Kvaliteta riga/animacija; katalog nema ustajanje ni čisto ciljanje | Proceduralno ustajanje iz ragdolla i Animation Rigging (aim constraint) nad idle/walk; animacije paljbe pušku drže objema rukama, što se za robota s topom na podlaktici korigira IK-om |
| Mint naplaćuje pakete i animacije po cijeni koja se ne vidi unaprijed | Serije po milestoneima, potvrda prije svake serije, praćenje potrošnje u `generation_log.json` |
| Vrlo mali objekti (čahure, okidač) loše se generiraju | Remesh na nizak broj trokuta; rezervno rješenje: jedan zajednički „ammo set" asset razrezan pri uvozu |
| Aktivni ragdoll preskup za mobilni CPU | Ograničenje broja, prijelaz na jeftiniji animirani način na udaljenosti, profiliranje od M9 |
| Nestabilnost jointova (ruke, tool gun konstrukcije) | Omjeri masa ≤ 1:10 u lancima, projekcija jointova, veće solver iteracije samo na kritičnim tijelima |
| Mjerilo Spline izvoza | Kalibracijska kocka `col_calibration_1m` u svakoj sceni; faktor mjerila računa se automatski |
| Toplinsko prigušivanje Questa | Fiksne CPU/GPU razine, FFR, testovi od 15 min u M12 |

---

## 9. Pitanja za potvrdu

1. Odobravate li plan, milestoneove i radni naziv „Kinetika" (može se promijeniti)?
2. Način rada: **A** (priključivanje Vašeg računala) ili **B** (ručni build)?
3. Udaljeni repozitorij: želite li da Vam ponudim izradu privatnog GitHub repozitorija?
4. Mint: generiranje počinje u M3 (serije B1 i B2), nakon što dodate kredite i potvrdite procjenu troška.
5. Spline: smijem li nakon potvrde izraditi scene iz `SPLINE_TODO.md` izravno u Vašem Spline računu?
