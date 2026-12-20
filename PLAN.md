# PLAN — Kinetika (radni naziv)

Izvorna VR fizikalna sandbox igra za **Meta Quest 3S** (kompatibilna s Quest 3), izvorna Android aplikacija (APK, sideload).
Osjećaj igre: fizičko tijelo i ruke, predmeti s težinom, oružje s ručnim punjenjem te slobodni sandbox s izbornikom za stvaranje objekata i alatima za gradnju.
Ne koriste se nikakvi asseti, nazivi ni kod iz postojećih igara.

> Status: plan potvrđen 19. 12. 2026.; **M1, M2 i M5 završeni** u oblaku (headless testovi, APK, slike scene), čekaju test na headsetu (vidi `docs/reports/`). Test na headsetu provodi se skupno kad ga budete koristili. Ništa se ne generira (Mint/Spline krediti) prije potvrde.
>
> **Odluke 19. 12. 2026.:** sve 3D modele umjesto Meshyja izrađuje **Mint** (Mint MCP konektor); Spline ostaje za okoliš, arhitekturu i sučelje. Budući da nemate računalo, engine je promijenjen s Unityja na **Godot 4.8**: build i testovi rade u cloud kontejneru, bez licence i bez Vašeg računala.

---

## 1. Okruženje i način rada

| Sastavnica | Stanje | Posljedica |
|---|---|---|
| Godot 4.8 stable + izvozni predlošci | Instalira se u cloud kontejneru | Uvoz, testovi i izvoz APK-a rade headless, bez grafičkog sučelja. |
| Android SDK (platform-tools, build-tools 36.1.0, platforma 36), OpenJDK 21 | Instaliran u kontejneru | Gradle build APK-a s Metinim OpenXR loaderom. |
| Quest 3S | Nije dostupan iz oblaka | Test na headsetu radite Vi; ja ugađam prema Vašem opisu i logovima. |
| Instalacija APK-a | Bez računala | Android mobitel s ADB aplikacijom (npr. Bugjaeger) i USB-C kabelom ili Meta Developer Dashboard (kanal ALPHA). Detalji u README-u. |
| **Spline MCP** | Spojen | Scene gradim izravno u Splineu; GLB izvoz (Export → 3D Files → GLB) radite Vi jer ga MCP ne može preuzeti. |
| **Mint MCP** | Spojen (OAuth), **stanje kredita: 0** | Modeli se izrađuju tek kad dodate kredite; prije svake serije dajem procjenu i tražim potvrdu. `cdn.mint.gg` je dopušten u mrežnim postavkama okruženja. |
| Git | GitHub repozitorij `kinetika`, Git LFS za modele i binarne dodatke | Kontejner je privremen: svaki milestone se pusha. |

**Ciklus rada:** pišem kod → headless testovi (`tools/run_tests.sh`) → build APK-a (`tools/build_apk.sh`) → APK Vam šaljem kao datoteku u razgovoru → Vi instalirate i testirate na headsetu → opišete osjećaj i probleme (po mogućnosti s logom iz ADB aplikacije) → ugađanje.

---

## 2. Tehnološki stog

| Područje | Izbor | Napomena |
|---|---|---|
| Engine | **Godot 4.8 stable** | GDScript sa statičkim tipovima. |
| Render | Mobile renderer (Vulkan) | MSAA 4x, linearni tonemap, bez post-procesiranja, fiksni foveated rendering (High, dinamički), jedno usmjereno svjetlo sa sjenom. |
| XR | Ugrađeni OpenXR modul + **Godot OpenXR Vendors 5.2.1** (Meta loader) | Referentni prostor *Local Floor*, Touch kontroleri preko `openxr_action_map.tres`; frekvencija 72 Hz (90 Hz opcija), fizika prati frekvenciju zaslona. |
| Fizika | **Jolt** (ugrađen u Godot) | RigidBody3D, Generic6DOFJoint3D, HingeJoint3D, SliderJoint3D; 12 velocity / 4 position iteracija. |
| Navigacija | NavigationRegion3D + NavigationAgent3D | Mreža se izrađuje iz `nav_` objekata Spline scena. |
| Uvoz modela | Ugrađeni glTF uvoznik | Mint i Spline GLB, uključujući kosture i animacije likova (FBX nije potreban). |
| Pohrana | JSON u `user://` | Gradnje, postavke, high score. |
| Verzioniranje | Git + Git LFS (`*.glb, *.png, *.wav, *.ogg, *.so, *.aar` …) | `.env` i keystorei u `.gitignore`. |

