# Horde Survival — design document

**Working title:** *Horde Survival* (the folder name; renaming is free at any point).
**Status:** draft for owner approval. Nothing may be built until this document is approved.
**Written:** 2026-11-16. **Companion files:** `HANDOFF.md` (the full decision record and every number),
`meta-progression-tuning.xlsx` (live sheets for the shop, rarity, damage, enemy ramp, boss kits, class innates).

This document is the *shape* of the game: what it is, why each part exists, and what a builder needs in order to plan.
Where a number matters it is quoted; where the number is still moving, `HANDOFF.md` is the source of truth and this
document points at it rather than duplicating it.

---

## 1. Intent

**A 15-minute co-op horde survival game where the build you assemble in the run matters more than the build you bought
before it, and where the two multiply instead of competing.**

The owner's brief (m00001): *"I have a game on my PC called 'The Spell Brigade' that I would like to iterate on… create
something similar mechanically and feel wise but make it more my own with some of my own concepts."*

What "similar mechanically and feel wise" means concretely, and what is ours:

| The genre gives us | What we do differently |
|---|---|
| Auto-casting abilities, movement-only input | **Elements are earned, not picked.** No ability is elemental at base; every ability earns its element at level 10. |
| Level-up cards, escalating hordes | **Three strictly separated axes of power:** stats from cards, elements from imbues, behaviour from scrolls. |
| Boss checkpoints in a timed run | **A run is a sealed 15-minute challenge.** Nothing bought mid-run; the shop is a between-runs screen. |
| Class fantasy via ability pools | **Ten classes, ten cards each, three innate slots** — party-wide, numeric, unique — and one of each class per run. |
| Meta progression between runs | **Two gold sinks and an unlock ladder**: 21 stats, then classes gated by quests. |

