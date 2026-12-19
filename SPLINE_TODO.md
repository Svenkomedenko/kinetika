# SPLINE_TODO — specifikacija okoliša, arhitekture i sučelja

Ovaj dokument točno opisuje sve što nastaje u Splineu: hub, sandbox mapu, arenu, građevne blokove za spawn izbornik i UI kit (izbornik na zapešću, 3D paneli, gumbi, hologrami).

**Tko radi što:** Spline MCP je spojen, pa nakon Vaše potvrde scene gradim izravno u Splineu prema ovom dokumentu. Jedini ručni korak je **izvoz GLB-a** (Export → 3D Files → GLB), jer MCP ne može preuzimati datoteke. Izvezene datoteke spremite u `Assets/_Project/Spline/` pod nazivima iz tablice 1. Do tada Unity koristi placeholder geometriju s istim nazivima objekata (označenu `TODO`).

---

## 1. Datoteke

| Spline datoteka | GLB izvoz | Sadržaj | Proračun trokuta | Materijala |
|---|---|---|---|---|
| Kinetika_Hub | `hub.glb` | Predvorje: odabir moda, streljana, zid za penjanje | ≤ 40k | ≤ 6 |
| Kinetika_Sandbox | `sandbox.glb` | Otvorena mapa za gradnju | ≤ 80k | ≤ 8 |
| Kinetika_Arena | `arena.glb` | Zatvorena arena za valove robota | ≤ 50k | ≤ 6 |
| Kinetika_Blocks | `blocks.glb` | Građevni blokovi za spawn izbornik (zasebni objekti) | ≤ 300 po bloku | 3 |
| Kinetika_UI | `ui_kit.glb` | Izbornik na zapešću, paneli, gumbi, ikone i hologrami | ≤ 15k ukupno | ≤ 4 |

---

## 2. Opća pravila

- **Mjerilo:** 1 m = 100 Spline jedinica. Svaka scena sadrži `col_calibration_1m` (kocka 100×100×100, može biti skrivena ispod poda); uvoznik iz nje računa točan faktor mjerila i potom je briše.
- **Osi:** Y gore, ishodište (0,0,0) na razini poda u središtu scene. Igrač se okreće prema +Z pri ulasku.
- **Hijerarhija:** jedna razina grupa po području (`area_<ime>`), objekti unutar njih. Grupe bez prefiksa uvoznik samo prenosi kao prazne objekte.
- **Geometrija:** jednostavni low-poly oblici, kosine (bevel) najviše 2 segmenta, bez boolean operacija koje ostavljaju tisuće trokuta, bez subdivision površina. Nema nevidljivih lica ispod poda ni unutar zidova.
- **Materijali:** samo osnovni PBR (boja, roughness, metalness, emisija), jer GLB ne prenosi Splineove slojevite efekte (noise, fresnel, glass, matcap). Nazivi `mat_<ime>` prema paleti:

| Materijal | Boja | Uporaba |
|---|---|---|
| `mat_graphite` | #2B2F36 | zidovi, konstrukcija |
| `mat_gunmetal` | #5A6270 | podovi, metalne ploče |
| `mat_offwhite` | #E6E4DD | paneli, zakloni |
| `mat_orange` | #FF7A1A | oznake, rubovi, opasnost |
| `mat_teal_emissive` | #19E3D0 (emisija) | svjetlosne trake, hologrami, aktivni UI |
| `mat_rubber` | #1C1C1E | gumene podloge, ručke |

- **Tekst:** natpise ne modelirati kao 3D tekst. Tekst crta Unity (TextMeshPro) na mjestu praznih objekata `ui_label_*`.
- **Rasvjeta:** svjetla iz Splinea se ne izvoze; rasvjeta se bake-a u Unityju. Svjetlosne trake modelirati kao geometriju s `mat_teal_emissive`.

---

## 3. Konvencija naziva

Format: `<prefiks>[_<prefiks>...]_<područje>_<opis>_<nn>`, samo mala slova, znamenke i podvlake (`snake_case`), `nn` je dvoznamenkasti redni broj.
Prefiksi se mogu ulančati na početku naziva, npr. `col_nav_floor_main_01` = kolajder + površina za NavMesh.