---

## 3. Arhitektura

### 3.1 Struktura mapa

```
project.godot  export_presets.cfg  openxr_action_map.tres
addons/godotopenxrvendors/     Metin OpenXR loader
scripts/
  core/          autoload Kinetika (OpenXR, frekvencija, pauza), slojevi, paleta, servisi, event bus, pooling
  physics/       PD regulatori, pomoćnici za jointove, materijali fizike, sustav udara
  player/        PlayerRig, fizičko tijelo, lokomocija, okret, čučanj, penjanje, vinjeta
  interaction/   PhysicsHand, HandGrabber, Grabbable, GrabPoint, snap zone
  weapons/       Firearm, Magazine, MagazineWell, zatvarač/pumpa, ležište, trzaj, holsteri
  enemies/       ActiveRagdoll, HitZone, Health, Armour, AI state machine, projektili
  tools/         ToolGun (modovi), PhysicsGun
  spawn/         SpawnCatalog, SpawnService, undo stog, pregled
  ui/            izbornik na zapešću, 3D gumbi i slideri, hologrami
  levels/        Spline markeri (spawn/cover/zone točke), testna soba
  modes/         Sandbox, Arena (valovi, bodovi, high score)
  save/          serijalizacija gradnji, export/import
scenes/  data/  models/<kategorija>/  spline/
tests/           headless testovi (SceneTree skripte)
tools/           run_tests.sh, build_apk.sh, asset_tools (od M3)
docs/reports/    izvještaji po milestoneima
```

### 3.2 Ovisnosti modula

`core` ← `physics` ← `interaction` ← `player`. `weapons`, `tools` i `enemies` ovise o `core`, `physics` i `interaction`. `spawn` ovisi o `core` i `interaction`; `ui` o `core`, `interaction`, `player` i `spawn`; `modes` o `core`, `spawn`, `enemies` i `levels`; `save` o `core` i `spawn`.
Niži moduli ne referenciraju više; komunikacija prema višima ide preko signala i autoloada `Kinetika`. Pravilo se provjerava pregledom koda, jer GDScript nema asmdef.

### 3.3 Ključni sustavi