**Why these choices:** the owner's stated priorities are depth of build (elements combining on abilities), co-op power
fantasy (*"all exp bonuses effect the entire party"*), and run-to-run variety on the same class (*"this keeps each run
unique even on the same class"*). Every rule below serves one of those three.

---

## 2. Goals, non-goals, anti-goals

**Goals**
1. A 15-minute run that a first-time player can finish in some form, with a clear reason to press Play again.
2. Build depth that survives ~40 hours of meta progression without the meta trivialising the run.
3. Co-op is the primary shape (2–4 players); solo is playable and deliberately untuned.
4. Readable at a glance: black-outlined low-poly, and no card whose effect you have to guess.

**Non-goals (v1)**
- Story, voice, cutscenes. No narrative beyond a frame.
- PvP, leaderboards, matchmaking beyond direct invite.
- Mod support, or a data editor for players.
- The four pencilled classes (Druid, Gambler, Spellblade, Hunter) — recorded, not built.

**Anti-goals — these are failure states even if the game technically works**
- **A build that is decided at minute 0.** If the meta shop's power dwarfs the draft, the run stops being a game.
- **Nodes where the correct play is to stand still and wait.** Every second should have a better position.
- **A boss that is a health bar.** If the fight has no named answer to each attack, it is a damage race with steps.
- **A card the player cannot evaluate.** Legibility rules (below) exist to make this a bug, not a preference.
- **Thirty skeletons and a framerate of 20.** The minion maths is bounded; if it is not, the class ships weaker.

---

## 3. Constraints

1. **No code, art, audio or data from *The Spell Brigade*.** It is a Unity IL2CPP build with no readable C# and its
   assets are Bolt Blaster Games' copyright; the Steam licence covers play. This is an original work in the same genre —
   mechanics and feel are not protected, expression is. **This is not negotiable and applies to every future agent.**
2. **Engine: Godot 4.7.2 standard build (GDScript, no .NET)** at `D:\GameDev\bin\godot.cmd`. Owner's call (m00027).
3. **Art:** 3D low-poly, cartoon, black outlines (owner, m00060 — *"borderlands style art, cartoony with black line
   borders"*). One shared humanoid rig; a new enemy is a mesh plus a texture. One master toon+outline shader.
4. **Performance budget is a function of party size.** Bodies are specified at 4-player density: worst case is
   4 players × ~30 minions plus the horde. Instanced rendering, animation LOD, steering + separation only.
5. **Co-op balance is primary.** Solo is playable but untuned, by owner decision (m00588): *"I am not too worried about
   some classes struggling in solo."*
6. **GDScript only.** No C#, no native plugins unless forced. **One sanctioned exception: GodotSteam** for
   release builds' friends-list invites (§11) — development and playtesting run on room codes with no native code.

---

## 4. Approaches considered

### 4.1 Engine — Godot (chosen) vs Unity
Unity would have reused the reference game's ecosystem and the owner's installed tooling; Godot was chosen by the owner
outright (m00027) because the project is an original work and Godot's iteration speed and 2D/3D flexibility fit a solo
builder. **Decided; not reopened.**

### 4.2 Perspective — 2D top-down vs 3D low-poly isometric vs 2.5D
I recommended 2D (cheapest, 400+ bodies, no rigging). The owner chose **3D low-poly with outlines** (m00060). Accepted
cost: density drops from ~400 to ~150–250 bodies, and every enemy needs a mesh and rig. Accepted benefit: silhouette
legibility at 20 m and a look that is not the genre default. **Decided; not reopened.**

### 4.3 Boss content — three structures were priced
- **A. Fully bespoke** — every boss its own kit: 15 minibosses + 9 bosses, ~45+ unique abilities.
- **B. Shared ability pools** — same counts, all abilities from a pool: ~18 abilities, bosses differ by loadout.
- **C. Trimmed** — 3 minibosses + 1 boss per map: ~12 abilities, less variety.

**Owner chose A with a shared tail (m01897):** every boss is distinct, *"each boss could have 3 unique abilities that
set it apart and then 2 generic abilities from a shared pool."* Adopted as: final bosses **3 unique + 2 shared**;
minibosses **1 unique + 2 shared** (the miniboss count is my proposal). **~42 unique authorings plus ~10 shared** —
the largest content line in the game, and affordable only because a boss ability is a data row on an existing emitter
plus a telegraph.

### 4.4 Maps — arena variants (chosen model, unconfirmed by owner)
Arena variants (new layout, new palette, same monsters) would be the cheapest. **The chosen model is three
ecosystems** — same 12 enemy archetypes, different weights, one biased element for elites, one hazard each — because a
map that only changes the wallpaper makes map choice a coin flip. See §9.2. *This is my proposal; the owner has not
confirmed the model and should before build starts on map 2 or 3.*

### 4.5 Imbue content — named combos vs pairwise rules
35 (now 44) hand-written named spells would be the memorable option and cost 44 bespoke behaviours. Chosen: **the
element pairing owns the recipe, not the ability**, so an imbue is a behaviour hybrid applied to the existing ability —
all four slots and every future ability reuse the same table. **Decided.**

---

## 5. The run

**Length:** 15:00 of in-game time. **The game pauses on the level-up screen**, so wall-clock time is longer and the run
clock is honest.

| Time | Event |
|---|---|
| 0:00 | Run starts. Hordes begin immediately; kill rate drives spawn rate. |
| 3:00 / 6:00 / 9:00 / 12:00 | **Scroll objective**: find and complete it for a run-long effect (tier 1). |
| 5:00 | **Miniboss 1** (30 s TTK target). Beating it grants a tier-2 run effect. |
| 10:00 | **Miniboss 2** (30 s). Tier-2 effect. |
| 15:00 | **Final boss** (60 s TTK). |
| 15:00+ | Victory screen; gold banked. |

- **Six run-defining effects per run:** four scrolls, two miniboss rewards.
- **The clock is the difficulty curve.** Spawn rate rises with kill rate (the owner's rule: *"enemies will spawn faster
  if you can kill them faster"*), which makes the run a feedback loop with the boss as its only brake.
- **A run is sealed.** The meta shop is a between-runs screen; nothing bought inside a run can change it.
- **Death:** players go down and can be revived by **any class**, 10 s channel, broken by damage. Unspent gold survives a
  wipe (owner, m01897).

---

## 6. Heroes

**Ten classes**, each with **ten cards**: nine abilities plus exactly one **slot-1 basic** — a **weapon** for
martial/hybrid classes, a **cantrip** for magic ones. A run fills four slots, one of which is the basic.

| | Magic (cantrip) | Hybrid (weapon + support) | Martial (weapon) |
|---|---|---|---|
| Classes | wizard, sorcerer, necromancer, warlock | cleric, paladin | knight, rogue, assassin, ranger |

**Each class carries three innates in three slots** (owner, m00879):
1. **Party-wide effect** — always on, scaled by level: `0.25 + 0.75 × min(1, (L−1)/19)`, i.e. 25% at level 1 → 100% at
   level 20. Ten different axes across ten classes so no two share a party niche.
2. **Numeric self buff** — an **affinity**, a multiplier on one upgrade category's *contribution*, applied once:
   `final = base + (sum of contributions) × affinity`. Never per-source, or shop × cards × scrolls compound.
3. **Unique personal effect** — behaviour, may carry a trade-off (e.g. the knight cannot dodge; the assassin executes
   below 15% HP).

**Starting stats:** baseline 100 per stat, class deltas capped at ±20%, and **every class has one deliberate
weakness**. Full table in `HANDOFF.md` §5.10 and the workbook's `Class bases` sheet.

**Restrictions apply to acquisition, not to effects.** A knight never sees Dodge on a card; sorcerer and assassin never
buy armour — but armour *granted by a paladin* works on them normally.

**Replacement and committing.** A level-up may replace an ability; the new ability arrives at `L − ceil(0.2 × L)`, so
the level and its imbues partly travel. Once a player is happy they press **Finalise build**: no further replacement
cards, though imbues still appear. Autocast means replacing your basic never leaves you unable to act.

---

## 7. The build system

### 7.1 Three axes, strictly separated
| Axis | Source | What it may change |
|---|---|---|
| **Stats** | Level-up cards | Numbers only. Never behaviour. |
| **Elements** | Ability imbue at **level 10** (first), **level 15** (chance of second) | What the ability *does* to whatever it hits |
| **Behaviour** | **Scrolls** (3/6/9/12 objectives, 5:00 and 10:00 minibosses) | Rules of the run — e.g. *"heal for 1% of all crit damage dealt"* |

Nothing new arrives mid-run except cards, imbues and scrolls. The class arrives with you.

### 7.2 Cards and rarity
- Every offered card rolls one of five rarities: **Common ×1, Uncommon ×2, Rare ×3, Legendary ×4, Mythic ×5** on the
  card's magnitude (owner set the ladder linear, m01379).
- Rarity never changes what a card *is*, only how much. Weapons buy affixes instead of magnitude.
- **Luck** is a numeric stat: each point shifts rarity odds and adds +0.5% crit chance (uncapped, but total crit is
  capped at 50%). Base weights 60/25/10/4/1; at ten Luck the Mythic weight roughly doubles.
- Three options per level-up, each rolled independently.

### 7.3 Damage — formula v3
```
C     = char_dps × cadence          char_dps = 5.0 × class Damage / 100
B     = base_1 × (1 + 0.08 (L−1))   levels grow B only
G     = shop Damage + generic damage cards + generic scrolls + class affinity
S     = ability/weapon-named cards + their scrolls

hit   = (C + B) × (1 + G) × (1 + S)
crit  = × (1 + cc(1 + cd)) applied to the finished hit, cc capped at 50%
```
**Within a pool percentages add; between the pools they multiply; crit is a third independent multiplier.** Minions use
Minion Damage and never see G or S. DoT ticks snapshot and never crit.

The multiplicative rule is worth **+83% endgame damage for identical investment** over pooling everything additively, so
enemy HP — not the formula — is re-baselined to compensate.

### 7.4 Elements — eight, and what each is for
Fire (short spreading burn) · Poison (long stacking rot) · Acid (strips armour) · Ice (slows movement and cast) ·
Lightning (chains) · Water (soaks, amplifies lightning/ice, cleanses, heals) · Light (undead damage, burst heal) ·
**Death** (execute, drain, and the key that lets heals touch the undead).

- **35→44 recipes:** 8 base + 8 refined (same element twice) + 28 pairs. A recipe belongs to the pairing, not the
  ability, so every ability and every future element reuses the table.
- **Every player ability is element-neutral at base.** No fireball; a Fireball is an Arcane Bolt you built.
- **Death's three jobs:** makes Damage an *execute* (10% threshold, 25% with double Death, bosses immune); drains a
  capped fraction as healing; and **Death on a heal lets it target undead**, which is how allies heal the necromancer's
  army. Execution thresholds stack additively with diminishing returns: `min(30%, max + 0.5 × others)`.

### 7.5 Stats — 21 of them, purchased outside the run
Damage, Crit Damage, Cast Speed, Ability Size (**area**, not radius), Crit Chance, Luck, Reroll, Banish, Max HP, Armour,
Regen, Move Speed, Dodge, Revive Charges, Pickup Range, Exp Gain, Bounty, Lock, Revive Speed, Revive AoE, Minion Damage.

Shop: **10 levels per stat, linear bonus, exponential cost** in three tiers (utility base 60 / defence 90 / offence 130,
ratio 1.5 per level). **Whole shop 234,618 gold** — roughly 42 hours at ~1,400 gold per run. The shop equalises classes
over time; it does not decide a run.

### 7.6 Legibility laws
1. **Print the delta.** The card face gives the coarse number (`Damage +18%`, `Luck +2`); the hover detail gives the
   absolute value at offer time and the order of operations.
2. **Scope and condition on the same line** (`party`, `self`, `on kill`).
3. **A card whose delta is zero on this character is never offered.** Knight never sees Dodge; a solo player never sees
   Revive cards; a build with no minions never sees Minion Damage.
4. **The shop speaks the same language as a card.**

---

## 8. Enemies and pacing

**Twelve archetypes** (chaser, hunter, caster, bulwark, exploder, and so on), each with palette variants, which is what makes
the horde affordable. **Basic enemies are never elemental.** **Elites** roll one imbue at `min(1, 0.10 × minute)` and a
chance of a second after 10:00; **bosses are hand-authored and always imbued.**

- **Imbued enemies take 50% damage from their own element and are immune to its status** — so a mono-element build meets
  its mirror and the level-15 second imbue is the answer.
- **An elite's signature is at full strength or it is scenery.** A Water elite heals its pack at 100% and cleanses it;
  it becomes a priority target, not a wall.
- **Elemental enemies are legible:** rim, icon, or colour — the player must be able to dodge a fire elite they can see.

**The Tempo Governor.** The game measures **real time-to-kill on actual kills** (never a synthetic dummy), and adapts
enemy HP toward a target that drifts from **1.80 s at 0:00 to 0.90 s at 15:00**, bounded to **×0.60–×1.60** of an
authored HP ramp. Bosses and elites are exempt. It equalises *pace*, never *power*: a support class's buff shows up as
more kills per second, never as more enemy HP. Past the ceiling, difficulty moves to **count**.

**Authored HP ramp** (the baseline the governor corrects): 1.00× at 0:00, 2.20× at 5:00, 5.00× at 10:00, 11.00× at
15:00 against median player damage rising 1.00× → 16.00×, giving a clear speed that climbs to ~1.45× and never spikes.

**Boss TTK:** 30 s for each miniboss, 60 s for the final boss — stored as trash-equivalents (20 / 25 / 67 mobs). Bosses
are sized against the **median** party; a strong party is meant to beat them faster. Enrage valve at 2× target.

---

## 9. Content — maps and bosses

### 9.1 The boss structure (decided)
**3 maps × (5 minibosses + 3 bosses)** = 15 minibosses and 9 bosses, all distinct.
- **Final bosses:** 5 abilities each — **3 unique + 2 from a shared pool**.
- **Minibosses:** 3 abilities each — **1 unique + 2 shared** *(my proposal; the owner specified this shape for bosses)*.
- **Shared pool ~10 abilities**, tiered, chosen so the answer is already in the player's kit: telegraphed line, windup
  grab, radial pulse, ground sigil, slow field, add summon, reflect stance, knockback slam, debuff volley, enrage valve.
- **Fairness law:** telegraph ≥0.6 s, stun ≤1.5 s, root ≤2.0 s, knockback ≤6 m, second CC in 15 s at 50%, third
  immune. Bosses are immune to sustained CC but **staged interrupts cancel their channels**.
- **Content budget:** ~42 unique authorings + ~10 shared. Largest content line in the game.
- **Authoring order:** finish one map completely, then the next. A finished map is a playable slice.

### 9.2 The three maps (proposal, unconfirmed)
| | Map 1 | Map 2 | Map 3 |
|---|---|---|---|
| Role | the teaching map | the disruptive map | the armoured map |
| Archetype weighting | baseline mix | fast, ambush, ranged | armoured, regenerating, stable |
| Elite element bias | Fire, Poison | Ice, Water, Lightning | Acid, Light, Death |
| Hazard | none | terrain that slows movement | timed environmental damage |
| Draft consequence | nothing punishes you | mobility and cleanse matter | armour-strip and burst matter |

Same 12 archetypes in all three; only weights, elite bias, hazard and art change. **Why:** the reason to own three maps
is that they change what a *good draft* looks like. Map choice should be a planning decision, not a coin flip.

---

## 10. Meta progression

**Between runs only.** The hub is the main menu with four tabs:

| Tab | What it does |
|---|---|
| **Play** | Choose map and class (one of each class per run — a draft, not a free-for-all), then start the run. |
| **Shop** | Buy the 21 stats: 10 levels each, 234,618 gold total. Cannot be opened mid-run. |
| **Classes** | Spend gold to unlock a class whose **quest requirement is already met**. |
| **Quests** | The objectives that gate class unlocks. |

**Class unlocks (proposal):** wizard and cleric are unlocked from the start — the two that teach the three card
languages between them. The other eight are **gated by quest first, gold second**, on a flat fee ladder by unlock order
(2,500 → 7,500, **41,000 total**), so no class reads as premium and the quest is the real gate. Shop plus classes =
**275,618 gold**, about **48 hours** at 1,400 gold/run.

**Gold** is per-player and identical in co-op, so the shop is party-size-agnostic. It survives a wipe.

---

## 11. Co-op

- **Levelling is lockstep.** XP is ground pickups; when one player picks up, everyone gets it, so everyone levels
  together. **All Exp bonuses are party-wide and summed** — exp is the only stat with no `self` version.
- **The level-up screen pauses the game** and resumes when all players have picked from their three options; after
  **30 s** an unpicked player gets a **random** upgrade. The random pick may only upgrade an existing ability or take a
  new one into an empty slot — **never a replacement**.
- **Party scaling:** horde count **and** boss HP scale with party size. Because party size also raises levelling speed,
  difficulty must scale slightly *more* than XP or four players end up easier than one.
- **Pickup Range is a team stat:** the largest radius vacuums for everyone. Useful, but a trap if it becomes mandatory.
- **Transport:** **room codes over ENet** during development and playtesting; **Steam friends-list invites** for
  release (GodotSteam, a native GDExtension — the one sanctioned exception to GDScript-only). The networking layer
  is therefore **transport-agnostic**: lobby → session handshake → host-authoritative run. Nothing above the
  handshake may know which one is in use (owner, m01959).
- **Revive:** any class, 10 s channel, broken by damage. Revive Speed is a roster-wide stat (10 s → 5.56 s at +80%).
  The cleric's Rally is a *tempo* purchase, not the only way to revive — which is what stops the party needing a cleric.

---

## 12. What this costs

| Line | Count | Note |
|---|---|---|
| Player abilities | **100** | 10 classes × 10. Built from 10 emitters + `summon_persistent` + `raise_corpse` + `weapon` + `blessing` + `aura`. |
| Elemental recipes | **44** | Owned by the pairing, not the ability. |
| Scrolls | ~20–30 | The behaviour axis; list not yet written. |
| Enemies | **12 archetypes** × palettes | Shared humanoid rig. |
| Elites | archetype × element | Elements on elites only, never basics. |
| Minibosses | **15** | 1 unique ability + 2 shared each. |
| Final bosses | **9** | 3 unique + 2 shared each. |
| Boss abilities | **~42 unique + ~10 shared** | Largest single content line. |
| Maps | **3** | Weighting + one hazard + art each. |
| Meta shop | **21 stats × 10** | 234,618 gold. |
| Classes | **10** (4 pencilled later) | ~275,618 gold to exhaust everything. |

**Vertical slice definition (next milestone):** one map, wizard only, grey-box arena, ~60 outlined enemies, one ability
with all eight imbues, the level-up card screen with face and detail, and a 15-minute clock that reaches 5:00 —
**single-player for the first build, with co-op as phase 2** (owner, m03682, reversing the m01959 two-player slice
after the plan audit found the run loop is written around one player, one build and one ability). Phase 1 proves the
thing writing cannot answer: *does this feel right*, and does the frame budget hold at ~60 outlined enemies. The
net layer is not thrown away: `RoomCode`, `Transport`/`EnetTransport`, `Snapshot`, `SessionModel` and `RunHost` are
built and tested in phase 1 but have **no caller in the shipped single-player build** — phase 2 wires them into a
real two-player flow and is where the pause, lockstep levelling, shared XP and the 30-second auto-pick get proved
in anger. Cost recorded at the reversal: co-op moved out of the first playable by roughly 1–1.5 weeks of work, and
the slice's acceptance test no longer includes a second client.

---

## 13. What is left to the builder

1. **Project structure** in Godot 4.7.2: data-driven resources for elements, abilities, cards, enemies, bosses, maps,
   stats. The design assumes data, not code, for content.
2. **The emitter system** — one behaviour per emitter, with hooks for "on hit / in area / on projectile" that the
   elemental recipes attach to.
3. **The damage pipeline** exactly as §7.3, with the two pools as named categories so every card can be labelled.
4. **The Tempo Governor and spawner** per §8.
5. **Network model for co-op** — not yet chosen; the lockstep-levelling and pause rules constrain it.
6. **Save data**: gold, stat levels, class unlocks, quest progress. Per-player; the shop is global to the profile.

**Open questions a builder must not silently decide** (all in `HANDOFF.md` §6): the map model (§9.2 is my proposal),
the quest list, the scroll list, the 44 recipe names, the warlock's tenth card, the ranger's crit affinity, the dodge
cap, the final networking model, and the shop's global-versus-per-hero scope.

---

## 14. Builder questions — answered

A reviewer read this document cold, as a builder who could not ask questions, and returned ten places where it forced a
guess. Nine are settled below and folded into the design; one needs the owner and is marked.

| # | The question | The answer |
|---|---|---|
| 1 | What does an element do to an ability that never hits anything (barrier, blessing, aura, slow field, pull zone, summon)? | **The schema is `element → {event_kind: effect}`, not `ability → element → effect`.** Five event kinds: `hit`, `heal`, `summon`, `aura_tick`, `barrier_break`. Eight elements × five kinds = **40 possible slots, 18 populated in the slice**, reused by all 100 abilities. An ability's imbue list is *derived*: every element with a non-empty effect for the events it produces. Healing abilities offer Water / Light / Death; summons offer Fire / Poison / Ice / Death; barriers and auras offer Light / Water / Death; anything that deals damage offers all eight. This is law L3 applied to elements: an element that would change nothing is never offered. |
| 2 | What is a scroll objective? | At 3:00 / 6:00 / 9:00 / 12:00 a **scroll reliquary** spawns at a marked point. Reaching it starts a **20 s hold** in a 6 m circle; leaving pauses (does not reset) the timer. Completion offers **2 of 3** tier-1 scrolls in the same draft screen as level-ups. One per party, shared, optional. Host-authoritative timer; one entity; no new UI system. |
| 3 | How do 2–4 players connect? Must the slice be multiplayer? | **Settled (m01959):** room codes over ENet for development and playtesting, **Steam friends-list invites for release**. The slice is **two-player from the start** over a room code, so the pause and lockstep rules are proved before any of them are built on. Transport is abstracted behind a handshake, so only one file changes at release. |
| 4 | Target machine and frame budget? | **1080p, 60 fps floor on a mid-range GPU** (RTX 3060 / RX 6600 class); the dev machine is a 4070, so the pass line is 60 fps with ~4× headroom. Steam Deck is **not** a launch target. Outlines begin as **inverted hull** on skinned meshes (instancing-friendly); if over budget the whole game moves to a **depth/normal edge post-process**, which is one material change rather than a per-asset one. Animation is skeletal with baked LODs past 15 m. |
| 5 | Who authors the content that is counted but never designed? | A real cost, acknowledged. The plan carries an explicit **per-map authoring phase** after that map's arena exists — design, implement and tune a map's 5 minibosses and 3 bosses as a unit. Recipe names, the ~50 generic cards and the 20–30 scrolls are written *during* implementation as a backlog, not before it. Boss abilities are authored in the same data format as player abilities, one map at a time. |
| 6 | How does a 3–4 player party start a run when only two classes are unlocked? | **Duplicates are allowed only when party size exceeds unlocked classes**; otherwise the draft enforces distinct classes. So a four-player launch party can play with two classes unlocked, and distinctness becomes the default as the roster opens. Unlocks are per player; the lobby validates each player against their own unlocks. |
| 7 | Are the 24 bosses bespoke models with their own rigs? | **No bespoke rigs.** All bosses use the **shared humanoid rig**, scaled 1.6–2.2×, with modular silhouette parts (armour, limbs, weapons, horns) and the retargeted animation library. Distinctness is silhouette, scale, palette and the three unique abilities. Heroes follow the same modular rule. |
| 8 | Do minibosses each get a unique ability? | **Yes: 1 unique + 2 shared each.** This supersedes the earlier six-pool/three-pick text in `HANDOFF.md` §5.16, which now carries a superseded note. The shared pool is still the correct vocabulary for the other two. |
| 9 | What pays gold, and is farming the opening the best gold per hour? | Gold = **kill gold (Bounty) + 150 per miniboss + 400 final boss + 250 completion**. No map multiplier. Kill gold scales with the enemy's **minute value**, and the governor holds TTK constant, so a three-minute farm yields roughly a sixth of a full run — the opening is inefficient **by construction**, not by penalty. Target average ~1,400 per run. |
| 10 | What happens on disconnect, mid-run leave, or host quit? | **Host-authoritative session.** A disconnected player's character stands idle and their level-up auto-picks after the 30 s window. **No host migration at launch**; if the host leaves, the run ends for everyone and gold banked so far is kept. No mid-run join. The run is a single serialisable session, not replicated state. |

**What question 1 changed structurally:** the element table is no longer a property of the 44 recipes alone — it is the
source of truth for *which elements an ability can be offered*. That is the difference between 40 authored rules and a
44 × 15 matrix, and it is the reason support and summon classes still get a real element choice rather than a list of
three.

## 15. Decision log

| Date | Decision | By |
|---|---|---|
| m00027 | Godot 4.7.2, GDScript | owner |
| m00060 | 3D low-poly with black outlines | owner |
| m00075 | 15-minute runs; 5:00/10:00 minibosses; 15:00 boss; scroll objectives every 3 min | owner |
| m00088 | No max level; the run can be broken | owner |
| m00452 | Corpse-raised units are permanent; conjured skeletons expire | owner |
| m00552 | Every class can revive, 10 s channel | owner |
| m00588 | Balanced around co-op; solo untuned | owner |
| m00879 | Three innate slots: party-wide, numeric, unique | owner |
| m01557 | Damage pools multiply, not add | owner |
| m01599 | Crit chance capped at 50% total | owner |
| m01656 | Tempo Governor on measured TTK, bounded ×0.60–×1.60 | owner |
| m01693 | Boss TTK 30 s / 30 s / 60 s | owner |
| m01839 | All ten class pools confirmed until playtesting | owner |
| m01864 | Druid, Gambler, Spellblade, Hunter pencilled post-playtest | owner |
| m01885 / m01897 | Shop between runs only; main-menu tabs; gold survives a wipe | owner |
| m01897 | Boss structure A + shared tail: 15 minibosses, 9 bosses | owner |
| m01959 | Room codes for testing, Steam invites for release; slice is 2-player | owner |