| Prefiks | Značenje u Unityju | Primjer |
|---|---|---|
| `col_` | statički kolajder: `col_box_` → BoxCollider, inače ne-konveksni MeshCollider | `col_wall_north_01`, `col_box_crate_stack_02` |
| `cover_` | točka zaklona za AI. Varijante `cover_low_` (≈1 m, čučanj) i `cover_high_` (≈2 m, stajanje). Lokalna os +Z objekta pokazuje **od** zaklona prema strani na kojoj se AI skriva | `cover_low_arena_c3_01` |
| `spawn_` | točka stvaranja. Druga riječ je tip: `player`, `enemy`, `weapon`, `ammo`, `prop`. Lokalna +Z os je smjer gledanja | `spawn_enemy_robot_gate_n_01`, `spawn_weapon_pistol_01` |
| `nav_` | površina uključena u bake NavMesha | `nav_floor_arena_01`, `nav_ramp_catwalk_e_01` |
| `ui_` | interaktivni 3D UI element. Druga riječ je tip: `button`, `slider`, `panel`, `toggle`, `tab`, `icon`, `label`, `holo` | `ui_button_undo_01` |
| `grab_` | objekt koji igrač može uhvatiti (dinamički Rigidbody) | `grab_block_cube_1m_01` |

Predložena proširenja (potrebna Vaša potvrda):

| Prefiks | Značenje |
|---|---|
| `zone_` | nevidljivi okidač (trigger), npr. portal za odabir moda, granica mape, zona vala | 
| `probe_` | položaj light probe / reflection probe grupe |
| `climb_` | rub ili površina posebno označena za penjanje (dodaje se uz `col_`) |

Spawn i cover točke modeliraju se kao mala piramida (≈20 cm) usmjerena prema +Z; uvoznik uklanja njihov mesh i zadržava samo transformaciju.

---

## 4. Hub (`Kinetika_Hub` → `hub.glb`)

Zatvoreni hangar 30 × 30 m, visina stropa 8 m. Ulaz igrača u središtu južnog dijela.

| Objekt | Dimenzije (Š×V×D, m) | Napomena |
|---|---|---|
| `col_nav_floor_hub_01` | 30 × 0,2 × 30 | `mat_gunmetal`, rubne `mat_orange` trake |
| `col_wall_hub_north_01` … `_west_01` (4) | 30 × 8 × 0,4 | `mat_graphite`, vodoravne teal trake na 3 m |
| `col_ceiling_hub_01` | 30 × 0,3 × 30 | s rešetkastim gredama (dekor, bez kolajdera) |
| `spawn_player_hub_01` | — | (0, 0, −10), gleda prema +Z |
| `area_modes`: `ui_panel_mode_sandbox_01`, `ui_panel_mode_arena_01` | 2 × 2,5 × 0,1 svaki | portali na sjevernom zidu, okvir `mat_orange`, unutrašnjost `mat_teal_emissive` |
| `zone_mode_sandbox_01`, `zone_mode_arena_01` | 2 × 2,5 × 1 | okidači ispred portala |
| `ui_label_mode_sandbox_01`, `ui_label_mode_arena_01` | prazni objekti | iznad portala |
| `area_weapons`: `col_box_weapon_rack_01` | 3 × 1,1 × 0,6 | stol uz istočni zid |
| `spawn_weapon_pistol_01`, `spawn_weapon_smg_01`, `spawn_weapon_shotgun_01`, `spawn_weapon_rifle_01` | — | na stolu, razmak 0,7 m |
| `spawn_ammo_hub_01` | — | kraj stola |
| `area_range`: `col_nav_floor_range_01` | 4 × 0,05 × 15 | traka streljane uz zapadni zid |
| `col_box_range_counter_01` | 4 × 1,1 × 0,5 | pult na početku trake |
| `spawn_enemy_mannequin_range_01` … `_03` | — | na 5, 10 i 15 m |
| `col_wall_range_backstop_01` | 4 × 4 × 0,5 | zaštitni zid na kraju |
| `area_climb`: `col_climb_block_1m_01`, `col_climb_block_1_5m_01`, `col_climb_block_2m_01` | 1,5 × (1 / 1,5 / 2) × 1,5 | vježba penjanja, jugoistočni kut |
| `col_climb_wall_holds_01` | 3 × 4 × 0,3 | zid s rukohvatima (rukohvati ≈ 0,15 × 0,06 × 0,08, razmak 0,5 m) |
| `col_nav_ramp_hub_01` | 2 × 1 × 4 | rampa 15° do platforme |
| `col_nav_platform_hub_01` | 4 × 1 × 4 | platforma uz rampu |