- **Fizičke ruke (M1, gotovo):** svaka ruka je RigidBody3D (1 kg, bez gravitacije, CCD) koji stabilni PD regulator vodi prema pozi kontrolera (grip pose). Sila je ograničena na 450 N, a moment na 30 N·m, pa ruka ne prolazi kroz zidove, a teški predmeti zaostaju. Uključena je kompenzacija gravitacije za nošeni dio mase. Ako ruka zaostane više od 0,6 m dulje od 0,5 s, vraća se na kontroler.
- **Hvatanje (M1, gotovo):** `Grabbable` + `GrabPoint`. Pri hvatu nastaje zaključani Generic6DOFJoint3D ruka–predmet; masa predmeta se ne skriva, pa je za teške predmete (oznaka `two_handed`) potrebna druga ruka, a teret se dijeli. Držani predmet prelazi na sloj `held` (ne gura tijelo igrača). Sudari ruka–predmet isključeni su dok se ne razdvoje. Bacanje koristi prosjek brzine iz zadnjih 6 fizikalnih koraka. Haptika postoji na dodir, hvat i udar.
- **Fizičko tijelo (M2, gotovo):** lokomocijska kugla (r = 0,2 m, 15 kg, motor s ograničenim momentom) + kapsula trupa (55 kg, bez rotacije). „Koljeno" čine dvije stabilne PD opruge (vodoravna drži trup iznad kugle, okomita s duljinom prema stvarnoj visini glave i tipki za čučanj); Generic6DOFJoint3D sa slobodnom osi u Joltu se pokazao nepouzdanim. Pomoć pri stepenicama do 0,32 m, zadržavanje položaja na kosini, tijelo vodi XROrigin (pogled se zaustavlja na zidu). Glatka lokomocija lijevom palicom, skokovit/gladak okret desnom, skok, čučanj, penjanje (ruka uhvaćena za statičku geometriju se zamrzava, a tijelo se vuče prema njoj). Vinjeta i ploča postavki udobnosti (spremaju se u `user://settings.json`).
- **Spawn izbornik (M5, gotovo):** ploča lebdi iznad lijeve ruke i okrenuta je prema glavi (tipka izbornika na lijevom kontroleru), a gumbi se pritišću vrhom desne ruke. Kategorije: rekviziti, građevni blokovi, oružje, neprijatelji, vozila, alati; 3 × 3 predmeta po stranici s 3D sličicama, nedostupni su sivi s oznakom milestonea. Hologram ispred desne ruke (tirkizni/crveni prema provjeri preklapanja), okidač stvara, klik palice odustaje. Poništavanje zadnjih 50 radnji, „očisti sve" s potvrdom (i ono se može poništiti), najviše 150 stvorenih predmeta. Sadržaj se puni isključivo iz `SpawnCatalog` (`data/manifest.json` + `data/blocks.json`); kad GLB model postoji, zamjenjuje privremeni oblik.
- **Tool gun:** modovi weld (zaključani Generic6DOFJoint3D), rope (Generic6DOFJoint3D s linearnim limitom + mesh užeta), hinge (HingeJoint3D), thruster, balloon, resize, freeze, remove. Hologram aktivnog moda iznad zaslona alata.
- **Physics gun:** zraka, hvat na daljinu (PD sila prema točki na zraci), rotacija, guranje/povlačenje po zraci, zamrzavanje.
- **Oružje:** `Firearm` stanje (spremnik, metak u ležištu, zatvarač), `MagazineWell` snap zona s tolerancijom (≤3 cm, ≤20°), zatvarač/pumpa kao SliderJoint3D s limitima, hitscan raycast + kratki tracer, trzaj kao impuls na ruku (jednoručni hvat puške nestabilan), plamen na cijevi, izbačene čahure (pool), prostorni zvuk, brojač metaka na oružju.
- **Neprijatelji:** aktivni ragdoll = animirani kostur (Skeleton3D + AnimationPlayer) + fizički kostur (PhysicalBoneSimulator3D / RigidBody3D dijelovi) čiji jointovi prate lokalne rotacije animacije. Stanja: animiran → posrtanje → pad → ustajanje; smrt = puni ragdoll koji se može uhvatiti i baciti. Zone pogotka (glava ×3, trup, udovi), skidljivi oklop teškog robota. Efekti bez krvi: iskre, krhotine, dim, ulje; plastični komadići i prašina na lutkama.
- **AI:** state machine idle/patrol → uočavanje (line of sight) → približavanje / zaklon (`cover_*`) → uzvraćanje vatre (spori projektili s tragom, mogu se izbjeći) → povlačenje pri oštećenju. NavigationAgent3D.
- **Melee:** šteta = f(relativna brzina udara, masa predmeta), s pragom ispod kojeg nema štete.

### 3.4 Postavke fizike

- `Engine.physics_ticks_per_second` = frekvencija zaslona (72 Hz zadano, 90 Hz opcija); postavlja se pri početku OpenXR sesije i pri promjeni frekvencije.
- Ruke i držani predmeti koriste CCD (`continuous_cd`).
- Slojevi: `environment, player_body, player_hand, held, props, enemy, enemy_ragdoll, projectile, trigger` (`scripts/core/layers.gd`). Tijelo igrača ne sudara se s vlastitim rukama ni s predmetom koji drži; ruke se ne sudaraju međusobno.
- Ograničenja za mobilni CPU: najviše ~6 aktivnih ragdolla istovremeno, spavanje tijela, pooling čahura i efekata.

### 3.5 Podatkovni model (Godot Resource)