---

## 5. Sandbox mapa (`Kinetika_Sandbox` → `sandbox.glb`)

Otvoreni prostor 120 × 120 m, ograđen zidom. Središnja ploča za gradnju i zone s preprekama.

| Objekt | Dimenzije (Š×V×D, m) | Napomena |
|---|---|---|
| `col_nav_ground_sandbox_01` | 120 × 0,5 × 120 | podijeljen na 4 kvadranta (zbog occlusion cullinga), `mat_gunmetal` s mrežom 1 m (geometrijske trake ili tekstura iz Unityja) |
| `col_wall_boundary_n_01` … `_w_01` (4) | 120 × 4 × 1 | `mat_graphite`, gornji rub `mat_orange` |
| `col_nav_pad_build_01` | 40 × 0,1 × 40 | središnja ploča `mat_offwhite`, oznake na 5 m |
| `spawn_player_sandbox_01` | — | rub ploče, (0, 0, −22) |
| `spawn_prop_sandbox_01` … `_04` | — | uglovi ploče |
| `area_ramps`: `col_nav_ramp_10deg_01`, `col_nav_ramp_20deg_01`, `col_nav_ramp_30deg_01` | 4 × visina prema kutu × 8 | sjeverozapad |
| `col_nav_platform_1m_01`, `_2m_01`, `_4m_01` | 6 × (1 / 2 / 4) × 6 | uz rampe |
| `col_nav_stairs_sandbox_01` | 2 × 2 × 4 | gazište 0,25 m, visina 0,18 m |
| `area_tower`: `col_nav_scaffold_floor_01` … `_03` | 6 × 0,15 × 6 | skela na 3, 6 i 9 m |
| `col_scaffold_frame_01` | 6 × 9 × 6 | stupovi i kosnici (`climb_` na prečkama) |
| `col_climb_scaffold_ladder_01` | 0,5 × 9 × 0,1 | statične ljestve |
| `area_pit`: `col_nav_pit_01` | 10 × 3 (dubina) × 10 | jama s rampom za izlaz |
| `col_climb_ledge_sandbox_01` … `_04` | 4 × (1,2 / 1,6 / 2,0 / 2,4) × 1 | rubovi za vježbu penjanja |
| `area_track`: `col_nav_track_loop_01` | širina 6, opseg ≈ 150 | staza za vozila oko istočnog dijela, s jednim skokom `col_nav_track_jump_01` (6 × 1,2 × 6) |
| `spawn_prop_vehicle_01` | — | početak staze |
| `ui_panel_sandbox_controls_01` | 1,6 × 1 × 0,1 | ploča uz igrača: AI uključeno/isključeno, zamrzni sve |
| `ui_toggle_ai_01`, `ui_toggle_freeze_01`, `ui_button_clear_all_01` | 0,3 × 0,1 × 0,3 | na ploči |
| `zone_boundary_kill_01` | 140 × 10 × 140, ispod tla | vraća pale objekte / igrača |
| `probe_sandbox_grid_01` | prazan objekt | područje light probe mreže |

---

## 6. Arena (`Kinetika_Arena` → `arena.glb`)

Zatvorena arena 40 × 40 m, zidovi 6 m. Simetričan raspored zaklona, dvije povišene staze.