- `SpawnableDefinition` (osnova): id, naziv, ikona, kategorija, scena, masa, materijal fizike, tip kolajdera, grab točke.
- `PropDefinition`, `WeaponDefinition` (način paljbe, brzina paljbe, šteta, kapacitet, trzaj, tip punjenja, holster), `EnemyDefinition` (HP, zone, oklop, AI parametri, efekti), `ToolDefinition`.
- `PhysicsMaterialProfile`: PhysicsMaterial + zvuk i efekt udara (metal, drvo, plastika, guma, beton).
- `SpawnCatalog`: popis svih definicija; alat ih generira iz `manifest.json` i uvezenih modela, pa **novi Mint asset ne traži promjenu koda**.

### 3.6 Scene

`main.tscn` (M1: testna soba) → od M4: `hub.tscn` (odabir moda, streljana, vježba penjanja) → `sandbox.tscn` / `arena.tscn`.

---

## 4. Asset pipeline

### 4.1 Mint (svi organski, detaljni i animirani modeli)

1. Izvor istine: `data/manifest.json` (64 asseta: 24 rekvizita, 2 vozila, 12 dijelova oružja, 5 metaka/čahura, 5 komada opreme, 2 dijela ruke, 5 alata, 9 neprijateljskih dijelova). Svaki unos ima prompt, ciljni broj trokuta, stvarne dimenzije u metrima, fiziku, grab točke, milestone, seriju (`batch`), a likovi rig i animacije.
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

4. **Animacije** (Mintov katalog, ID-jevi provjereni 19. 12. 2026.): idle 0, walk 613, run 659, hit reaction 178/179, knockdown 187, paljba u napredovanju 690, paljba u povlačenju 680, paljba iz niskog zaklona 104, čučanj u stranu 623, hod teškog robota 610. Katalog **nema animaciju ustajanja**: ustajanje iz ragdolla radi se proceduralno (opruge zglobova postupno se pojačavaju prema pozi idle). Ciljanje se dodaje proceduralno (`LookAtModifier3D` / IK nad kosturom).
5. **Naknadna obrada:** ako model prelazi `target_triangles`, koristi se `optimize_generated_model` ili `retopologize_generated_model`; konačan broj trokuta provjerava se na preuzetom GLB-u, a decimacija u `tools/asset_tools` samo kao zadnja mjera.
6. **Preuzimanje:** `get_asset_artifact_manifest` / `get_model_animation_artifact_manifest` daju trajne URL-ove (`cdn.mint.gg`); `tools/asset_tools` preuzima datoteke u `models/<kategorija>/`, preskače postojeće i vodi `generation_log.json` (ID-jevi, krediti, trokuti).
7. Oružje se izrađuje u dijelovima (tijelo, zatvarač/pumpa, spremnik, okidač) i sklapa u scenu (`.tscn`) preko točaka pričvršćenja (`assemblies` u manifestu).
8. Ruke igrača: segmentirana robotska ruka (dlan + 15 segmenata prstiju), pa nije potrebno skinning ni rigging prstiju; desna ruka nastaje zrcaljenjem mesha pri uvozu (`scale.x = -1` uz okretanje normala).
9. Autentifikacija ide isključivo preko Mint konektora (OAuth); u projektu, varijablama okruženja i gitu nema ključeva.
10. **Pregled:** nakon svake serije dobivate popis novih asseta s brojem trokuta i sliku svakog modela (render u ovom kontejneru; u igri dodatno testna scena `asset_review.tscn`), uz poveznicu na model u Mintu. Odobravate ili tražite ponovnu izradu.

### 4.2 Spline (okoliš, arhitektura, sučelje)

Specifikacija je u `SPLINE_TODO.md`. Scene gradim izravno u Splineu; GLB izvoz radite Vi i spremate u `spline/`. Do tada se koriste placeholderi s istim nazivima (označeni `TODO`).

### 4.3 Uvoz i obrada u Godotu

- Uvoznik Spline scena (`EditorScenePostImport`): čita prefikse `col_ / cover_ / spawn_ / nav_ / ui_ / grab_` i dodaje statičke kolajdere, navigacijske površine, spawn i cover točke te interaktivne UI elemente; zatim izrađuje navigacijsku mrežu.
- Uvoznik Mint modela: skaliranje na `dimensions_m`, orijentacija (+Z = prednja strana), ETC2/ASTC kompresija, mipmape, LOD, konveksni ili složeni primitivni kolajderi, izrada `SpawnableDefinition` uz scenu.
- Headless uvoz radi u kontejneru (`godot --headless --import`), pa se uvezeni modeli provjeravaju testovima prije builda.