| Objekt | Dimenzije (Š×V×D, m) | Napomena |
|---|---|---|
| `col_nav_floor_arena_01` | 40 × 0,3 × 40 | `mat_gunmetal`, šesterokutni uzorak oznaka |
| `col_wall_arena_n_01` … `_w_01` (4) | 40 × 6 × 0,5 | `mat_graphite` |
| `spawn_player_arena_01` | — | (0, 0, −16), gleda prema +Z |
| `area_gates`: `col_gate_frame_n_01`, `_e_01`, `_w_01`, `_ne_01` | 3 × 3,5 × 0,6 | ulazi robota, `mat_orange` okvir, teal unutrašnjost |
| `spawn_enemy_robot_gate_n_01`, `_e_01`, `_w_01` | — | iza vrata, gledaju prema središtu |
| `spawn_enemy_heavy_gate_ne_01` | — | širi ulaz za teškog robota |
| `spawn_enemy_drone_01` … `_03` | — | na 5 m visine iznad vrata |
| Niski zakloni: `col_box_cover_low_c1_01` … `_c8_01` (8) | 2 × 1 × 0,6 | `mat_offwhite` s `mat_orange` rubom |
| uz svaki: `cover_low_arena_c1_01`, `cover_low_arena_c1_02` … | — | 2 točke po zaklonu (s obje strane), +Z od zaklona |
| Visoki zakloni: `col_box_cover_high_h1_01` … `_h6_01` (6) | 1,2 × 2,2 × 1,2 | stupovi |
| uz svaki: `cover_high_arena_h1_01` … `_04` | — | 4 točke po stupu |
| `area_catwalks`: `col_nav_catwalk_e_01`, `col_nav_catwalk_w_01` | 3 × 0,2 × 20 | na 3 m visine uz istočni i zapadni zid, ograda 1 m |
| `col_nav_ramp_catwalk_e_01`, `_w_01` | 3 × 3 × 10 | rampe ≈ 17° |
| `cover_low_catwalk_e_01` … `_04`, `cover_low_catwalk_w_01` … `_04` | — | iza ograde |
| `spawn_ammo_arena_01` … `_04` | — | kutije streljiva između valova, po jedna u svakom kvadrantu |
| `spawn_weapon_arena_01` … `_04` | — | početni stol uz `spawn_player_arena_01` |
| `ui_panel_scoreboard_01` | 6 × 2 × 0,2 | iznad južnog zida, okrenut prema sjeveru |
| `ui_label_score_01`, `ui_label_wave_01`, `ui_label_highscore_01` | prazni objekti | na ploči |
| `ui_button_start_wave_01` | 0,4 × 0,15 × 0,4 | na stolu kraj igrača |
| `zone_arena_bounds_01` | 40 × 8 × 40 | okidač područja borbe |

---

## 7. Građevni blokovi (`Kinetika_Blocks` → `blocks.glb`)

Svaki blok je zaseban objekt s prefiksom `grab_` i ishodištem u središtu donje plohe. Materijali: `mat_offwhite`, `mat_graphite`, `mat_orange`.

| Objekt | Dimenzije (m) | Masa (kg, upisuje se u definiciju) |
|---|---|---|
| `grab_block_cube_1m_01` | 1 × 1 × 1 | 40 |
| `grab_block_cube_0_5m_01` | 0,5 × 0,5 × 0,5 | 8 |
| `grab_block_plate_2x2_01` | 2 × 0,1 × 2 | 20 |
| `grab_block_plate_1x4_01` | 1 × 0,1 × 4 | 20 |
| `grab_block_wall_2x2_01` | 2 × 2 × 0,2 | 40 |
| `grab_block_wall_window_01` | 2 × 2 × 0,2, otvor 1 × 0,8 | 32 |
| `grab_block_ramp_2x1_01` | 1 × 1 × 2 (klin) | 25 |
| `grab_block_pillar_2m_01` | 0,3 × 2 × 0,3 | 12 |
| `grab_block_beam_3m_01` | 0,2 × 0,2 × 3 | 15 |
| `grab_block_stairs_01` | 1 × 1 × 1,5 (4 gazišta) | 30 |
| `grab_block_arch_01` | 2 × 1,5 × 0,4 | 35 |
| `grab_block_quarter_pipe_01` | 2 × 1 × 1 | 30 |
| `grab_block_platform_4x4_01` | 4 × 0,2 × 4 | 80 |
| `grab_block_cylinder_01` | promjer 0,6 × 1 | 15 |
| `grab_block_sphere_01` | promjer 0,6 | 10 |
| `grab_block_wedge_small_01` | 0,5 × 0,5 × 1 | 5 |

---

## 8. UI kit (`Kinetika_UI` → `ui_kit.glb`)

Svi elementi su ravni, tanki (debljina 5–10 mm) i malih dimenzija jer se prikazuju na zapešću i uz ruke. Aktivna stanja (svjetlija emisija, pomak gumba) radi Unity; Spline isporučuje samo geometriju.

### 8.1 Izbornik na zapešću