---

## 5. Proračuni performansi (Quest 3S, XR2 Gen 2)

| Stavka | Ograničenje |
|---|---|
| Frekvencija | stabilnih 72 fps (90 Hz opcija) |
| Trokuti | oružje ≤ 10k, neprijatelj ≤ 15k, rekvizit ≤ 5k, scena ≤ 300k vidljivih |
| Draw callovi | < 150 (dijeljeni materijali, MultiMesh za ponavljanje, spajanje statičkog okoliša) |
| Svjetla | bake-ana rasvjeta (LightmapGI) + jedno dinamičko usmjereno svjetlo |
| Teksture | ETC2/ASTC, max 1024², za male predmete 512² |
| Fizika | cilj ≤ 3 ms po koraku; ≤ 6 aktivnih ragdolla; pooling |
| Čestice | ≤ 50 po efektu, ≤ 500 ukupno (GPUParticles3D) |
| Alati | brojač FPS-a u sceni, OVR Metrics Tool (na headsetu), Godot profiler (headless mjerenja fizike) |

---

## 6. Milestonei

Svaki milestone završava headless testovima, buildom APK-a, dostavom APK-a u razgovoru, Vašim testom na headsetu, izvještajem u `docs/reports/Mx.md` i git commitom.

| # | Opseg | Kriterij prihvaćanja |
|---|---|---|
| **M1** | Godot projekt za Quest 3S: OpenXR + Meta vendors, Mobile renderer, Jolt, izvoz APK-a (arm64, min SDK 32), struktura modula, autoload za XR, fizičke ruke (placeholder `TODO`), kocka 1 kg i blok 25 kg (placeholder `TODO`), headless testovi, build skripte, README, `.gitignore`, Git LFS | APK se instalira i pokreće na headsetu; ruke prate kontrolere, ne prolaze kroz pod/zid; kocka se hvata i baca; 72 fps u praznoj sceni |
| **M2** | Fizičko tijelo i lokomocija: kugla + kapsula, glatko kretanje, snap/smooth okret, skok, čučanj (tipka + stvarni), penjanje rukama, vinjeta, izbornik postavki udobnosti | Kretanje bez trzanja na 72 Hz; penjanje na rub od 1,5 m; tijelo se ne zaglavljuje na stepenicama/rampama od 30° |
| **M3** | Mint pipeline (`tools/asset_tools`, render sličica), uvoznik Mint modela (`EditorScenePostImport`), serije B1 i B2 (23 rekvizita + ruke); definicije u katalogu (`SpawnCatalog` resurs) | Svi M3 asseti uvezeni, unutar proračuna trokuta, ispravne mjere i mase; Vaše odobrenje sličica |
| **M4** | Uvoz Spline scena (hub, sandbox, arena, blokovi, UI kit), uvoznik Spline scena, bake navigacijske mreže (NavigationRegion3D), scene Hub/Sandbox/Arena | Kolajderi, spawn/cover točke i navigacijska mreža nastaju automatski iz naziva; ponovni uvoz ne kvari ručne izmjene |
| **M5** | Spawn izbornik na zapešću: kategorije, pregled prije stvaranja, undo, očisti sve | Svaki unos iz kataloga stvara se ispravno; undo vraća zadnjih 50 radnji |
| **M6** | Tool gun (8 modova + hologram), physics gun, vozila (buggy, kolica), serija B3 iz Minta | Konstrukcija od zavarenih dasaka s balonima i potisnicima ponaša se stabilno |
| **M7** | Pištolj s potpunim ručnim punjenjem: izbacivanje spremnika, novi spremnik iz torbice, snap u ležište, povlačenje zatvarača, metak u ležištu, brojač; holsteri (kuk, leđa), pojas | Cijeli ciklus punjenja izvediv bez ijednog gumba osim „magazine release"; vađenje iz holstera posezanjem |
| **M8** | SMG, sačmarica (pumpa, punjenje metak po metak), puška (dvoručni hvat, nestabilan jednoručni) | Sva četiri oružja iz `WeaponDefinition` resursa; nijedno ne traži poseban kod izvan tipa punjenja |
| **M9** | Lutka za vježbu: aktivni ragdoll, zone pogotka, posrtanje/pad/ustajanje, smrt → ragdoll za bacanje, efekti plastike i prašine, melee šteta | Pogodak u glavu ×3; lutka se ustaje nakon pada; mrtva lutka se može podići i baciti |
| **M10** | Borbeni robot: AI state machine, NavigationAgent3D, zakloni, spori projektili, povlačenje | Robot koristi `cover_*` točke, izbjegavanje projektila je moguće; ≥ 4 robota na 72 fps |
| **M11** | Teški robot (skidljivi oklop), dron, Arena: valovi, bodovi, kutije streljiva između valova, lokalni high score | Moguće je odigrati 10 valova; high score se čuva nakon ponovnog pokretanja |
| **M12** | Spremanje/učitavanje gradnji (JSON, export/import), optimizacija za Quest 3S (OVR Metrics, Godot profiler) | 72 fps u Areni s punim valom i u Sandboxu s 150 predmeta; spremanje/učitavanje bez gubitka jointova |

---

## 7. Postupak nakon svakog milestonea

1. Headless testovi (`tools/run_tests.sh`) i build (`tools/build_apk.sh`), provjera loga i sadržaja APK-a.
2. Dostava APK-a kao datoteke u razgovoru (GitHub Releases ova vrsta sesije ne smije izrađivati).
3. Vaš test na headsetu: opis ponašanja, FPS s brojača u sceni, po mogućnosti logcat (filter `godot`).
4. Popravak pogrešaka.
5. Izvještaj `docs/reports/Mx.md`: što radi, što ne radi, izmjerene performanse, otvorena pitanja.
6. Git commit i push.

---

## 8. Rizici i mjere

| Rizik | Mjera |
|---|---|
| Dijelovi oružja iz Minta ne pristaju jedan uz drugi | Stvarne mjere u manifestu, skaliranje pri uvozu, ručno podesive točke pričvršćenja; po potrebi ponovno generiranje samo jednog dijela |
| Kvaliteta riga/animacija; katalog nema ustajanje ni čisto ciljanje | Proceduralno ustajanje iz ragdolla i proceduralno ciljanje (LookAtModifier3D/IK) nad idle/walk; animacije paljbe pušku drže objema rukama, što se za robota s topom na podlaktici korigira IK-om |
| Mint naplaćuje pakete i animacije po cijeni koja se ne vidi unaprijed | Serije po milestoneima, potvrda prije svake serije, praćenje potrošnje u `generation_log.json` |
| Vrlo mali objekti (čahure, okidač) loše se generiraju | Remesh na nizak broj trokuta; rezervno rješenje: jedan zajednički „ammo set" asset razrezan pri uvozu |
| Aktivni ragdoll preskup za mobilni CPU | Ograničenje broja, prijelaz na jeftiniji animirani način na udaljenosti, profiliranje od M9 |
| Nestabilnost jointova (ruke, tool gun konstrukcije) | Omjeri masa ≤ 1:10 u lancima, Jolt velocity/position iteracije (12/4), headless testovi stabilnosti |
| Mjerilo Spline izvoza | Kalibracijska kocka `col_calibration_1m` u svakoj sceni; faktor mjerila računa se automatski |
| Toplinsko prigušivanje Questa | Fiksne CPU/GPU razine, FFR, testovi od 15 min u M12 |
| Nema testa na headsetu iz oblaka | Headless testovi pokrivaju fiziku i logiku; osjećaj (snaga ruku, bacanje) ugađa se prema Vašem opisu nakon svakog builda |

---

## 9. Otvorena pitanja

1. Imate li Android mobitel (instalacija preko ADB aplikacije) ili iPhone (tada samo Meta Developer Dashboard)?
2. Mint: generiranje počinje u M3 (serije B1 i B2), nakon što dodate kredite i potvrdite procjenu troška.