| Objekt | Dimenzije (Š×V×D, cm) | Napomena |
|---|---|---|
| `ui_panel_wrist_frame_01` | 24 × 16 × 1 | okvir s zaobljenim kutovima, `mat_graphite`, rub `mat_teal_emissive` |
| `ui_panel_wrist_content_01` | 22 × 11 × 0,5 | podloga za mrežu sadržaja (3 × 3 polja) |
| `ui_tab_props_01`, `ui_tab_blocks_01`, `ui_tab_weapons_01`, `ui_tab_enemies_01`, `ui_tab_vehicles_01`, `ui_tab_tools_01` | 3,4 × 2,2 × 0,8 | kartice kategorija u retku iznad sadržaja |
| `ui_icon_props_01` … `ui_icon_tools_01` (6) | 1,6 × 1,6 × 0,3 | jednostavne ikone na karticama (kutija, kocka, nišan, glava robota, kotač, ključ) |
| `ui_button_slot_01` | 6,5 × 3,2 × 0,8 | jedno polje mreže (Unity ga instancira 9×) |
| `ui_button_undo_01`, `ui_button_clear_all_01`, `ui_button_page_prev_01`, `ui_button_page_next_01` | 4 × 2 × 0,8 | donji red; `clear_all` s `mat_orange` rubom |
| `ui_icon_undo_01`, `ui_icon_clear_01`, `ui_icon_arrow_01` | 1,4 × 1,4 × 0,3 | ikone za gumbe |
| `ui_holo_preview_pedestal_01` | promjer 10 × 1 | postolje za hologramski pregled prije stvaranja |
| `ui_label_wrist_title_01`, `ui_label_slot_01` | prazni objekti | tekst crta Unity |

### 8.2 Hologrami tool guna (prikazuju se iznad zaslona alata)

| Objekt | Dimenzije (cm) | Simbol |
|---|---|---|
| `ui_holo_mode_weld_01` | 5 × 5 × 0,3 | dvije spojene ploče s točkom vara |
| `ui_holo_mode_rope_01` | 5 × 5 × 0,3 | zavojnica užeta |
| `ui_holo_mode_hinge_01` | 5 × 5 × 0,3 | šarka |
| `ui_holo_mode_thruster_01` | 5 × 5 × 0,3 | mlaznica s plamenom |
| `ui_holo_mode_balloon_01` | 5 × 5 × 0,3 | balon |
| `ui_holo_mode_resize_01` | 5 × 5 × 0,3 | dijagonalne strelice |
| `ui_holo_mode_freeze_01` | 5 × 5 × 0,3 | šesterokutni kristal |
| `ui_holo_mode_remove_01` | 5 × 5 × 0,3 | prekrižen kvadrat |
| `ui_holo_ring_01` | promjer 7 × 0,3 | prsten oko simbola |
| `ui_holo_marker_weld_01`, `ui_holo_marker_hinge_01` | 3 × 3 × 3 | oznake na mjestu spoja u svijetu |

### 8.3 Ostali paneli

| Objekt | Dimenzije (cm) | Napomena |
|---|---|---|
| `ui_panel_ammo_counter_01` | 3 × 1,5 × 0,4 | brojač metaka na oružju (broj crta Unity) |
| `ui_panel_player_status_01` | 8 × 3 × 0,5 | zdravlje igrača na unutarnjoj strani zapešća |
| `ui_panel_settings_01` | 40 × 30 × 1 | postavke udobnosti (okret, vinjeta, visina, dominantna ruka) |
| `ui_slider_track_01` | 20 × 1 × 0,4 | staza klizača |
| `ui_slider_knob_01` | 2 × 2 × 1,2 | ručica klizača |
| `ui_toggle_base_01`, `ui_toggle_knob_01` | 4 × 2 × 0,6 / 1,8 × 1,8 × 1 | prekidač |
| `ui_panel_wave_banner_01` | 60 × 15 × 1 | najava vala u Areni |

---

## 9. Kontrolni popis prije izvoza

- [ ] Svi nazivi slijede konvenciju iz poglavlja 3 (bez razmaka, velikih slova i dijakritika).
- [ ] `col_calibration_1m` postoji u svakoj sceni.
- [ ] Proračun trokuta i broj materijala iz tablice 1 poštivan (Spline Performance panel).
- [ ] Nema skrivenih ili dupliciranih objekata koji nisu potrebni.
- [ ] Izvoz kao GLB, bez kamera i svjetala, s primijenjenim transformacijama.
- [ ] Datoteke spremljene u `Assets/_Project/Spline/` pod nazivima `hub.glb`, `sandbox.glb`, `arena.glb`, `blocks.glb`, `ui_kit.glb`.
