# HANDOFF — "The Spell Brigade"-inspired horde survival game

**Written:** 2026-11-16 (Pacific/Auckland)
**Owner:** Clintoris
**Workspace:** `D:\Deepseek Workspaces\horde survival`
**Status:** design conversation in progress. **No product code exists yet and none may be written until the design doc is approved.**

> **MAINTENANCE RULE (owner's standing instruction, m00141):** update this file **every time** a decision,
> mechanic, number, file, or open question changes — in the same turn as the change, not later. Update the
> `Written:` date, add or amend the relevant section, and keep §6 (open questions) honest, including ones
> the owner has now answered. This file is the single source of truth when a conversation runs out of
> context; a future agent should be able to continue from it alone. Never let it drift.

---

## 1. The goal

Build an **original** game in Godot that is mechanically and feel-wise similar to *The Spell Brigade*
(a co-op bullet-heaven / survivors-like with elemental spell crafting), while becoming its own thing
through the owner's concepts.

The owner's opening framing (m00001): *"create something similar mechanically and feel wise but make it
more my own with some of my own concepts."* They initially believed this would build **on the game's code**
and be "moved to Godot" (m00027). That is not what is happening — see §2.

## 2. Hard constraint: no reuse of the original game

The Spell Brigade is installed at `D:\SteamLibrary\steamapps\common\The Spell Brigade`.

- It is a **Unity IL2CPP** build: `GameAssembly.dll` + `TheSpellBrigade_Data`, and **no `Assembly-CSharp.dll`**.
  There is no readable C# to port; "getting the code" would mean native reverse-engineering.
- Its code, art, audio, prefabs and balance data are Bolt Blaster Games' copyrighted work. The owner's
  Steam licence covers **playing** it, not shipping derivatives.
- **Therefore: no decompilation, no extracted assets, no reimplemented proprietary code.** This was
  stated plainly to the owner and accepted; the project is an original work in the same genre.

What *is* legitimate, and what we are doing: studying the genre and the game as a player, then designing
original systems. Mechanics and feel are not protected; specific expression is.

## 3. Environment (verified 2026-11-16)

| Thing | Path / version |
|---|---|
| Godot | **4.7.2 stable, standard build (GDScript, no .NET)** — `D:\GameDev\bin\godot.cmd` → `D:\GameDev\Apps\Godot\Godot_v4.7.2-stable_win64.exe` |
| Blender | **5.2.3 LTS** — `D:\GameDev\bin\blender.cmd` |
| Krita | `D:\GameDev\bin\krita.cmd` (note: `krita --version` opens the GUI and hangs) |
| ImageMagick | `D:\GameDev\bin\magick.cmd` |
| ffmpeg | `D:\GameDev\bin\ffmpeg.cmd` |
| git | `D:\GameDev\Apps\Git\cmd\git.exe`, `git-lfs` present |
| Python (DSH runtime) | `C:\Users\Clintoris\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe` — openpyxl 3.1.5, pandas 3.0.1 |
| LibreOffice | `C:\Program Files\LibreOffice\program\soffice.exe` (used to recalc xlsx formulas) |
| GPU | NVIDIA GeForce RTX 4070 |
| Unity / UE | installed (Unity 6000.6.7f1) but **not used** — owner chose Godot |

`D:\GameDev\Projects\{Godot,Unity,UE5}` exist but are empty placeholders.

## 4. Decisions made (and why)

1. **Engine: Godot 4.7.2, GDScript.** Owner's call (m00027). Standard build, so no C#.
2. **Narrow build: 4 ability slots maximum.** Owner's call (m00045). Chosen over a wide 6–8 slot
   design because the "invest in *this* spell" fantasy dies if you carry eight.
3. **3D low-poly, cel-shaded, Borderlands-style black ink outlines** on characters and environment.
   Owner's call (m00060). Rationale given: outlines are *legibility* in a horde — a black-edged
   silhouette reads at 20 m where smooth shading turns to mush; low-poly toon is also the most
   forgiving look for cheap animation. Cost accepted: on-screen density drops from ~400 bodies (2D)
   to ~150–250.
4. **Run length 15 minutes**, fixed.
5. **Element recipes belong to the element *pairing*, not to the ability.** This is the content-scaling
   decision: 8 base + 8 refined + 28 unordered pairs = **44 recipes** (was 35 at seven elements; Death
   added 9, m01052), and every future ability reuses them for free. Rejected alternative: bespoke named
   spells per ability × pair (~250+ designs). Every element added later costs `2 + (n − 1)` recipes, which
   is the price that keeps this model honest.
6. **Meta shop: 20 stats × 10 levels, linear bonus, exponential cost.** Owner's call (m00094).
   Three cost tiers are *required*, not decoration: with one cost curve the cheapest stat is always
   the correct first buy and every player buys in the same order forever.
7. **Solo first, co-op architected in** — proposed, *not explicitly confirmed by the owner*. The
   engineering rule if adopted: no hardcoded "the player" singleton, every damage source routed
   through one authority, so co-op is not a rewrite later.
8. **Crit is luck, not a stat you can buy your way out of.** Owner's rule (m00180): *"Crits should
   not be consistent just from meta progression, they should still feel lucky when they hit."*
   Meta caps at **+15% crit chance (20% total)**. A crit build is made by **scroll rewards**, never
   by the shop — so crit reads as a spike, never as a reliable DPS pipeline.
9. **Heroes are classes, and each hero owns its own ability pool** (owner, m00225). The player picks a
   hero; that hero starts with **one unique starting ability** and the other three slots are filled
   only from **that hero's** pool. Card language follows the class fantasy. **Paladin and cleric are
   hybrids** (owner, m00259): they cast **support spells** *and* use **weapons for their default
   attacks**, so their pool deliberately mixes both languages. Elemental imbues are identical for
   every class.

| Language | Classes | What their cards are | Default attack |
|---|---|---|---|
| Magic | wizard, sorcerer, necromancer, warlock | spells | **arcane bolt** (shared) |
| Hybrid | paladin, cleric | support spells **and** weapon techniques | weapon |
| Martial | knight, rogue, assassin, ranger | weapon techniques / items | weapon |

10. **There is no hard summon cap — the cap is emergent** (owner, m00394: *"this way the warlock can achieve
    power fantasy of summoning large amounts of demons if the conditions are right"*). Every minion has a
    **duration**; every summon ability has a **cooldown**. The number alive is therefore `duration ÷ cooldown`,
    so cast speed (shorter cooldown) and duration (longer life) both multiply the army. The fantasy is that the
    conditions *can* be met, not that a cap permits it. **This arithmetic governs *conjured* minions only** —
    corpse-raised undead are exempt and permanent (see the permanence bullet below).
    **What keeps the two classes apart is what multiplies the count, not how many they may have:**
    - **Warlock — the build multiplies the swarm.** Demons come from nothing, so count ≈ `cast speed × duration`:
      a stat-stacked warlock grows the army. This makes **Cast Speed a minion stat**.
    - **Necromancer — the wave multiplies the swarm.** Corpse raises need a **corpse**, so that part of the
      count is `kill rate`, not a timer. But **basic skeleton warriors and archers are always available with no
      corpse at all** (owner, m00415), so a lone boss does **not** wall the class — it **downgrades** it: you
      fall back to basics when nothing is dying, and snowball on a wave. The earlier "a boss gives it nothing"
      was a wall; this is a gradient, and it is strictly better — the weakness stays visible without being fatal.
    - **Permanence belongs to tier 2 only** (owner, m00452: *"reanimated dead should last until they are killed
      by enemies, they should not expire"*). **Corpse-raised units never time out** — Reanimate, Risen Husk and
      Bone Colossus persist until something kills them. **Summoned skeletons keep their duration**, because a
      cooldown-only summon with no expiry has *no* bound at all: one cast every 8 seconds for 15 minutes is a
      hundred skeletons. So the two tiers now differ in **resource *and* permanence**:
      *tier 1 — conjured, free, fades; tier 2 — earned, limited by corpses, permanent.*
    - **Raised units are noticeably weaker than what they came from** (same owner message): roughly **40% health
      and 60% damage** of the original, and their fragility *is* the balance mechanism — they are permanent until
      killed, so the wave is supposed to kill them. Permanence plus weakness is a stable equilibrium on average,
      but it has **no mathematical ceiling**: a lucky early game can bank a large army before waves get hard.
      Therefore the bound goes on **admission, not lifetime** — if living minions hit an engineering budget, a
      new raise simply fails (visible, honest) rather than an old one evaporating (which would break this rule).
    **Necromancer summons cannot be healed by allies** (owner, m01004). Skeletons are not living tissue: Mend,
    Hymn of Renewal, Consecration and the Water element simply do not target them, and **re-summoning is the only
    sustain** the army gets. Consequences: (a) an AoE heal aura can no longer keep thirty skeletons alive forever,
    which is the cheapest possible fix to the strongest support–summoner synergy in the game; (b) raised units enter
    at ~40% health and **stay damaged for the rest of their lives**, which reinforces the attrition reading of
    permanence (they are a resource you spend, not an investment you maintain); (c) the cleric's healing budget stays
    on players, where it was always supposed to matter.
    **The two escapes from that rule** (owner, m01052): (i) **a heal imbued with Death** can target undead, so a
    cleric or paladin who spends their level-10 imbue on Death becomes the party's necromancer-support; (ii) **the
    necromancer's own restoration is exempt** — his magic is already the death channel, and in his kit that means
    **Soul Burst**. Both are deliberate costed choices, not free synergy. *Warlock demons are answered in §6 #38:
    they are living flesh and heal normally, so the Death gate is specifically an undeath rule — unless the summoning
    ability is itself imbued with Death, which makes the minions undead (§5.2 point 4, owner m01187).*
    **Corpses are capped even though minions are not**, because only one of the two obeys a rate. Living minions
    are bounded by `cooldown × duration`, but corpses are produced by *kills* and simply pile up, so they are
    inert entities that can clog the frame budget in a big wave. Rule: corpses live ~8 s and a player holds at
    most ~20, oldest replaced. Minions stay uncapped; the corpse *queue* is the bounded one.
    Worked numbers, per summon ability: cooldown 8 s / duration 20 s ≈ **2.5 alive**; +50% cast speed ≈ 3.75;
    +100% duration ≈ 5; both ≈ **7.6** — and four summon abilities stack toward the "army" fantasy. The lever is
    a product, so it grows without ever printing a cap.
    Consequences: **Spell Duration is not one of the 20 shop stats**, so duration scaling lives on ability
    levels, generic cards and scrolls — the summon classes scale through *play* rather than through the shop.
    A generic **Spell Duration** and **Minion Damage** card being added to the card pool is therefore expected.
    Feel guardrail (not a rule): demons must be **cheap and disposable**, or losing twelve of them reads as a
    disaster instead of a wave.
    Performance consequence: with no cap, an extreme build can field dozens of extra bodies on top of the
    150–250 enemies. Rules: minions are **steering + separation only**, never pathfinding; they share an
    instanced renderer and animation LOD; and an **invisible engineering ceiling** (oldest minion expires early)
    protects the frame budget without ever existing as a game rule.
11. **The default attack occupies one of the four slots** (confirmed by owner, m00281; was open). So a
    hero's ceiling is *default attack + 3 earned abilities*, never five things. The starting ability **is**
    the default attack, and magic heroes share the same **Arcane Bolt** — what differs is the pool.
12. **Abilities can be replaced on level-up, in any slot, and the option can be switched off** (owner,
    m00281; all slots confirmed m00320). Once all four slots are full, a level-up card may offer *"replace
    slot N with X"* — **N may be 1**. The player can turn replacement offers off in settings once happy with
    their four — the anti-churn valve.
    **Replacement is not free: it costs 20% of the slot's levels, rounded up** (owner, m00336). New level =
    `L − ceil(0.2 L)`, floor 1. The *level* is what travels, so the *imbues* travel only as far as the gates
    at 10 and 15 allow: swap at level 10–12 and you fall below 10 and must re-earn your first element; swap at
    13–15 and the first imbue survives but the second must be re-earned. Early swaps are cheap (level 4→3,
    nothing at risk); late swaps are a real sacrifice. This replaces my earlier "power travels whole, elements
    travel" model — the owner's version is better because the cost scales with what you are actually spending.
13. **Reviving is a universal action, not a class feature** (owner, m00552: *"every class can revive others by
    standing by their corpse for 10 seconds"*). **10 seconds, everyone, from minute 0.** That single sentence
    shapes the co-op loop more than any ability: reviving costs ten seconds of *not* killing, in the middle of a
    horde, which is exactly where the corpses fall. It also gives the three revive stats in §5.5 a job for the
    whole roster (Revive Speed shortens the channel, Revive AoE presumably widens who can be reached, Revive
    Charges is the revive economy) instead of tying them to one hero.
14. **The cleric's Rally buys *tempo and economy*, not access** (owner, m00552: *"good call… a revive that
    doesn't rely on using a revive slot"*). Since everyone can revive, a cleric that merely revived would be
    redundant; Rally is better because it **skips the 10-second channel and does not spend a revive slot**,
    and pays for that with its own cooldown. So the cleric is not "the class that can revive", it is "the class
    that revives people at full speed in the worst place on the map" — a tempo advantage in a fight where tempo
    is the resource. This is a strictly better identity than exclusive access and removes the risk of a
    mandatory healer.
15. **The game is balanced around co-op** (owner, m00588: *"the game will primarily be balanced around co-op, so I
    am not too worried about some classes struggling in solo"*). Solo stays **playable** — it is still a listed
    mode — but it is **not the tuning target**: a class may be clearly weaker alone and that is accepted, not a
    bug. What this changes in practice: enemy counts/HP and the campaign curve are tuned for a party; the shop's
    gold economy has to make sense per-player in a shared run; and "is this class viable solo" stops being a gate
    on any design. It does **not** license bad solo *bugs* (a support class that cannot kill at all), only
    accepted solo *weakness*.
    **Both coin-flip consequences were decided the same day** (owner, m00626):
    - **Gold is per-player and identical** — everyone earns the full payout, so a friend joining never slows
      anyone down and the **219,884-gold shop tunes party-size-agnostically**. The ~1,400 gold/run → ~40-hour
      estimate therefore stands for any party size, and co-op is neither a tax nor a shortcut.
    - **The horde and the bosses scale with party size — count *and* HP** — so pressure per player stays roughly
      constant. This makes the scaling multiplier a first-class tuning table (later), and it means the
      **performance budget is a party-size function**: four players each running ~30 minions is the worst case,
      so body counts must be specified at 4-player density, not solo density.
16. **The level-up screen pauses the game and is party-synchronised** (owner, m00644). The run clock stops; the
    run resumes only when **all** players have picked from their **3** options, or after a **30-second** window,
    at which point anyone still choosing gets a **random** upgrade. Consequences: the 15:00 timer is *in-game*
    time, not wall clock; the level-up moment is a deliberate breathing beat for the group (and the natural place
    for the "what did you take?" conversation); and the design must survive someone choosing badly at random —
    an auto-pick must never be a trap card, so random picks should prefer **safe** cards (stats, ability levels)
    over commitment cards (replacements, imbues).
17. **XP is sharded as ground pickups, and any pickup credits the whole party** (owner, m00644 + clarification):
    kills drop XP **shards on the floor**; when **any** player picks one up, **every player gains that XP**, so the
    party **levels at the same moment** — which is exactly why the level-up screen can pause and synchronise.
    *"pickup range is still useful… exp bonus is useful too as it will make the exp from pickups give more."*
    Each player's own **Exp Gain** multiplies what they receive, and **card** XP bonuses apply **party-wide**
    (m00644). **Every XP bonus in the game is party-wide and they add up** (owner, m00792: *"the wizard being in the
    party basically means the entire party will level up 20% faster. We are making all exp bonuses effect the entire
    party."*) — shop purchases by any player, cards, and the wizard's innate all feed **one party multiplier**
    applied to every pickup before it enters the shared bar. This **supersedes** the earlier "shop Exp Gain is
    personal" reading.
    Two consequences: **Pickup Range becomes a team-collection stat** (a player with a large radius vacuums for
    everyone, a legitimate co-op role), and **Exp Gain is a presence buff** — a wizard in the party is worth 20%
    levelling speed to everyone, which is the clearest example of a class whose value is partly outside its own
    build.
    This creates the **card `scope` field** (`self` / `party`) — one flag the UI states and the engine honours;
    it is not an XP-only special case.
18. **Each class has its own starting stats and two innate bonuses** (owner, m00701; innates specified m00764). A
    class is therefore pool + stat block + innates. Constraints adopted: deltas within **±20%** of a 100-baseline
    (co-op balance is primary) and **one deliberate weakness per class**. The owner's innates then defined the
    **two shapes**: a **trait** (fixed property — cast range, pickup range) and an **affinity** (a multiplier on
    one **upgrade category**'s contribution — armour, damage, healing/regen, exp). Affinity is the stronger idea:
    no power at minute 0, but it rewrites which upgrades are worth buying, so class identity survives the meta.
    A class may also carry an **exclusion** (knight cannot dodge, and Dodge never appears in its offers). Order of
    operations is fixed: `base + (category total) × affinity`, applied once per category, never per source.
    Frame and table in §5.10; open knock-ons in §6 #24 and #27–#30.

19. **One of each class per run — hero select is a draft** (owner, m00846: *"we will only allow 1 of each class to be
    selected in each run."*). No duplicates, so a four-player party fields four **different** classes out of ten.
    This deletes the duplicate-innate problem before it existed (four wizards = +80% party levelling, four clerics =
    +120% pickup range), and it converts class choice into a **composition** decision: a slot spent on the wizard is
    a slot spent on 20% party levelling speed, and the party has to weigh that against a second damage class.
    Solo is unrestricted. Implication for content: a run now touches at most **four of ten pools** and ~8–12 of the
    100 abilities, so each pool must be self-sufficient rather than dependent on another class being present.

20. **Death is the eighth element — an execute, a small drain, and the key that unlocks undeath for healing** (owner,
    m01052: *"we could add a death element that if added to healing spells would allow the necromancer army to be
    healed by allies, otherwise it can only be healed by the necromancer himself"*; refined m01120: *"death element
    should instantly kill enemies affected by it once they fall under a certain HP%"*). This resolves the
    summon-healing problem with a **player-side choice** instead of an exception: ally heals still skip skeletons by
    default (m01004), but a heal that has been **imbued with Death** can target them. Additions recorded: Death's
    damage identity is **execute (10% threshold, 25% refined; sources stack at max + half of the rest, cap 30%; bosses
    and minibosses immune, no substitute burst) plus a
    capped drain** — never a third DoT; **any source can finish a marked enemy**; the necromancer's own restoration is
    exempt by class (his magic is already the death channel), which in practice means **Soul Burst**, and a Death
    imbue on his kit instead **buffs all his healing by +10% (+25% with double Death)**; refined Death also shares the
    drain with allies. Cost: the recipe count moves **35 → 44** (8 base + 8 refined + 28 pairs). Full table §5.2.

## 5. The design as it stands

### 5.1 Run structure (15:00)

| Clock | Event | Reward |
|---|---|---|
| 0:00 | Drop in, first waves | — |
| 3:00 | Scroll objective | Tier-1 effect (rest of run) |
| 5:00 | Miniboss | Tier-2 effect |
| 6:00 | Scroll objective | Tier-1 effect |
| 9:00 | Scroll objective | Tier-1 effect |
| 10:00 | Miniboss | Tier-2 effect |
| 12:00 | Scroll objective | Tier-1 effect |
| 15:00 | Final boss | Run ends |

Scroll effects must **change how you play**, not add a number — they are the run's story. Six
run-defining effects per run total (4 scrolls + 2 minibosses).

### 5.2 Elements (8, data-driven, extensible — more may be added later, m00042)

| Element | On enemies | On allies | Its job |
|---|---|---|---|
| Fire | Burn DoT, spreads to neighbours | — | Crowd clearing |
| Poison | Long DoT + slight slow, stacks | — | Sustained single target |
| Acid | Melts enemy armour over time | — | Sets up every other element |
| Ice | Slows move + attack speed | — | Control / survival |
| Lightning | Bounces to nearby enemies | — | Scales with density |
| Water | Soaked (amplifies lightning + ice), cleanses | Heal over time | Enabler + sustain |
| Light | Bonus damage vs undead | Burst heal | Anti-undead, panic heal |
| **Death** | **Execute**: damage marks the target; a marked enemy under the threshold dies **instantly** on the next hit. Plus a small **drain** (damage returns health to the caster, capped per cast). No DoT | **Lets the heal reach the unliving** | **Finisher + sustain; the key to undeath** |

**Death is the eighth element and it does three jobs** (owner, m01052 + m01120). All three are the same fiction —
death finishes things, feeds on them, and owns the line between living and unliving:

1. **Execute** (owner, m01120: *"death element should instantly kill enemies affected by it once they fall under a
   certain HP%"*; threshold locked m01136 + m01140: **10% default, 25% on a double-Death / refined imbue**). Damage from a
   Death-imbued ability **marks** the target. A marked enemy that drops below the threshold **dies instantly on the
   next hit from any source** — not just from the caster (owner confirmed, m01165: *"any source finishes a marked
   enemy is right"*). **Thresholds stack additively with diminishing returns** — `max(source) + 0.5 × (all other
   sources)`, capped at **30%** (owner, m01202; formula is a proposal, full table and alternatives in §5.11). **Bosses and minibosses are entirely immune
   to execution** (owner, m01165: *"bosses and minibosses should be immune to execution effects. Otherwise they
   become trivial with the right party"*) — no instant kill, and **no substitute burst**; an execute build simply does
   not shorten a boss fight, it shortens the road *to* it. The kill **counts as a kill** (bounty, corpse, kill-rush
   innates all fire), and removing the last 10% of a fight is worth far more than 10% of the damage — an execute reads
   as a *tempo* stat, and it pairs with Acid (armour shred) and Poison (chip damage into the threshold) rather than
   replacing them.
   - Consequence for the assassin, recorded deliberately: the same immunity governs **Killing Blow** (his 15% unique).
     It executes normal enemies and, versus bosses, only gives its **+100% damage below 15% HP** — a damage bonus is
     not an execution, so the class is not dead weight at 15:00, it just cannot skip the boss.
2. **Sustain.** A fraction of Death damage returns as health to its source (**cap per cast**, e.g. ≤10% of the
   caster's max HP per cast) — otherwise a nova hitting fifty enemies is a full heal every second. This is what
   makes Death the one element a summoner or a squishy caster wants for survival, and it is deliberately small:
   Death is not a third damage-over-time and must not heal like Water. **Refined Death lifts the threshold to 25%
   and shares the drain with nearby allies** — the "much more powerful version" reading of a double imbue. Note the
   curve is deliberately front-loaded: 10% → 25% is a 2.5× jump, which is what a build that spends *two* imbues
   (one of them a level-15 chance) should get.
3. **The key to undeath — and the necromancer's own healing stick.** Death applied to a **healing spell** lets that
   heal target undead — the gate that otherwise keeps the necromancer's army out of reach of ally heals (m01004).
   The element goes on the **heal**, not on the summon, so this is a support-side cost: somebody must spend their
   level-10 imbue on Death to keep a skeleton army alive. **The necromancer's own restoration is exempt** — his magic
   is already the death channel, which in practice means **Soul Burst**. And because he does not need the unlock, his
   Death imbue pays him differently (owner, m01165: *"If the necromancer imbues with death all his heals are buffed by
   10% then 25% with double"*): **any Death imbue on the necromancer's kit buffs all of his healing output by +10%,
   and +25% with a double Death.** Read as a class-level trigger on the *healing output*, not on the one ability — the
   numbers are deliberately the same shape as the execute threshold (10 / 25) so one table explains both, and a
   support-side necromancer is a real build rather than a wasted imbue.
4. **Undeath is contagious** (owner, m01187: *"death imbued summon will count as undead"*). A **summon ability imbued
   with Death produces an undead minion** — it carries the `undead` tag, which means it is (a) **outside ordinary
   heals**, exactly like a skeleton, and only reachable by a Death-imbued heal or the necromancer's own Soul Burst;
   and (b) **takes bonus damage from Light**. For the necromancer this changes nothing — his army is already undead —
   so the real case is the **warlock**: Death on a summon turns his living, party-healable demons into an unliving
   swarm that needs a death healer and fears Light. A real trade: more resilient inside a Death party, alone and
   brittle outside one.
   - Implementation is the same single `undead` flag the minion base type already needed (§5.8), set at spawn from the
     summoning ability's imbue — no special-casing per class.
   - The Light vulnerability needs one decision before the doc: **enemy Light must actually exist** for the downside
     to bite. Recommendation: an undead-hunting enemy family (or Light-wielding caster enemies) appears from the
     mid-run, so the tag is a live risk rather than flavour. Friendly Light from a party member must **not** damage
     the player's own summons — friendly fire on your own build is punishing without teaching anything.

Design fix applied because the original list collapsed: Fire/Poison were both plain DoT, and Water was
strictly worse than Light as a healer. Water got the *soak* enabler role; Fire=short/spreading,
Poison=long/stacking/debuffing. Death was added later (m01052) and slots into the gap nobody occupied —
**damage that pays you back**, plus the undeath gate.

Undead is confirmed as an enemy family; planned later families: constructs, beasts, demons.

**Base healing is not an element.** Hybrid classes (paladin, cleric) have modest **instant restoration**
as support magic (m00259). Water adds a **heal-over-time plus soak**; Light adds **undead damage plus the
strongest burst heal**. One function, three different shapes — so a cleric is not made pointless by the
element that also heals.

### 5.3 Ability progression and imbues

- Ability levels **1→15**.
- **Level 10:** the option to take a **first elemental imbue** appears.
- **Level 15:** a **chance** at a **second** imbue.
- **Replacement costs levels** (owner, m00336): the incoming ability starts at
  `level − ceil(0.2 × level)`, minimum 1. Because imbues are gated by level 10 and 15, and the level travels,
  a swap can drop a slot **below a gate** — the imbue is then re-earned at that gate, not carried. Nothing is
  permanently deleted; it is paid for in tempo.
- Same element twice → **refined** version (much stronger, mono-specialist).
- Two different elements → their behaviours **combined** on the same ability.
- This produces two archetypes from one rule: *specialist* (one overwhelming effect) vs *chimera*
  (wide, weaker) — deliberately kept, it is the game's central build tension.

### 5.4 Levelling

- **Player level = one card pick.** Card pool: ability level · new ability (until 4, **from the selected
  hero's own pool**) · generic character stat card · element imbue (at thresholds) · **replacement**
  (only when all four slots are full *and* replacement offers are switched on).
- **The replacement card must state the exact cost before it is taken** (m00281, m00336), e.g. *"replace
  Arcane Blast with Gravity Well — level 12 → 9, Fire lost, re-earned at level 10."* A card that silently
  downgrades a large investment is the one thing this mechanic may never do.
  Turning replacement offers off is the player's "I'm done tuning" switch; it should be one toggle in the
  level-up screen, not buried in a menu.
- **All four slots are replaceable, including slot 1** (owner's correction, m00320): "this allows players
  more control over their builds." No slot is a locked anchor. My earlier worry — a hero left with nothing to
  do — does not actually apply, because abilities **auto-cast** and the player's agency is *movement*, not
  button presses. There is no dead-input state to protect against. The real cost of swapping out the default
  attack is a lower, slower **damage floor**, and that is a legitimate build decision, not a trap.
- **The starting ability stays in the hero's pool**, so a player who replaced it can take it again later.
  Nothing is permanently lost.
- **No maximum level.** Owner's intent (m00088): reachable ~**60** fully unlocked, up to **200** on
  an exceptional run.
- Fresh account: ~**20** levels per run. So ability level 10 is a real investment and a focused
  player gets roughly one imbue on their first-ever run.
- **Generic character cards** apply to the character, not an ability. Because there is no cap they
  must have **unlimited supply and diminishing returns per stack**, or the numbers eat themselves.

**Co-op levelling is a paused, party-synchronised screen** (owner, m00644):
- **The game pauses on the level-up screen** and resumes only when **every** player has picked from their
  **three** options. So the 15:00 run is *in-game* time — the clock stops while people choose.
- **30-second window.** Anyone who has not picked is given a **random** upgrade. This is the anti-grief valve:
  one player reading every card cannot stall the party, and a disconnected player is resolved rather than
  blocking the run.
- **What the auto-pick may choose is restricted** (owner, m00686): *"random can not hand out a replacement card,
  it can only upgrade existing or pick new if slots are available."* So the auto-pick pool is **ability upgrade
  or new ability when a slot is free** — never a **replacement**, because that would silently downgrade a build
  the player invested in. Implementation chosen: the auto-pick takes a random one of **the same three options that
  player's own screen offered**, skipping any replacement; fallback order when nothing eligible is offered is
  **ability upgrade → new ability (free slot) → generic stat card**. *(Assumed: imbue cards are also excluded,
  since an imbue is a build-shaping commitment — confirm.)*
- **Finalising the build — a lock button on the level-up screen** (owner, m01327: *"During upgrade screens there
  should be a button to click that finalises your build and means no replacement cards will show up anymore."*).
  Pressing it stops that player's drafts from offering **replacement** cards for the rest of the run: no ability
  swaps and no **weapon** swaps either (§5.8b), since a weapon swap is a replacement. Their four slots are set;
  every later card is an **upgrade**, an **imbue**, or a **generic stat card** — and a new ability only in the
  impossible case of an empty slot.
  - **Per player, not per party.** The screen is shared but the build is not; one player locking does not lock the
    others, and the party still waits for everyone to pick.
  - **Only enabled at 4/4.** A slot cannot be locked empty, so the button is dead until all four are filled (for a
    magic class the cantrip counts as slot 1).
  - **Permanent for the run, behind one confirm press.** The screen is already paused, so the confirm costs no time
    — and a misclick at minute four would otherwise delete every remaining decision in the run.
  - **It does not block imbues.** The level-10/15 imbue cards shape the build but are not replacements, so a locked
    build still gets them; they are also the main reason an ability level matters past 15.
  - **Why lock at all.** Removing swaps raises the average quality of everything left in the draft, so locking is
    the *correct* play the moment you are happy — which is exactly when the button is meant to be pressed. It stays
    a real decision only because locking early gives up the chance to fix a bad pick later.
  - **It retires the 20 % arithmetic for that player** (§5.4): say so on the confirm dialog, so a player who locks
    does not keep waiting for a swap card that will never come.
- **XP is sharded onto the floor and shared on pickup, not pooled per player.** Kills drop XP shards; picking one
  up credits **every** player, so the party levels **in lockstep** — the pause-and-synchronise design (§4 #16)
  exists because of this rule, not alongside it. Each player's own Exp Gain scales what *they* receive, so the
  same pickup is worth more to the player who bought the stat.
- **Pickup Range is a team stat.** Because any player's pickup pays everyone, the largest radius in the party
  gathers for the group. That makes "the collector" a real co-op role and gives a utility stat a reason to exist
  beyond convenience — worth watching, because a single player with +60% radius will out-earn three players
  running to gems.
- **XP-bonus upgrades are party-wide, not personal** (owner, m00644: *"In co-op the xp bonus upgrades will also
  effect the entire party, not just the player who selects it. This allows for the power fantasy easier in
  co-op"*). That makes **Exp Gain the one stat that can be given away** — a card the whole team benefits from,
  which is exactly why it is the natural co-op support pick. It also introduces a **card scope** concept:
  every card is `self` or `party`, and the card text must say which (the engine applies the same effect to every
  player in scope, so this is a field, not a special case). The **shop's** Exp Gain stays **personal**.
- **Kill-rate-driven spawns:** kill faster → more spawn → more XP → kill faster. This feedback loop
  *is* the level curve; it is why 200 is possible and why it must stay rare. Guardrails proposed:
  cap the ramp, scale enemy **health** with the clock, pay out mostly in density/XP.

### 5.5 Meta progression shop (permanent)

**TIMING — the shop is a between-runs screen only (owner, m01885: "the meta progression shop I just want to
clarify is available between runs, not during").** It cannot be opened mid-run, including from the paused
level-up screen; a run is a sealed challenge, and the only things that can change it from outside are the
choices made before it started (class, and the stats already bought). Gold earned during a run is therefore
power you spend on the *next* run, which is exactly what makes a bad run recoverable — see #93 for whether
unspent gold survives a death.

**21 stats × 10 levels, linear bonus, exponential cost, ratio 1.5 per level** (level 10 costs 38× level 1).
Three cost tiers by power: **A = utility (base 60)**, **B = defence (base 90)**, **C = offence (base 130)**.

| Stat | Tier | Per level | At 10 |
|---|---|---|---|
| Damage | C | +5% | +50% |
| **Minion Damage** | **C** | **+5%** | **+50%** |
| Critical Damage | C | +10% | +100% |
| Cast Speed | C | +5% | +50% |
| Ability Size | C | +5% **area** | +50% area (radius ×1.225) |
| Critical Chance | C | +1.5% | +15% (20% with base 5%) |
| **Luck** | C | **+1 point** | **+10 points** — governs **card and weapon rarity** (§5.12) and grants crit chance at **+0.5% per point** (10 points = +5%, 30 = +15%; **total crit chance capped at 50%**, m01599) |
| Reroll | C | +1 | +10 |
| Banish | C | +1 | +10 |
| Max HP | B | +6% | +60% |
| Armour | B | +2 flat | +20 |
| Regen | B | +0.5/s | +5.0/s |
| Move Speed | B | +2.5% | +25% |
| Dodge | B | +1.5% | +15% |
| Revive Charges | B | +0.5 | +5 |
| Pickup Range | A | +6% | +60% |
| Exp Gain | A | +5% | +50% |
| Bounty | A | +5% | +50% |
| Lock | A | +1 | +10 |
| Revive Speed | A | +8% | +80% |
| Revive AoE | A | +6% | +60% |

Cost curve per stat (tier base × 1.5^(n-1), rounded):

| Tier | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | Total |
|---|---|---|---|---|---|---|---|---|---|---|---|
| A | 60 | 90 | 135 | 200 | 305 | 455 | 685 | 1025 | 1540 | 2310 | 6,805 |
| B | 90 | 135 | 200 | 305 | 455 | 685 | 1025 | 1540 | 2310 | 3465 | 10,210 |
| C | 130 | 195 | 290 | 440 | 660 | 990 | 1480 | 2225 | 3335 | 5000 | 14,745 |

- **Whole shop ≈ 234,618 gold** for the design's 21 stats (219,884 + Minion Damage's 14,734 at tier C: 130 base, same curve).
- **The shipped shop is the sixteen live rows = 173,414 gold** — computed with the formula the code actually
  runs, `roundi(base × 1.5^level)` (round half up), which gives A 6,801 / B 10,201 / C 14,734 per stat:
  5 × 6,801 (`Exp Gain`, `Bounty`, `Reroll`, `Banish`, `Lock`) + 5 × 10,201 (defence) + 6 × 14,734 (offence).
  The four locked rows (`Pickup Range`, and the revive trio) cost nothing because nothing is behind them yet,
  so the sixteen-row total is the number the run payout is tuned against. The table above quotes the older
  hand-computed curve (6,805 / 10,210 / 14,745, i.e. 219,884 for 21 stats); the shipped code is authoritative
  and the workbook sheet still carries the older arithmetic — regenerate it from the code before the next
  tuning pass. `Reroll`, `Banish` and `Lock` are tier A utility rows, not tier C.
- At 500 gold/run that is 347 runs / **87 hours**; ~1,400 gold/run lands near **31 hours**.
  **Run payout is the dial, not the cost curve.**
- **Minion Damage is its own stat, not a rename of Damage** (owner, m00947): minions scale with Minion Damage and
  **not** with the player's Damage stat, which is what makes it a separate purchase rather than a second name for the
  same thing. It exists so summon classes have their own offence axis and their own shop sink.
- **Ability Size scales AREA** (owner, m00152). +5%/lvl = +50% area at level 10 = **radius ×1.225**,
  not ×1.5. The 5% stays: it keeps parity with Damage's +50%.
- **Damage-type multiplier at full offence tier ≈ 2.85×** over a fresh account (baseline 5% crit,
  +50% crit damage) from Damage +50%, Cast Speed +50%, Crit Chance +15%, Crit Damage +100%.
- Area is a **separate axis**: +50% area is a ×1.5 coverage multiplier (more targets in the circle),
  so the **combined offence ceiling ≈ 4.28×** — and realistically lower, because area saturates once
  a spell already covers the incoming line.
- Guardrails therefore split in two: **damage math under ~3×**, **combined coverage under ~4×**.
- **Cast Speed is also a minion stat** (m00394). Because there is no summon cap and living minions ≈
  `duration ÷ cooldown` (§4 #10), the shop's +50% cast speed is simultaneously +50% army size for a warlock.
  **Spell Duration is deliberately *not* in the shop** — duration comes from ability levels, cards and scrolls,
  so minion scaling is bought with play, not gold.

### 5.6 Progression targets to tune toward (not code)

| Scenario | Target |
|---|---|
| Fresh account, focused | player ~20, one imbue around minute 10 |
| Fresh account, spread | four abilities ~level 5, no imbue |
| Fully unlocked, focused | player ~60, two imbues per ability by minute 12 |

### 5.7 Sources of power — strictly separated (owner's rule, m00204)

This is the cleanest structural rule in the design and it must not be blurred. Three axes, three
sources, no overlap:

| Axis | Sole source | What it may contain | What it must **never** contain |
|---|---|---|---|
| **Stats** | level-up cards | crit chance, crit damage, damage, and the other numeric stats | behaviour, triggers, elements |
| **Elements** | ability imbue at **level 10** (first), **level 15** (chance of second) | fire/water/lightning/poison/acid/ice/light/**death** | any card, scroll, item or drop that grants one |
| **Behaviour** | **scrolls** — 3:00/6:00/9:00/12:00 objectives and 5:00/10:00 minibosses | run-long rules that change *how* you play, e.g. *"heal for 1% of all crit damage dealt"* | new elemental effects |

Consequences that follow directly:
- **No ability is elemental at base** (owner, m00247). There is **no Fireball, no Frost Nova**. Base magic
  is generic arcane (Magic Missile, Arcane Blast, Mana Lance); base martial is plain physical weapon
  technique. The element only arrives at level 10. **A Fireball is not a spell you pick — it is a spell
  you make.**
- **Names must be element-neutral**: an ability may not be named after, or visually themed on, an
  element. Elemental enemies are exempt — the rule governs the player's abilities, not the bestiary.
- **Crit is a lottery stat.** The shop caps at 20%; cards only add numbers; a crit *build* is created
  by a scroll that pays off crits. Until one drops, crit is a spike, not a plan.
- **Elements arrive mid-run, not at minute 0.** The first ~8 minutes are element-free by construction.
- Scrolls may **modify** an elemental effect you already own; they may not **grant** one. This is the
  conservative reading of the rule and should be confirmed (see §6).
- **Death is the one element with a rule that reaches across axes** (m01052) — it changes *who a heal can target*,
  not just what it does. It is still an element (it arrives only by imbue, at level 10/15) and it still cannot be
  granted by a card or scroll; it simply reads a second property of the ability it lands on. Keep that exception
  documented rather than allowing a second one.

**The class is a fourth, pre-run source — and it is not a run axis** (owner, m00701: *"Beyond different abilities
and such I want each class to have a couple innate bonuses and different starting stats."*). The three axes govern
what a **run generates** — cards, imbues, scrolls. The class is chosen **before** the run, is visible on the hero
select, never changes, and is the same every time you play it. So the rule survives intact if stated precisely:
**nothing new arrives mid-run except cards, imbues and scrolls; the class arrives with you.** See §5.10.

### 5.8 Content scope — the honest number

> **STATUS: all 10 class pools are CONFIRMED (owner, m01839) and treated as fixed content until playtesting.**
> They are a draft a player could build from today, not a promise that every number is right. Two bookkeeping
> items survive the lock because they are not pool design: the **warlock is one card over its own ten-card
> rule** and needs a cut (#81, recommend Shadow Step), and the **ranger's crit-chance affinity does nothing
> past the 50% cap** (#86, recommend crit damage x1.2). Neither changes what a class *does*.

- **10 classes × 10 abilities/weapons = 100 abilities** for a full roster (owner, m00354). That is the
  single largest content risk in the project, by an order of magnitude. Add the two minion systems (corpses,
  summons) on top and the warlock/necromancer pair is the most expensive of the ten.
- **How 100 is affordable: ten emitters, built once.** Every ability in the game is one of a small set of
  *behaviours* — projectile, nova, line/pierce, pull-zone, mobility, barrier, placed rune, orbit, slow-field,
  delayed strike. Build those ten systems once and each ability becomes **data plus VFX plus an icon**:
  numbers, a name and a look, not new code. The wizard's ten are literally the ten emitters, which is the
  proof that the vocabulary is complete enough to carry a class.
- **4 slots from a pool of 10 is the right ratio, and it is the reason the meta shop's ~440-run scale works.**
  A run consumes at most 4 of a class's 10, so 60% of the hero is unseen in any given run. That is what makes
  hundreds of runs tolerable instead of repetitive; a pool of 7 would be exhaustible and stale by run 5.
- The **44 elemental recipes are not multiplied by heroes**. A recipe is a behaviour hung off an
  ability's element hooks (on-hit / area / projectile), so a new hero costs *abilities*, never *element
  combinations*. This is why the imbue system has to be built generic.
- Proposal: build **one magic and one hybrid hero first** — recommend **wizard + cleric** = **20 abilities**
  for v1. That pair covers all three languages between them (pure spellcasting, weapon default attacks, support
  pool), so two heroes validate the entire card system. Knight is then cheap and adds nothing new structurally.
- **The ten emitter systems** (build order), each one a reusable behaviour: `projectile`, `nova`, `line`,
  `pull_zone`, `mobility`, `barrier`, `placed_rune`, `orbit`, `slow_field`, `delayed_strike`. Plus the two
  summon systems (`summon_persistent` for warlock, `raise_corpse` for necromancer), and the two support
  systems raised by the cleric brief (m00507): `blessing` (timed buff) and `aura` (persistent radius).
  **14 systems total** carry all 100 abilities — plus exactly **one `weapon` system** (arc, reach, cadence,
  cleave width) shared by every weapon-using class.
- Each hero also needs: starting stats, a silhouette, a card pool, and 1–2 lines of voice/text
  personality. Cheap individually, expensive ×10.
- **Owner's rationale for 10 (m00364): "this keeps each run unique even on the same class."** That is the
  design purpose, not a side effect: run variety comes from *pool depth*, not from roster width, so a player
  who loves the wizard gets a different wizard every time instead of being pushed to another class to find
  novelty. It also means the 4-slot limit is a *feature* — scarcity is what forces a different four.

**Worked example — wizard's ten** (one per emitter, all element-neutral per §5.7):

| Emitter | Ability | Reads as |
|---|---|---|
| projectile | **Arcane Bolt** (default attack) | cheap, always-on single-target filler |
| nova | **Arcane Blast** | radial burst centred on the caster |
| line | **Mana Lance** | piercing shot through a row |
| pull_zone | **Gravity Well** | gathers the horde into one place for the other three |
| mobility | **Blink** | reposition plus a shockwave at the exit point |
| barrier | **Ward** | absorbs damage, the "I can stand still" tool |
| placed_rune | **Sigil** | armed ground trap, rewards kiting through it |
| orbit | **Arcane Orbit** | projectiles circling the caster, passive area denial |
| slow_field | **Time Warp** | dilation zone that buys space |
| delayed_strike | **Meteor** | telegraphed heavy hit at a chosen point |

The ten are deliberately *complementary* rather than ranked: Gravity Well is bad alone and excellent next to
Meteor or Arcane Blast, which is what makes the four-slot choice a build rather than a shopping list.

**Worked example — warlock's ten** (owner's brief, m00379: *"around half demonic summons, and around half
some demonic spell"*). Five summons, five spells, and the split is the identity: the class is **half army,
half enabler**.

| # | Ability | Type | System | Role |
|---|---|---|---|---|
| 1 | **Imp Pack** | summon | `summon_persistent` (chaser ×2) | cheap swarm; two per cast, so it doubles the count |
| 2 | **Hell Hound** | summon | `summon_persistent` (hunter) | fast single-target killer, fragile |
| 3 | **Hellcaster** | summon | `summon_persistent` (caster) | ranged demon that fires from behind you |
| 4 | **Bulwark** | summon | `summon_persistent` (bulwark) | tank that body-blocks and draws aggro |
| 5 | **Rupture Imp** | summon | `summon_persistent` (exploder) | charges and detonates, re-summons on cooldown |
| 6 | **Soul Lance** | spell | `line` | the warlock's own piercing damage |
| 7 | **Hellgate** | spell | `pull_zone` | drags enemies into the pack |
| 8 | **Mark of the Abyss** | spell | `placed_rune` | enemies inside take +damage — multiplies the demons |
| 9 | **Doom** | spell | `delayed_strike` | telegraphed execute for what the pack cannot finish |
| 10 | **Shadow Step** | spell | `mobility` | escape; the warlock has no barrier |

Design read: the **spells exist to serve the demons**, not to compete with them. Mark of the Abyss and Hellgate
are near-worthless alone and excellent beside three bodies, which is exactly the wizard's Gravity Well pattern
applied to a pet class. The warlock's weakness is deliberate: demons are cheap bodies, so a 200-enemy wave
overwhelms them long before a boss does.
**It uses only 5 of the 10 emitters** — classes are not meant to cover the whole vocabulary; if every class used
all ten they would all feel the same.
**Naming** honours §5.7: demonic/abyssal/soul vocabulary is allowed (owner said "demonic"), elemental words
are not — no Fireball, no Brimstone, no Hellfire.

**Minion archetypes are a second shared vocabulary** (like the emitters), five of them: `chaser`, `hunter`,
`caster`, `bulwark`, `exploder`. The **necromancer's raised dead reuse the same five** with weaker stats and a
shorter life, so the two minion classes cost one minion system between them, not two. In code, demons and raised
corpses should share one minion base (owner, target, steering, attack timer) so they never diverge.

**Worked example — necromancer's ten** (owner, m00415). Same 5/5 summon/spell split as the warlock, but the
summons come in **two tiers**, and that tiering is the whole fix for the boss problem:

| # | Ability | Type | System | Role |
|---|---|---|---|---|
| 1 | **Raise Skeleton Warrior** | summon | `summon_persistent` (chaser) | melee basic — **needs no corpse** |
| 2 | **Raise Skeleton Archer** | summon | `summon_persistent` (caster) | ranged basic — **needs no corpse** |
| 3 | **Reanimate** | summon | `summon_persistent` (hunter) | corpse → raises what died; no cooldown, corpse-limited, **permanent until killed** |
| 4 | **Risen Husk** | summon | `summon_persistent` (exploder) | corpse → detonates; corpse-funded crowd clear |
| 5 | **Bone Colossus** | summon | `summon_persistent` (bulwark) | **3 corpses** → one elite tank; the big spend, **permanent until killed** |
| 6 | **Death Bolt** | spell | `projectile` | heavy, slow single-target hit |
| 7 | **Siphoning Beam** | spell | `line` + lifesteal | damage and self-heal in one cast |
| 8 | **Decay Field** | spell | `placed_rune` | ground zone, **caster-independent**: ticks damage on enemies inside it |
| 9 | **Grasping Hands** | spell | `slow_field` | roots and slows; the tool that *makes* corpses |
| 10 | **Soul Burst** | spell | `nova` | burst around the caster, small heal per target hit — **mends the necromancer's own summons** (the exempt self-sustain, m01052) |

Design read: **tier 1 costs nothing, tier 2 costs corpses.** A boss fight runs on skeletons — weaker, but never
zero — while a big wave runs on reanimates and colossi. That is the same "downgrade, not wall" idea in numbers.
The two tiers also differ in **permanence** (owner, m00452): a corpse was a real enemy once, so what you raise
from it **stays until enemies kill it** — no timer, no fade. Conjured skeletons, by contrast, are magic that
lapses, and *must* lapse or a cooldown-only summon has no bound at all (one every 8 s for 15 minutes = a hundred).
So the split is: **free and temporary** vs **earned and permanent**, and a raised unit is deliberately **weaker
than its original** — about 40% health and 60% damage — so the wave being able to kill it is the balance.
The three owner-named spells (Death Bolt, Siphoning Beam, Decay Field) all land on existing emitters: `projectile`,
`line`, `placed_rune`. **Decay Field is caster-independent** (owner, m00440): place it and walk away — it keeps
ticking damage on every **enemy inside it**, regardless of where the necromancer is standing. Its distinction
from Poison is *positional damage vs lingering status*: enemies take damage while they are in the field and stop
the moment they leave, so the lingering damage-over-time **status** stays element-only (§5.7) and a plain zone
tick is not poison.
**Holes on purpose:** no mobility, no barrier, no pull, no delayed strike, no orbit. Its defence is the swarm, so
being surrounded with no bodies up is the worst place a necromancer can be — a watch-item for playtest.

**Worked example — cleric's ten** (owner's brief, m00507: *"almost exclusively a support class… buffs for allies
and a mace as its starting weapon. Mace should have a cleave effect. cleric should heal and buff outside of the
1 weapon"*). One weapon plus **nine** support abilities — the only class whose pool is *not* offensive:

| # | Ability | Kind | System | Role |
|---|---|---|---|---|
| 1 | **Mace** | weapon | `weapon` (cleave arc) | default attack; hits an arc of enemies, not one |
| 2 | **Mend** | heal | instant, ally-target | biggest single heal; self in solo |
| 3 | **Zeal** | buff | `blessing` | +damage and +cast speed — **the class's damage** |
| 4 | **Swiftness** | buff | `blessing` | +move speed, +dodge |
| 5 | **Warding Light** | buff | `barrier` | absorb shield on caster and allies |
| 6 | **Hymn of Renewal** | aura | `aura` | continuous regen for allies in radius |
| 7 | **Sanctuary** | aura | `aura` | allies inside take reduced damage |
| 8 | **Consecration** | ground | `placed_rune` | holy ground: heals allies, chips enemies (the one offensive tool) |
| 9 | **Absolution** | cleanse | `nova`-ish utility | strips burn / poison / chill from allies — the counter to elemental enemies |
| 10 | **Rally** | revive | utility | **skips the 10 s channel** and **spends no revive slot**; the cooldown is its cost |

**The support class is built on the status system, not a new one.** A buff is just a **status with a positive
modifier**, and the game already needs statuses for Burn, Poison and Chill (§5.2). So `blessing` (timed buff) and
`aura` (persistent radius) are the only two new emitters — **14 shared systems**, not 12 — and the buff costs a
tuning row, not a subsystem. Weapons are likewise **one** `weapon` system (arc, reach, cadence, cleave width) shared
by cleric, paladin, knight, rogue, assassin and ranger, rather than six implementations.
**Every buff includes its caster** — and the reason is *not* solo-legality (the game is balanced around co-op,
m00588, §4 #15). It is that a support class whose buffs skip its own body can never kill anything: the cleric's
DPS is Zeal on its own mace, so excluding the caster would delete the class rather than balance it. Self-inclusion
is the cheaper rule to satisfy, and it happens to keep solo *possible* without pretending solo is tuned. In co-op
the same aura becomes stronger by reaching allies: support is a multiplier, not a mode switch.
**Solo is supported but not the balance target** (owner, m00588: *"the game will primarily be balanced around
co-op, so I am not too worried about some classes struggling in solo"*). So the cleric's short-range cleave is a
**solo-only** weakness, not a design flaw to patch — I withdraw the earlier "give it a damage tool" proposal, and
the mace cleave stays the entire offence. Co-op balance is what the numbers are tuned to.
**Rally keeps the same shape:** with no ally in the party it has no target, so the support-only class has **nine
usable abilities in solo, not ten**. Under co-op-primary balance (m00588) that is **accepted, not fixed** — Rally
is a co-op ability and the solo cleric simply draws from nine. If a self-use ever gets added, it is for flavour,
not for balance.

**Worked examples — paladin, knight, rogue (DECIDED — owner confirmed all 10 pools, m01839; revisitable after playtesting).** Same rules as the four above:
nine abilities each, element-neutral names, each class **missing emitters on purpose** so it has a shape, no new
systems. **Slot 1 is a weapon drawn from the shared pool in §5.8b** — the weapon named first below is merely that
class's *starting* weapon, not its only one.

*Paladin — hybrid: one weapon slot, nine support/defence. His innate wants him healing allies (armour stacks only on
heals that restore missing HP), so his kit must contain a real heal.*

| # | Ability | Shape | Emitter | What it does |
|---|---|---|---|---|
| 1 | **Warhammer** | weapon | `weapon` | slow, very wide cleave; his default attack and only damage ability |
| 2 | **Hammerfall** | slam | `delayed_strike` | overhead strike at a point; brief stun + knockback |
| 3 | **Charge** | mobility | `mobility` | dash forward; clipped enemies are shoved ahead of him |
| 4 | **Aegis** | shield | `barrier` | absorb shield on himself or the lowest-health ally |
| 5 | **Hand of the Fallen** | heal | `blessing` | direct heal — **his only heal**, so it is what feeds his innate |
| 6 | **Vow of Vigour** | buff | `blessing` | party +max HP and +armour, 10 s |
| 7 | **Judgement** | pulse | `nova` | shockwave; knockback, no damage scaling |
| 8 | **Warding Ground** | ground | `placed_rune` | allies inside gain armour, enemies inside are slowed |
| 9 | **Unbroken Line** | aura | `aura` | damage reduction, strongest for allies close to him |
| 10 | **Martyr's Vow** | link | `blessing` | he takes a share of damage dealt to allies for 4 s — trade-off: the tank can die of someone else's mistakes |

Missing on purpose: **projectile, line, pull_zone, orbit, slow_field, both summons.** No ranged damage at all — he
closes distance or contributes nothing. That is the price of armour 3 and 95 movement.

*Knight — martial: pure physical frontline, absorb instead of dodge.*

| # | Ability | Shape | Emitter | What it does |
|---|---|---|---|---|
| 1 | **Longsword** | weapon | `weapon` | broad cleave, the default |
| 2 | **Shield Bash** | cone | `nova` | short cone: stun + shove |
| 3 | **Whirl** | spin | `orbit` | blades orbit him for 8 s |
| 4 | **Lunge** | mobility | `mobility` | short charge, **no invulnerability frames** |
| 5 | **Iron Guard** | shield | `barrier` | absorbing stance; his kill-shield stacks faster while held |
| 6 | **Warcry** | aura | `aura` | party +damage and +armour |
| 7 | **Ground Slam** | nova | `nova` | knockback ring around him |
| 8 | **Banner** | ground | `placed_rune` | planted banner: party armour + max HP while it stands |
| 9 | **Crushing Blow** | heavy | `delayed_strike` | one enormous hit, slow wind-up |
| 10 | **Hold the Line** | aura | `aura` | reflects a fraction of damage taken by allies near him |

Missing on purpose: **projectile, line, pull_zone, slow_field, blessing, both summons.** He cannot dodge and has no
ranged answer, so his defence is the absorb cap and his offence is standing still. Simplest class to build, and
deliberately the one whose power spike is invisible (a number, not a new toy).

*Rogue — martial: speed, dodge and money.*

| # | Ability | Shape | Emitter | What it does |
|---|---|---|---|---|
| 1 | **Twin Daggers** | weapon | `weapon` | fast, low per-hit — the crit/on-hit carrier |
| 2 | **Fan of Knives** | spread | `projectile` | five knives in a cone |
| 3 | **Ricochet** | bounce | `projectile` | dagger bounces between enemies, damage falls per bounce |
| 4 | **Dash** | mobility | `mobility` | short dodge-step |
| 5 | **Shadowstep** | mobility | `mobility` | teleport behind the nearest enemy; next hit amplified |
| 6 | **Caltrops** | ground | `placed_rune` | slow + chip damage |
| 7 | **Smoke Bomb** | field | `slow_field` | smoke at his feet; enemies slowed, he gains dodge inside it |
| 8 | **Cutpurse** | aura | `aura` | kills near him drop extra gold — **party bounty**, his economy identity |
| 9 | **Evasion** | buff | `blessing` | self dodge up, allies get a smaller share |
| 10 | **Blade Dance** | spin | `nova` | three-hit spin around him |

Missing on purpose: **line, pull_zone, barrier, delayed_strike, both summons.** No shield: his defence is dodge and
distance, so unavoidable boss damage is the thing that kills him. That is the intended weakness, not a gap to patch.

#**Cantrip accounting fixed before the last three pools** (m01738, correcting drift from m01300). The rule is
**10 cards per class, and slot 1's basic is one of them** — a `weapon` for martial/hybrid, a **cantrip** for
magic. Wizard already satisfied this (Arcane Bolt is its `projectile`). Two pools written earlier did not:
- **Necromancer:** `Death Bolt` is promoted to the slot-1 cantrip. Its ten become 1 cantrip + 5 summons + 4 spells
  (Siphoning Beam, Decay Field, Grasping Hands, Soul Burst) — **no ability is lost**, it is the same ten the owner
  approved, re-labelled.
- **Warlock:** gains a cantrip and therefore has one card too many. Proposed cut: **Shadow Step**. Rationale:
  both summon classes then share the same hole (no mobility, no barrier — the wall of bodies *is* the defence),
  which matches the necromancer's declared holes and gives the pair a single identity. If the owner would rather
  keep Shadow Step, the alternative is to drop one summon and go 4/5 — recorded as **#81**.

**Worked examples — assassin, ranger, sorcerer (DECIDED — owner confirmed all 10 pools, m01839; revisitable after
playtesting). This completes the roster at 10 classes.** Same rules again: nine abilities plus slot 1, element-neutral names, each class missing
emitters on purpose, no new systems.

*Assassin — martial: deletes one thing at a time. **Owner's spec (m01762): one weapon slot, one dash, one blink
strike that backstabs, one whirlwind of blades that surrounds him and grants bonus dodge while active**, then the
rest filled to type.*

| # | Ability | Shape | Emitter | What it does |
|---|---|---|---|---|
| 1 | **Dagger** | weapon | `weapon` | fastest cadence, narrowest arc, lowest per-hit; the crit carrier |
| 2 | **Ghost Step** | dash | `mobility` | the **one dash**: short, fast, no damage — escape and repositioning only |
| 3 | **Backstab** | blink strike | `mobility` + damage | teleports **behind** the target within 8 m and strikes: heavy damage, **always a critical** because it comes from behind. A kill refunds half the cooldown |
| 4 | **Bladestorm** | whirlwind | `orbit` + self-status | blades circle him at 1.2 m for 6 s, damaging everything near; while active he has **+15% dodge**. The class's defensive button |
| 5 | **Assassinate** | heavy | `delayed_strike` | 0.6 s wind-up on one target, enormous single hit; **refunds its cooldown if it kills**; **every kill it lands permanently raises its own base damage for the rest of the run** (+0.5% of `base_1` each, m01807) |
| 6 | **Garrote** | wire | `line` (2 m) | short, narrow line: high damage to the first body and a **1 s root** — the tool that sets up Backstab |
| 7 | **Thousand Cuts** | spin | `nova` | rapid multi-hit around him, tiny per hit — **the kill-rush feeder** |
| 8 | **Killer's Focus** | buff | `blessing` | 8 s: +crit damage and **+5 points of execution threshold** — one source, so it stacks under the §5.11 rule |
| 9 | **Death's Ledger** | aura | `aura` | enemies under 25% HP near him take +20% from all sources — the execute aura |
| 10 | **Shadow Twin** | decoy | `summon_persistent` (chaser) | a double that mirrors his attack at 35% for 6 s and pulls a share of aggro; **scales with his damage, never Minion Damage** |

Missing on purpose: **projectile, pull_zone, barrier, slow_field, raise_corpse.** No ranged answer at all and no
shield — his defence is dodge inside Bladestorm, untargetability, and killing things before they swing. **No
self-sourced armour** (#30), so a draft that ignores defence produces the squishiest character in the game,
deliberately.
**Assassinate's kill-stacks are the ability's own growth curve** (owner, m01807: *"can you also have it grant a
small permanent base damage bonus for each kill it generates"*). Rule:
`B = base_1 x (1 + 0.08 (L-1) + 0.005 x K)` where **K = kills this ability has landed this run** — so the bonus is
**additive with the level multiplier**, exactly the way levels grow it, and it feeds `B` rather than `G` or `S`
(§5.14: it is base damage, so both pools still multiply it). "Permanent" is read as **for the rest of the run**,
matching the necromancer's Soul Harvest and the game's rule that only gold and shop levels outlive a run.
- **Per kill, +0.5% of `base_1`.** At L10 (1.72) the multipliers read: 25 kills 1.845, 50 kills 1.97, 100 kills
  2.22, 200 kills 2.72 — so it is worth roughly **six free ability levels per 100 kills**, and 100 kills in a
  single-target execute is a real commitment, not a freebie.
- **The loop is deliberate and the risk is named:** the cooldown refund means kills beget casts, and casts beget
  kills. In a dense wave that is the snowball the owner asked for; at the final boss there are no kills to land,
  so the stack freezes exactly when the fight is hardest. **Watch-item:** if a typical run passes ~250 kills, this
  becomes the strongest single-ability scaling in the game — the lever is the 0.5% rate, not a cap.
- **Stacks belong to the ability instance, not the hero.** Replacing Assassinate discards them (alongside the 20%
  level loss); re-taking it starts at zero. That is what makes committing to it a decision rather than free growth.
- **It is not a new power source.** §5.7's three axes are unchanged — this is the ability's own base curve, the
  same class of thing as its levels, and it arrives with the ability rather than from a card, imbue or scroll.
- **Legibility:** the ability's own card/panel must print `Kills: 118 -> +59% base`. Under §5.13 that is a delta on
  the detail layer; the face shows the current multiplier, not the rule.

**Overlap resolved with the rogue:** the rogue's **Shadowstep** is a pure reposition (small, one amplified hit);
the assassin's **Backstab** is a *damage ability* that happens to move him. Same emitter, different job — the
rogue uses it to escape, the assassin uses it to open. If they still read too similarly in playtest, the rogue's
is the one to change, because the owner named the assassin's explicitly.

*Ranger — martial: distance, marks and ground. The party's second support, by multiplying a marked target.*

| # | Ability | Shape | Emitter | What it does |
|---|---|---|---|---|
| 1 | **Longbow** | weapon | `weapon` | ranged default; single target, pierces one body |
| 2 | **Aimed Shot** | shot | `projectile` | 0.8 s draw, long range, high damage, pierces a line of bodies |
| 3 | **Volley** | spread | `nova` | fan of arrows in a cone — the horde answer |
| 4 | **Piercing Shot** | beam | `line` | arrow through an entire row at full damage |
| 5 | **Rain of Arrows** | zone | `delayed_strike` | telegraphed barrage at a point; the tool for a clumped wave |
| 6 | **Snare Trap** | trap | `placed_rune` | armed ground: roots the first enemy through it for 1.5 s |
| 7 | **Barbed Net** | control | `slow_field` | thrown net: area slow + a brief root, no damage |
| 8 | **Backstep** | mobility | `mobility` | hop backwards with a short move-speed kick |
| 9 | **Camouflage** | buff | `blessing` | 4 s stealth: enemies drop targeting, next shot +crit damage |
| 10 | **Hunting Grounds** | aura | `aura` | allies in radius deal +damage to **marked** targets — his innate, made into a place |

Missing on purpose: **pull_zone, barrier, orbit, both summons.** Nothing defends him in melee and nothing pulls
enemies off him: the ranger's answer to being reached is Backstep, and if that is on cooldown he dies. That is
the trade for being the only class that fights from outside the swarm.

*Sorcerer — magic: the most damage per second in the game and the least ability to survive it.*

| # | Ability | Shape | Emitter | What it does |
|---|---|---|---|---|
| 1 | **Arcane Dart** | cantrip | `projectile` | cheap, fast, spammable; every cast is another Overcharge roll |
| 2 | **Discharge** | burst | `nova` | radial arcane blast, short range, high damage |
| 3 | **Force Lance** | beam | `line` | piercing line, the long-range option |
| 4 | **Cataclysm** | heavy | `delayed_strike` | 1.5 s telegraph, the largest single hit in the roster, long cooldown |
| 5 | **Rift Step** | mobility | `mobility` | blink; leaves a damaging tear at both ends |
| 6 | **Double Vision** | buff | `blessing` | 6 s: **every cast fires twice, guaranteed** — Overcharge made certain at the cost of a slot |
| 7 | **Orbiting Orbs** | orbit | `orbit` | three orbs that fire on their own timers; damage while he repositions |
| 8 | **Charged Ground** | rune | `placed_rune` | armed ground that detonates for heavy area damage after a delay |
| 9 | **Mana Font** | aura | `aura` | allies in radius gain **+cast speed** — the sorcerer is the party's rate amplifier |
| 10 | **Fracture** | field | `slow_field` | space warps: enemies slowed and taking damage over time while inside |

Missing on purpose: **pull_zone, barrier, both summons, weapon.** No armour (#30) *and* no barrier *and* no
sustained CC — his only defensive tool is Rift Step, so one bad blink is a death. Mana Font is the reason he is
still welcome in a party: with no defence of his own, his contribution is making everyone else cast faster.

**Roster is complete and internally consistent:** 10 classes x 10 cards = 100, of which 6 are weapons (paladin,
knight, rogue, assassin, ranger, cleric) and 4 are cantrips (wizard, sorcerer, necromancer, warlock). Emitter
coverage is deliberately uneven — wizard uses all ten, the assassin uses seven and has no ranged answer.

## 5.8b Slot 1 is the basic slot — weapons are a pool, not a fixed identity

**Owner (m01300):** *"That is great. I like the idea of all martial classes only having 1 weapon slot. Though I think
they should have a potential pool of possible weapons that can show up. So basically during a run the player might want
to upgrade the weapon to something else, and then draft 3 abilities beside the weapon slot."*

**The invariant, restated:** every class offers **10 cards**, and **exactly one of them is slot 1's basic**. For
martial and hybrid classes that basic is a **weapon**; for magic classes it is a **cantrip** (the wizard's Arcane Bolt
is the cantrip, not a "spell"). The other three slots are always abilities. That keeps the 4/10 rule from m00364 and
makes the magic/martial split a matter of *what sits in slot 1*, not a different slot count.

**Weapons are one shared pool with per-class allowlists, not six parallel weapon systems.** The `weapon` emitter
already carries arc, reach, cadence, cleave width and damage profile (§5.8), so a new weapon is a data row plus a mesh
— the same cost as an ability, with no new subsystem. Sharing the pool means the *object* is authored once (a spear is
a spear whether a knight or a ranger holds it) while the **allowlist** keeps class identity intact: a knight cannot
draw a bow, a rogue cannot draw a greatsword, a cleric cannot draw throwing knives.

| Weapon | Shape | Allowlist |
|---|---|---|
| **Sword** | balanced one-handed arc | knight, paladin, rogue |
| **Greatsword** | slow, very wide | knight |
| **Spear** | long thrust, narrow, reaches through the front rank | knight, ranger |
| **Warhammer** | slowest, widest cleave | paladin, knight |
| **Mace** | heavy arc, cleave, the cleric's identity weapon | cleric, paladin |
| **Dagger** | fastest, smallest arc | rogue, assassin |
| **Throwing knives** | ranged, short arc, fast | rogue, ranger |
| **Bow** | ranged, slow, single-target | ranger |
| **Crossbow** | ranged, very slow, punches through | ranger |
| **Javelin** | ranged, mid arc, sticks and slows | ranger, knight |

**Swapping is a card, and it costs the same as swapping an ability** — `new level = L − ceil(0.2 × L)`, floor 1
(§5.4). The owner's "upgrade the weapon to something else" therefore has two distinct acts inside it, and both must
exist:
- **Upgrade** — the normal ability-level card, making the weapon in hand stronger.
- **Swap** — a card offering a *different* weapon from the allowlist, at the reduced level. Because imbues gate at 10
  and 15, a swap at 10–12 loses the first imbue and re-earns it; a swap at 13–15 keeps the first and re-earns the
  second. Same arithmetic as the ability rules, printed on the card.

**A weapon swap must be a real choice, so weapon cards are rare and shape-distinct.** A weapon card only appears if
the offered weapon plays *differently* (ranged vs melee, wide vs narrow, fast vs slow) — never "+5% damage to the same
arc", which is an upgrade wearing a swap's clothes. Draft weight ~10% of cards, so the weapon slot stays an
opportunity rather than diluting the ability pool: with 9 abilities plus 3 weapons in the pool, an unweighted draft
would spend a quarter of every level-up screen on the least interesting decision in the run.

**Content maths after this ruling.** 10 cards per class = 9 abilities + the basic pool. Six weapon-capable classes
(cleric, paladin, knight, rogue, assassin, ranger) draw from the 10-weapon pool; four magic classes get **2–3
cantrips** each (~10 cantrips) so slot 1 has a choice there too. Total authored: **94 abilities + 10 weapons + ~10
cantrips**, against 100 abilities before — content-neutral, and the 10 weapons are shared rather than counted per
class.

**Open after this ruling:** how many weapons each class may draw (allowlist is currently 2–4); whether a hybrid's
weapon pool and a martial's are the *same* pool with different allowlists (recommended yes — a mace is a mace); whether
cantrips may ever be swapped into a martial class through a scroll (recommended no — slot 1's *kind* is a class
property).

#**Pencilled future classes (owner, m01864) — recorded, deliberately NOT designed yet.**

The owner named four classes to add **after the first playtest**: *"Druid, Gambler, Spellblade, and Hunter. We won't
work on them now, but add them to the handoff file and once we have done our first playtest we will add them."*
They are **not** part of the 100-card roster and must not be counted in launch or vertical-slice scope.

| Class | Pencilled concept | The question that has to be answered before it is real |
|---|---|---|
| **Druid** | nature caster; shapeshift and/or beast summons | What stops it being a second necromancer/warlock? A **shapeshift form** is behaviour no other class has — likely the answer, and it costs a second body rig. |
| **Gambler** | cards, coins, dice; a class that plays the run's own systems | It has to manipulate **rarity, rerolls or Luck** — the only systems no class touches. Risk: a meta-class that only works once those systems are deep. |
| **Spellblade** | hybrid that fights with a weapon *and* casts | Paladin and cleric are already hybrid, so the difference must be **damage**: a hybrid whose spells and weapon feed each other, not support. |
| **Hunter** | ranged physical with a persistent pet | Ranger already owns ranged-plus-traps, so the **pet has to be the identity** — the class is two bodies, a control problem the ranger deliberately dodges. |

Consequence recorded: the eventual roster is **14 classes x 10 cards = 140**, and each added class costs a language
slot, ten cards, three innates, a base-stat row and — for Druid and Hunter — a second body. **None of that is scoped
for v1.** Order after playtest is undecided; the two cheapest are Gambler (cards only, no new body) and Spellblade
(reuses the weapon emitter and the hybrid language).

## 5.9 Reviving (universal, not a class feature)

**Every class revives by standing by a corpse for 10 seconds** (owner, m00552). Base 10 s, no ability needed, from
minute 0. The cost is the whole mechanic: ten seconds is most of a wave, spent standing still in the horde that
just killed your friend. That is where the game's best co-op decision lives — *do we hold the ground and pay ten
seconds, or do we keep moving and let them sit?*

The three revive stats (§5.5) are therefore roster-wide, not cleric-only:

| Stat | Reads as | Base → max (level 10) |
|---|---|---|
| Revive Speed | shortens the 10 s channel | 10 s → **5.56 s** at +80% |
| Revive AoE | how many / how far corpses can be reached | 10 s channel still applies |
| Revive Charges | the revive economy — what a revive spends | base 1 → **+5** |

**Co-op economics are settled** (m00626): every player is paid the **same full gold payout**, so the shop's
~40-hour scale is independent of party size, and the horde/bosses scale **count and HP** with the party.

**Definitions still to pin down** (§6 #17): whose charge is spent when you revive someone, whether the channel
breaks on damage, and exactly what Revive AoE widens. All three matter for tuning, none of them are invented here.

### 5.10 Class identity — starting stats and innate bonuses (owner, m00701)

Owner's rule: *"Beyond different abilities and such I want each class to have a couple innate bonuses and
different starting stats."* So a class is three things: **its ten-ability pool** (§5.8), **its starting stat
block**, and **three innate bonuses — one of each kind** (owner, m00879: a party-wide effect, a numeric buff, and a
unique personal effect). The pool is variety; the stats and innates are identity.

**Design rules for the stat block**
- Deltas are **±20% maximum** from a shared baseline, because co-op balance is primary (§4 #14). No class may be
  unplayable, and no class may be strictly better.
- **Every class has one deliberate weakness**, not just smaller numbers. This is the same principle as the emitter
  gaps (§5.8): the knight is slow, the rogue is fragile, the cleric barely does damage, the wizard has the
  smallest health pool. Identity is what a class *lacks*.
- Deltas are on the stat names the shop already uses (§5.5), so the player's existing vocabulary carries over.

**Working baseline (100/100):** Max HP 100 · Armour 0 · Move speed 100 · Ability damage 100 · Cast speed 100 ·
Crit 5% · Regen 0/s.

| Class | HP | Armour | Move | Damage | Cast speed | Crit | Regen | Deliberate weakness |
|---|---|---|---|---|---|---|---|---|
| Wizard | 90 | 0 | 100 | 105 | 105 | 5% | 0 | smallest health pool |
| Cleric | 110 | 1 | 95 | 80 | 100 | 5% | 0.3 | lowest damage in the game |
| Paladin | 125 | 3 | 95 | 95 | 95 | 5% | 0.2 | slow, needs the front line |
| Knight | 140 | 4 | 90 | 115 | 90 | 5% | 0 | slowest class; **cannot dodge** |
| Rogue | 85 | 0 | 115 | 110 | 110 | 5% | 0 | most fragile |
| Assassin | 85 | 0 | 110 | 120 | 100 | 10% | 0 | no defensive stat — **no self-sourced armour** (ally buffs still work) |
| Ranger | 95 | 1 | 105 | 105 | 105 | 5% | 0 | none — the "safe" pick |
| Sorcerer | 95 | 0 | 100 | 95 | 115 | 5% | 0 | lowest health among casters — **no self-sourced armour** |
| Necromancer | 105 | 1 | 95 | 90 | 95 | 5% | 0.2 | slow start, needs kills before it works |
| Warlock | 100 | 1 | 100 | 100 | 95 | 5% | 0.2 | summons are the defence, not the body |

**How the shop interacts with these numbers (needs one confirmation — §6 #24).** Two options:
- **Multiplicative on the class base** (shop +50% damage → wizard 157.5, cleric 120): the class ratio is preserved
  forever, so a 25% gap stays a 25% gap at max meta.
- **Additive on the shared baseline** (shop +50 → wizard 155, cleric 130): the gap **shrinks** with meta, so the
  shop converges the roster. I recommend this one — the meta shop should be the long-term equaliser, classes the
  short-term choice — and it keeps the tuning maths simple because the shop bonus is a party-wide constant.

**Innate bonuses — two shapes, not one** (owner's actual innates, m00764)

The owner's choices replaced my invented behavioural innates (Arcane Recursion, Overload, Martyr's Grip, Faith
Amplified, Hold the Line, Unbroken are **retracted**). The owner then fixed the structure exactly (**m00879**):
**every class has three innates, one of each kind** —

| Slot | Kind | Scope | Rule |
|---|---|---|---|
| 1 | **Party-wide effect** | everyone | always on, no positioning requirement, small magnitude (≤~10%) — the reason a class is worth its draft slot even to the other players |
| 2 | **Numeric buff** | self | a multiplier on one **upgrade category** ("affinity"), so it changes *which* upgrades are worth buying rather than adding power at minute 0 |
| 3 | **Unique personal effect** | self | the class's one behavioural signature — one line, may carry a trade-off (the knight's inability to dodge lives here) |

This is a better frame than "two innates of any kind", because the three slots each answer a different question:
**why bring me**, **what do I buy**, and **what can only I do**. It also gives the hero-select screen exactly three
scannable lines per class.

**Order of operations is mandatory** or the multipliers eat the game:
`final = base + (sum of all contributions in that category) × affinity`, applied **once per category** — never
per-source-compounded, or shop × cards × scrolls in the same stat multiply into nonsense.

| Class | 1 · Party-wide | 2 · Numeric (self) | 3 · Unique personal |
|---|---|---|---|
| Wizard | **+20% party Exp Gain** | cast range ×1.25 *(placeholder value)* | **Arcane Recursion** — every 5th cast of the same ability +60% |
| Cleric | **Pickup ×1.3** — shared pickups make one radius party-wide | healing + regen upgrades ×1.2 | **Martyr's Grip** — revives 25% faster; the ally raised gains +20% damage for 10 s |
| Paladin | **party +2 armour** | armour upgrades ×1.2 | heals that restore missing HP grant **+5 armour 10 s, cap 10** |
| Knight | **party +5% max HP** | damage upgrades ×1.2 | **+2 absorb per kill, cap 30**; **cannot dodge** |
| Sorcerer | **party +1 Reroll** | cast speed upgrades ×1.2 | **Overcharge** — 15% chance any cast fires twice |
| Necromancer | **party +10% Bounty** | ability size upgrades ×1.2 | **Soul Harvest** — minion kills grant +1% ability damage for the run, cap +30% |
| Warlock | **party +8% damage to enemies above 50% HP** | max HP upgrades ×1.2 | **Pact Price** — your demons explode for 80% damage when they die |
| Rogue | **party +10% Move Speed** | dodge upgrades ×1.2 | **Slippery** — being hit grants +20% move speed and +15% damage for 3 s, 2 stacks |
| Assassin | **party: each kill grants +5% party damage for 5 s, cap +15%** | crit damage upgrades ×1.2 | **Killing Blow** — enemies below 15% HP are executed; bosses instead take +100% below 15%; stacks with Death thresholds at `max + 0.5 × others`, cap 30% (§5.11) |
| Ranger | **party +15% Revive Speed** | crit chance upgrades ×1.2 | **Mark the Prey** — your hits mark; marked enemies take +10% from all sources |

**Locked in full (owner, m00931)** — all ten classes, all three slots. The first four rows began as the owner's own
suggestions; the rest were my proposals and were accepted without edits. The ten party-wide effects deliberately sit
on **ten different axes** — exp, pickup, armour, max HP, reroll, gold, burst damage, kill-rush damage, move speed,
revive speed — so no two classes compete for the same party niche.

**Flat traits are allowed in the numeric slot** — the owner kept both wizard cast range and cleric pickup range, so
"a number that is always true" is the slot's job, not "a multiplier on one purchase category" (§6 #33 closed by
m00904). An affinity is still the *preferred* shape where the class has an obvious purchase identity.

**Two knock-ons this locks in:** the knight's dodge exclusion requires **per-class filtering** of the shop and card
pool; and **Martyr's Grip makes revive speed interact with an innate**, so revive speed can no longer be treated as a
plain percentage of a fixed 10 s (§5.9).

**Party-wide innates scale with the owner's class level (owner, m00966)** — they are not flat from minute 0.

```
scale(L) = 0.25 + 0.75 × MIN(1, (L − 1) / 19)      // 25% of full value at level 1 → 100% at level 20
party_value = full_value × scale(L)
```

| Level | Scale | Wizard +Exp | Paladin +Armour | Knight +MaxHP | Sorcerer rerolls | Ranger +Revive |
|---|---|---|---|---|---|---|
| 1 | 25% | +5% | +0.5 | +1.25% | 0 | +3.75% |
| 5 | 40.8% | +8.2% | +0.82 | +2.0% | 0 | +6.1% |
| 10 | 60.5% | +12.1% | +1.21 | +3.0% | 1 | +9.1% |
| 15 | 80.3% | +16.1% | +1.61 | +4.0% | 1 | +12.0% |
| 20 | 100% | +20% | +2 | +5% | 1 | +15% |

- **Only the party-wide slot scales.** Numeric affinities already grow through the purchases they multiply, and
  uniques are behaviour with their own caps — scaling those too would be double-dipping.
- **Full value lands at level 20 on purpose:** that is the level a run reaches with no meta unlocked, so a fresh
  account never sees a finished aura and progression is what completes it. It also sits *after* the level-10 imbue,
  so the aura does not stack a completed party buff onto the run's first big power spike.
- **Discrete counts round to the nearest whole, minimum 0** — the sorcerer's +1 party Reroll therefore actually
  appears around level 8, which is the intended "slow" reading of a count-based aura.
- **Armour is excluded for the sorcerer and assassin — as a *self*-acquisition block, not a blanket ban** (owner,
  m00976, refined m01034: *"allow the sorcerer and assassin to receive armor from allies, but have no way to get it
  themselves"*). The general mechanism is an **excluded-stat list per class** (knight `Dodge`; sorcerer and assassin
  `Armour`) that filters **what that player can obtain for themselves**: shop rows, level-up cards, and any scroll or
  item that would grant it. **Ally-granted armour passes through** — the paladin's party armour aura lands on them
  normally, and so would any future ability that buffs an ally's armour. Read it as "they do not wear armour"; it is
  not "armour does nothing to them".
  - Why this is the better rule: it keeps the class weakness (solo, they have no mitigation route at all) while
    making **co-op composition** the solution, which is exactly the co-op-primary framing the balance already uses.
    It also stops the paladin's aura from being dead weight in half the possible parties.
  - Their survivability therefore comes from elsewhere: assassin's dodge (15% at max shop), sorcerer's range, and in
    co-op, a paladin.

**Exp is the one stat with no `self` version** (owner, m00792): every Exp Gain source — shop, card, class innate —
is summed into one **party multiplier** and applied to every pickup before it enters the shared bar. "The wizard
being in the party basically means the entire party will level up 20% faster." So a class can contribute value by
**existing**, which is a genuinely different kind of class bonus from anything else here.

**Innate values are tuning data, not design commitments** (owner, m00819): caps, multipliers and stack sizes live in
the class definition so they can be moved after the first playtest without touching code. The caps in the table are
today's numbers, not laws.

**Class selection is a draft, not a pick list** (owner, m00846): **one of each class per run**, so a four-player party
fields four different classes and the select screen greys out what is already taken. Because abilities auto-cast and
exp is shared, the party's *composition* is the only strategic conversation players actually have at the start of a
run — the draft is where it happens. Solo is unrestricted.

**Four consequences that need decisions (§6 #27–#30):**
1. **Cast range is not one of the twenty stats.** Proposal: every ability carries its own `range`, separate from
   Ability Size (which is **area**), and the wizard multiplies it. Range and size are then orthogonal — projectile
   distance versus blast radius — and the shop keeps its twenty.
2. ~~**Lockstep levelling makes a personal Exp Gain meaningless.**~~ **Answered (m00792): all Exp bonuses are
   party-wide and summed into one multiplier**, so a personal multiplier never existed to be meaningless. The
   "party average" proposal is withdrawn. Tuning consequence to remember: party size raises **both** threat and
   levelling speed, so the co-op difficulty multiplier should scale slightly **more** than the XP multiplier or
   four players end up easier than one.
3. ~~**Both stacking innates can run away.**~~ **Capped as proposed (owner, m00819).** Paladin: stacks only on heals
   that actually **restore missing HP**, capped at **10 stacks (+50 armour)**. Knight: damage shield capped at
   **30 stacks (60 absorb)**. Both are **playtest-tunable values**, not design commitments — the owner's words were
   "it can always be adjusted again after playtesting", so they live in the class tuning data, not in code.
   The caps also have a nice side effect: 60 absorb is roughly what 30 kills buys in a horde, so the knight's cap is
   a *soft* ceiling that mostly binds when he is safe — which is exactly when it is least needed.
4. **The Dodge exclusion makes the shop per-class filtered** — purchases are global, minus the stats a class
   forbids. That partially answers the old "shop global or per-hero" question: **global with per-class exclusions**.

### 5.11 Execution stacking, and enemies with elements

#### Execution thresholds stack — additively, with diminishing returns (owner, m01202; **formula is a proposal for review**)

The owner's words: *"the execution bonuses should be additive but with diminishing returns, I am not sure the best formula
for that, but if you can draft up something for you to review."* The old rule ("highest source wins") is retracted.

**Recommended formula — "strongest counts full, the rest count half":**

```
T_eff = MIN( T_cap , max(source thresholds) + 0.5 × (sum of all other source thresholds) )
T_cap = 30%
```

Worked cases (assassin Killing Blow = 15%, Death = 10% / 25% refined):

| Sources on one damage event | Sum of "others" | Raw | Clamped |
|---|---|---|---|
| Death 10 | — | 10 | **10%** |
| Killing Blow 15 | — | 15 | **15%** |
| Refined Death 25 | — | 25 | **25%** |
| Death 10 + Killing Blow 15 | 10 | 20 | **20%** |
| Two Death imbues 10 + 10 | 10 | 15 | **15%** |
| Two Death 10+10 + Killing Blow 15 | 20 | 25 | **25%** |
| Refined Death 25 + Killing Blow 15 | 15 | 32.5 | **30%** (cap) |
| Refined 25 + KB 15 + Death 10 | 25 | 37.5 | **30%** (cap) |

Why this shape rather than the alternatives:
- **It is explainable on a card**: *"25% execute — plus half of your other execute sources."* A player can compute it.
- **It is order-independent.** The "geometric decay" alternative (`T1 + T2/2 + T3/4`, largest first) gives different
  answers for the same set of sources depending on which is largest, and gets awkward at three sources.
- **It is bounded by construction.** Four sources of 10% give 25%, not 40%; the cap then stops the exotic cases. Without
  a bound, "additive" means a four-execute party deletes half of every wave at 15%.
- **Diminishing returns start at the second source, not the first**, so a single big execute still feels like the
  thing you built for.

Rejected: probabilistic combination `T_cap × (1 − ∏(1 − Tᵢ/T_cap))` — smoother and arguably better maths, but nobody
can predict its output, and the shop already asks players to do arithmetic.

Still to decide: **the cap value** (30% recommended; 25% if executions feel too common by playtest) and whether the
**half-share applies to the class execute** (assassin's Killing Blow counting half means an assassin with Death deals
25% not 30% — recommended: yes, all sources are equal citizens except the largest).

#### Enemies get elements too (owner, m01202)

The bestiary reads the same element table as the player, in tiers:

| Enemy tier | Imbues |
|---|---|
| **Basic** | **none**, ever — the horde is the noise floor, not a puzzle |
| **Elite** | **1 imbue**; chance ramps **10% at minute 1, 20% at 2, 30% at 3 …** i.e. `min(1, 0.10 × minute)` |
| **Elite past 10:00** | **always at least 1** (the ramp reaches 100% at minute 10 by construction), and **can roll a second** |
| **Miniboss / final boss** | always imbued, hand-authored rather than rolled |

`imbue_chance(minute) = MIN(1, 0.10 × minute)` — the owner's exact ramp, and it is self-consistent: the minute-10
guarantee is not a separate rule, it is what the ramp equals at ten.

**Double imbue past 10:00** (proposed, needs a number): `double_chance = CLAMP(0.10 × (minute − 9), 0, 0.50)` →
10% at 10:00, 20% at 11:00 … capped at 50% from 14:00. A refined (double-same) or combined (double-different) elite
therefore reads as the late-run escalation, and the same imbue system produces both, exactly as it does for players.

**Design consequences, all of which need to be in the doc:**
- **Legibility is mandatory**: an imbued elite must be identifiable at a glance (element-coloured outline/rim plus an
  icon by the health bar). The player cannot dodge a fire elite they cannot see. This is the single biggest UI cost of
  the feature.
- **Symmetry is the cheap route but it produces new monsters.** A Water elite heals its pack; a Light elite hurts the
  necromancer's army; an Acid elite shreds the party's armour; a Death elite drains. These are *interesting* rather
  than broken **as long as they are visible and killable first** — that is what turns an elite from "a big basic" into
  a priority target. **Enemy Water heals its own pack at FULL (100%) effectiveness** (owner, m01275: *"Making them weak
  healers doesn't make them a priority"*). A half-strength healer is a nuisance you walk past; a full-strength one is a
  target you must kill first, and the difference between those two is the entire point of the elite. It also **cleanses
  the pack** on the same rule as the player's Water, so a DoT build has to remove it or watch its damage get erased —
  the elite is a hard counter to a playstyle, telegraphed clearly enough to deserve being called a counter.
  - Tuning note for playtest: if a full-strength healer makes a pack unkillable, the lever is the **pack size** and the
    **elite's own health**, not the heal percentage. Weakening the heal converts a priority target back into scenery.
- **The player's own elements are resisted by the same element** (owner, m01263: *"enemies resist and are immune to
  effects of their own element"*). An imbued enemy takes **50% damage from its own element** and is **immune to that
  element's status** (no Burn on a fire elite, no Chill on an ice elite, no Soak on a water elite). This is what turns
  enemy imbues into a threat rather than loot, and it is the reason a level-15 second imbue is worth having: a fire-only
  build that meets a fire elite has to switch damage types or spend the fight at half output.
- **Players are exempt from execution**: an enemy Death elite **drains** but does not execute a player below 10% HP.
  Instant-killing a player at 8% health has no counterplay and no readable moment. (Consistent with bosses being immune
  to the player's executes — the rule is *execution is for the horde*.)
- **Enemy Death does raise the stakes of the undead tag**: a Light elite is the answer to a Death-imbued warlock swarm,
  which retroactively closes the gap noted in §5.2 point 4 — the downside of undeath now has a face.

### 5.12 Rarities — five tiers on every card and weapon

**Owner (m01349):** *"all cards and weapons should have upgrades show up of different rarities. Common, uncommon,
rare, legendary, and mythic. Common will give a small buff, mythic will give a giant buff. Can you draw up a number
chart with base chance of each showing up and an example stat to show the effect of rarities? Luck will be the stat
that governs chances of items showing up. Luck will also have a smaller secondary effect on critical strike chance."*

**What rarity does:** it multiplies the **magnitude** of the card, it does not change what the card is. A Common Damage
card and a Mythic Damage card are the same choice at different sizes, so the player never has to learn a second card
vocabulary. Each of the three options on a level-up screen rolls its **own** rarity, so a screen can be C/C/M.

**Luck is a NUMBER, not a percentage** (owner, m01406: *"Luck stat needs to be numeric and not a %"*). Luck is a
**count of points**, on the same footing as Reroll or Lock: the shop sells **+1 per level — 10 levels, 10 points
max** — level-up cards add +1/+1/+2/+2/+3 by rarity (its own discrete ladder, §5.12 below), and scrolls may add more.
It is never displayed as a percentage because it is not a percentage of anything; it is how many lucky things you are
carrying.

**Chance model.** Each rarity has a base weight; Luck raises the weight of the rarer tiers and the five weights are
normalised. `weight_r = base_r × (1 + Luck × k_r)`, with **`k` per Luck point `= {Common 0, Uncommon 0.05, Rare 0.10,
Legendary 0.16, Mythic 0.24}`**. Common's `k` is **zero on purpose**: Common is the remainder, so Luck can only ever
take share *from* Common, never invent it.

| Rarity | Base chance | Luck 5 | Luck 10 (shop max) | Luck 15 | Luck 20 | Luck 25 | Luck 30 |
|---|---|---|---|---|---|---|---|
| Common | 60.0% | 51.9% | 45.7% | 40.8% | 36.9% | 33.7% | 30.9% |
| Uncommon | 25.0% | 27.0% | 28.6% | 29.8% | 30.8% | 31.6% | 32.2% |
| Rare | 10.0% | 13.0% | 15.2% | 17.0% | 18.5% | 19.6% | 20.6% |
| Legendary | 4.0% | 6.2% | 7.9% | 9.3% | 10.3% | 11.2% | 12.0% |
| Mythic | 1.0% | 1.9% | 2.6% | 3.1% | 3.6% | 3.9% | 4.2% |

Expected hits **per 100 option rolls** (a ~50-level run is roughly 150 rolls, 3 per level-up):

| | Luck 0 | Luck 10 | Luck 20 | Luck 30 |
|---|---|---|---|---|
| Mythic | 1.0 | 2.6 | 3.6 | 4.2 |
| Legendary | 4.0 | 7.9 | 10.3 | 12.0 |
| Rare or better | 15.0 | 25.7 | 32.3 | 36.8 |

Read that as: the shop's full Luck track **more than doubles Mythic** (1% → 2.6%) and lifts "rare or better" from 15 to
26 in 100 rolls, without flooding the screen. A Luck-stacked run at 30 points sits at **4.2% Mythic, 1 in 24**. The
curve is deliberately shallow because rarity is a *bonus* axis — if luck could make Mythic common, Luck would stop
being a choice and become a tax.

**Magnitude — corrected to a linear ladder by the owner (m01379: *"common x1 is good. uncommon should be 2, rare should
be 3, legendary 4, and mythic 5"*).** Rarity multiplier on the card's base value: **C ×1, U ×2, R ×3, L ×4, M ×5**.
Base card values sit at roughly **1.2× one shop level** of the same stat, so a Common card is a little better than a
permanent upgrade — the run is the season, the shop is the career.

| Rarity | Multiplier | Damage card | Crit chance card | Max HP card | Armour card |
|---|---|---|---|---|---|
| Common | ×1 | +6% | +1.8% | +7.2% | +2 |
| Uncommon | ×2 | +12% | +3.6% | +14.4% | +4 |
| Rare | ×3 | +18% | +5.4% | +21.6% | +6 |
| Legendary | ×4 | +24% | +7.2% | +28.8% | +8 |
| Mythic | ×5 | +30% | +9% | +36% | +10 |

**Why linear beat the original geometric curve (×1/1.6/2.6/4.2/7).** The old table had a *higher ceiling and a lower
average*: a Mythic was worth eight shop levels and the average card was ×1.50. The ladder now gives an **average card of
×1.61** — more total power — while the top **drops from ×7 to ×5**, which shrinks the gap between a lucky and an
unlucky run. Since the whole point of rarity is to make a lucky run *feel* different rather than to *decide* it, the
flatter curve is the better trade: the mythic is now a 6-shop-level jackpot instead of a 8-shop-level one, and every
card below it got bigger. At shop-max Luck (10 points) the expected multiplier only moves ×1.61 → ×1.79, so Luck stays
a modest, readable nudge rather than a mandatory purchase.
Percentages round to 0.1. **Discrete stats are on their own ladder: Reroll, Banish, Lock, Revive Charges — and Luck
itself, now that it is a number — give C +1 / U +1 / R +2 / L +2 / M +3.** A ×5 Reroll card would be +5 rerolls, which
turns every future level-up screen into a mulligan; those stats are throttles, not magnitudes, and linear scaling is
wrong for them even after the ladder went linear.

**Ability cards also carry rarity, where rarity = levels gained on the same 1–5 ladder:** C +1, U +2, R +3, L +4,
M +5, clamped at the level 15 cap (so a Mythic ability card late is mostly wasted, which is correct — it is the worst
place to spend luck). A screen offering "Arcane Blast +5" is a genuine spike and worth the 1%.

**Weapons:** rarity buys **affixes**, not just numbers — C plain; U 1 minor affix; R 2 minor affixes; L 2 minor + 1
unique effect; M 3 minor + 2 unique effects. This is what makes a weapon swap tempting at any level (§5.8b), and it
means a Mythic weapon can be worth the 20% level loss the swap costs.

**Luck's two jobs, kept separate.** (1) Rarity, above. (2) **Crit chance at +0.5% per Luck point.**
(owner, m01448: *"lets not cap luck though. and lets not cap crit chance gained from luck either."*). The full shop track
(10 points) gives **+5%** crit, so at the shop's own ceiling Luck is still a *supplement* to Critical Chance (+15% from
its track). Luck cards push it further: **15 points = +7.5%**, **20 = +10%**,
**30 = +15%** — at which point Luck has effectively become a second Critical Chance track, paid for in card picks rather
than gold.

**A hard cap on the total: 50% crit chance** (owner, m01599: *"lets cap crit chance at 50%."*). The
cap sits on the **total after every source** - base, shop track, Luck, cards, class affinity - so it is not a cap on
Luck and it does not contradict m01448. Reachability: base 5 + shop Crit Chance 15 + shop Luck 5 = **25%**; a class
affinity of x1.2 makes it **30%**; roughly **three Mythic crit cards** (+27%) cross the line. So the cap cannot be
reached with gold alone - it costs card picks, which keeps crit a run decision rather than a meta purchase.

**The consequence worth knowing: past the cap, crit DAMAGE is the crit axis.** With chance fixed at 50%, every point of
bonus adds a flat `0.5 x bonus` to the multiplier: +100% bonus = **2.00x**, +150% = **2.25x**, +210% = **2.55x**,
+300% = **3.00x**. Compare the old uncapped ceiling at 100% chance and +210%, which was **3.10x** - so the cap removes
about 18% of the maximum crit multiplier and turns a lottery stat into a two-part investment (get to 50%, then buy
bonus). Crit chance cards that would push past the cap must stop being offered (L3, §5.13).
**The thing to watch in playtest:** Luck is now the only stat that pays twice (rarity **and** crit), so it is the most
likely candidate for "always correct to buy". If it dominates, the levers are its **cost tier** (C → a new tier above C)
or the **0.5%/point rate** — *not* a cap, which the owner has ruled out because a hidden ceiling makes the stat feel
broken at the moment it stops working. **No class innate touches Luck** — it is not on the affinity list — so the stat
is bought entirely with gold and cards.
**Luck does not affect:** gold, XP, scroll drops, enemy spawns, or the number of cards offered. It governs **rarity of
item offers only**, which keeps it legible as "better loot, not more loot".

Live model: `D:\Deepseek Workspaces\horde survival\meta-progression-tuning.xlsx` sheet **`Rarity`** — editable base
weights, `k` per Luck point, current Luck points and rolls-per-run; the chance table recomputed across seven Luck
levels, the expected-hits table, the magnitude table and the Luck→crit row. Recalculated with `soffice` and verified
with `data_only=True`.

## 5.13 Card and stat legibility

**Owner's rule (m01483):** *"I want every card and stat to clearly state how it affects the run. players shouldn't be
guessing what is good, they should be making informed decisions about what they want."*

This is a **hard content rule**, not a UI preference: it constrains what may be printed, therefore what may be offered,
therefore which stats and cards can exist. Four laws, in order of importance:

**L1 — Print the delta, in the unit the player already sees — and do it in the detail layer.** The *face* of a card
carries the headline in the stat's own coarse unit (`Damage +18%`, `Luck +2`); the *detail layer* (hover / focus / hold,
below) carries the absolute before → after (`Damage 124 → 146`). Percentages are the *engine's* unit; absolute values are
the *player's* unit, so a percentage is never the last thing a player can find out. Rarity stays visible as the reason for
the size (`+18% (Rare ×3)`), so the ladder is learnable.

**L2 — Print scope and condition on the same line.** `all allies`, `you only`, `on kill`, `while shield holds`,
`against undead`, `rest of the run`. A conditional card that hides its condition is a lie by omission, and a party-wide
card that looks personal is how co-op builds go wrong. Party effects carry a **badge**, not a footnote.

**L3 — A card whose delta is zero on this character may never be offered.** Zero is not a weak card, it is a lie. This
is the same mechanism as the class exclusions (knight/Dodge, sorcerer & assassin/Armour, §5.10) generalised into a rule:
*knight never sees Dodge; a build with no area ability never sees Ability Size; a solo player never sees Revive cards;
a non-summoner never sees Minion Damage; a DoT-only ability never sees Crit Damage.* It converts "informed decision" from
a promise into a guarantee, because every option on the screen is live.

**L4 — Every stat shows its total and its sources.** The stat sheet lists `base (class) + shop + cards + scrolls + innate
= final`, with each line openable to see what contributed. No percentage is ever displayed without the absolute it
produces, and the **shop uses the same language as a card**: purchasing a level previews `Cooldown 7.3 s → 7.0 s`, not
`+5% Cast Speed`.

### Two layers: face and detail (owner, m01513: *"perhaps when you mouse over the card it shows details, but otherwise it just states what it is"*)
**The face states what the card is. The detail layer proves it.** This is the resolution of the tension between L1
(no guessing) and a legible screen: the arithmetic is not deleted, it is **one input away**, and the default state of
the card is a sentence a person can read in under a second.

**FACE — three lines, always visible, identical on all inputs:**
1. **Name + rarity chip** (ability / weapon / stat card; rarity chip carries its multiplier, `Rare ×3`).
2. **What it is, in plain language, with the magnitude in the stat's own coarse unit** — `Damage +18%`,
   `Cast Speed +12%`, `Luck +2`, `Burning Grace — your heals also mend undead`.
3. **Scope / condition badge**, and level gates if relevant (`imbue at 10`, `second imbue at 15`, `all allies`).

The face is deliberately **comparable without arithmetic**: two Damage cards differ by their rarity chip, two different
stats cannot be compared by their faces — that is what the detail layer is for.

**DETAIL — hover / focus / hold, same content on every input:**
- the delta **in absolute units** at offer time: `Damage 124 → 146`, `Cooldown 8.0 s → 7.3 s`, `Luck 10 → 12 ·
  Mythic 2.6% → 2.9% · crit +5.0% → +6.0%`;
- the stacking explanation and affinity ordering (why this card gives +18% when the previous one gave +20%);
- for swaps, the level arithmetic and what the imbue does (`12 → 10 · the first imbue is re-earned`);
- for L3-suppressed stats, **nothing appears at all** — a card that is not offered has no dead face to explain.

**Input parity is a requirement, not a nicety** (the game is co-op and may be played on a pad): mouse = hover;
gamepad = highlight with a short dwell or a hold on the focus button; touch = tap-and-hold. Because the level-up screen
is paused (m00644), the detail layer is never racing the clock — but the 30 s window means it must open in one input
with no navigation, and closing it must not clear the selection.

### Worked examples (these are the standard, not illustrations)
| Offer | Face | Detail layer |
|---|---|---|
| Damage, Rare (×3) | `Damage +18% · all abilities` | `Damage 124 → 146` |
| Ability Size on Meteor | `Blast radius +12%` | `3.0 m → 3.2 m · area is the stat, so radius grows 6.5%` |
| Ability Size on Arcane Bolt | — | **not offered** — projectile has no area |
| Cast Speed on Imp Pack | `Cast Speed +12%` | `Cooldown 8.0 s → 7.3 s · imps alive ≈ 2.5 → 2.7` |
| Luck, Uncommon | `Luck +2` | `Luck 10 → 12 · Mythic 2.6% → 2.9% · crit +5.0% → +6.0%` |
| Wizard party Exp innate at level 7 | `Party +20% Exp` | `→ +13.3% at your level (scaling, §5.10)` |
| Paladin heal, stacking | `+5 armour, 10 s · stacks 4/10` | `next heal: 5/10 · cap 10 (+50 armour) at 10/10` |
| Minion Damage (wizard) | — | **not offered** — no minion in the build |
| Revive card, solo | — | **not offered** — no ally to revive |
| Weapon swap at level 12 | `Switch to Longsword · −2 levels` | `Twin Daggers 12 → 10 · the first imbue is re-earned` |

### The consequence nobody enjoys: legibility forces definiteness
A delta can only be printed if the engine knows it, so these must be decided before cards can be authored, and they are
now design inputs rather than implementation details:
- **Which stats touch which ability shapes** — the compatibility matrix (§5.13a). `Ability Size` on a `line` must be
  *width only* or the card is printing a number it does not use; on a `projectile` it does not exist at all.
- **Whether damage-over-time ticks can crit.** If they cannot, every crit card is dead for a DoT-only ability, and L3
  filters them out. (Recommendation: **DoT ticks never crit**; crit belongs to the hit that applies the status. Keeps
  crit read as burst and stops a crit build from quietly doubling every poison.)
- **Where percentages are added vs multiplied** — the affinity rule (`base + Σcontributions × affinity`, applied once
  per category) must be the only ordering, or the printed delta and the real delta diverge as soon as two sources stack.
- **What a swap costs, and when imbues are lost** — already decided (§5.8b, §5.4), now must be *printed* on the card.

### Live model
Workbook sheet **`Legibility`** — the card template, the 21-stat display table (unit shown, delta format, the exact
condition under which it is suppressed), the **compatibility matrix** (15 emitters × the stats that apply), and the
open decisions. It is the authoring checklist for every card, and the test fixture: a card that cannot be printed to
this standard is not finished.

## 5.14 Damage model - the formula

**Owner's rules, in the order they arrived (m01537, m01553, m01557):**
1. *"damage based cards should give an extra %, and each weapon or spell should have it's own base value that is boosted
   by a % from cards that effect it."*
2. *"each character should also have a base dmg that is added to weapons and spells. Then generic damage upgrades will
   buff the base character dmg and specific weapon or spell upgrades will buff the weapon or spell."*
3. *"the bonuses of the hero and the weapon/spell should add multiplicatively."*

### The formula
```
per hit (or per tick, for a zone):

  C   = char_dps x cadence                    character component   (flat, cadence-normalised)
  B   = base_1   x (1 + 0.08 x (L - 1))       weapon/spell base     (levels grow THIS)
  D0  = C + B                                 raw hit, before any bonus

  G   = SUM of generic %                      hero pool
  S   = SUM of specific %                     weapon/spell pool

  hit   = D0 x (1 + G) x (1 + S)              <- the two pools MULTIPLY
  crit  = hit x (1 + crit_damage)             on a crit
  EV    = hit x (1 + crit_chance x crit_damage)
  dps   = EV / cadence x hits_per_cast
  DoT   = snapshot(hit at application) x tick%      <- no crit
  minion= minion_base(L) x (1 + Minion Damage)      <- G and S do not apply
```

### What feeds each symbol

| Symbol | Definition | Fed by |
|---|---|---|
| `char_dps` | `5.0 x class Damage / 100` -> wizard 5.25, knight 5.75, assassin 6.00, cleric 4.00 | class starting stats, §5.10 |
| `cadence` | seconds per hit for that attack | ability data; the `weapon` emitter's own value |
| `base_1` | that ability's own damage per hit at level 1 | `Damage bases` sheet; target ~14-16 DPS at L1 |
| `0.08 x (L-1)` | ability level growth, L1 1.00x -> L10 1.72x -> L15 2.12x | ability levels; **not** imbues |
| `+ 0.005 x K` | ability-local run stacks (Assassinate's kill bonus; §5.8) — **additive with the level term**, so it feeds `B` and both pools still multiply it | the ability's own kills this run |
| `G` (generic) | shop Damage track (+50% at 10/10), generic "Damage" cards, generic scrolls, a class's damage affinity | §5.5, §5.12 |
| `S` (specific) | cards naming one ability or weapon, weapon-specific scrolls | card pool (see the content requirement below) |
| `crit_damage` | base +50%, shop +100%, cards | §5.5 |
| `Minion Damage` | its own pool, +50% at 10/10 | §5.5 |

### Rules of composition (the whole point)
- **Inside a pool, percentages add.** Inside `G`, +50% shop and +22.5% card are +72.5%, not 1.5 x 1.225.
- **Between the two pools, they multiply.** `(1+G)(1+S)`.
- **Exactly two pools, plus crit as an independent third factor.** Nothing else multiplies the hit. Any future bonus
  must declare *which pool it joins* - a third multiplier pool would compound without bound.
- **Affinity multiplies its category's contribution once, before summing into `G`** (knight's damage affinity is
  `base + (damage upgrades) x 1.2`, then that total joins `G`). It never multiplies the finished hit.
- **Levels grow `B` only.** Imbues change behaviour, never base damage. Minions never see `G` or `S`.

### Worked example (Arcane Bolt, level 10)
```
C   = 5.25 x 1.20                      =  6.30
B   = 18 x 1.72                        = 30.96
D0                                     = 37.26
G   = 0.50 shop + 0.225 card + 0.10 scroll = 0.825   -> x1.825
S   = 0.45 (two rare ability cards)    -> x1.45
hit = 37.26 x 1.825 x 1.45             = 98.60
crit (20% chance, +210% damage): EV = 98.60 x 1.42 = 140.0
dps = 140.0 / 1.2                      = 116.7
```
Detail layer prints `Base 6.3 + Spell 31.0 = 37.3 · hero x1.83 · spell x1.45 · 98.6 per bolt`; the face prints
`Damage +22.5% (all)` for a generic card and `Arcane Bolt +22.5% (this spell)` for a specific one. Without those badges
the two cards are indistinguishable at the same rarity.

### The number to argue about: multiplicative pools raise run power ~1.8x
The identical loadout (L15, G = +82.5%, S = +90%) measures **3.46x** its baseline under the m01553 additive-components
model, **4.98x** if the two pools were merely summed into one, and **6.35x** under this multiplicative model - all before
crit. With a crit layer applied to both (x1.59), that is 5.5x vs 10.1x: **the multiplication is worth +83% endgame
damage for identical investments.** It is the whole reason the owner asked for it, and it means:
- the `Power check` guardrails (2.85x damage / 4.28x combined) are **stale** and describe the old model;
- **enemy HP and boss HP must be re-baselined against the run axis**, not tuned down by weakening the formula;
- the two allowed dials are **card magnitudes** (the x1.25 damage-card bonus, the rarity ladder) and **enemy scaling** -
  not the pool structure, which is now a design decision.

| (1+G)(1+S) | S = 0 | S = +45% | S = +90% | S = +150% |
|---|---|---|---|---|
| G = 0 | 1.00x | 1.45x | 1.90x | 2.50x |
| G = +50% | 1.50x | 2.18x | 2.85x | 3.75x |
| G = +82.5% | 1.83x | 2.65x | 3.47x | 4.56x |
| G = +100% | 2.00x | 2.90x | 3.80x | 5.00x |

For comparison, additive pools at `G = +82.5%, S = +90%` give `1 + 0.825 + 0.90 = 2.73x`; multiplicative gives
**3.47x**, i.e. **+27%** for the same investments.

### Card magnitudes (unchanged by this ruling)
Damage-typed cards carry the **x1.25 card-type bonus** on the rarity ladder, on both pools:

| Rarity | ladder | Damage card | Crit Damage card |
|---|---|---|---|
| Common | x1 | +7.5% | +15% |
| Uncommon | x2 | +15% | +30% |
| Rare | x3 | +22.5% | +45% |
| Legendary | x4 | +30% | +60% |
| Mythic | x5 | +37.5% | +75% |

### Three consequences carried forward
- **Specific cards are now the main damage axis, and they are uncapped** (m01634). Every class's card set needs
  ability-named damage cards for each of its damage abilities, weighted toward owned abilities. No per-ability cap:
  **the picks themselves are the budget** - a card spent on S is a card not spent on G, on an ability level, or on a
  new ability, and because the pools multiply, damage picks pay best when split between them (below).
- **Uncapped S answers to the enemy ramp, not to a rule** (§5.15): 20 damage picks split evenly at the average card
  value (~+12% each) is `(1+1.2)(1+1.2) = 4.84x` on the pools, which is affordable only if enemy HP climbs with it.
- **The swap cost is quantifiable**: level 12 -> fresh is `1.88x -> 1.72x` on that ability, **-8.5%**, before the lost
  imbue; the card prints it.
- **Generic damage is a hero stat, not an ability stat.** It now multiplies the whole hit again (a consequence of the
  multiplicative ruling), which restores the shop Damage track's leverage - about +50% on everything at 10/10 - and
  removes the "shop damage feels weak late" problem from the additive-components draft.

## 5.15 Enemy scaling - the answer to uncapped damage

**Owner ruling (m01634):** do not cap damage cards; make **enemies stronger or more numerous** instead.

This is the correct place for the brake, and it is the only one that does not punish the player for building well. The
two levers already exist and have owners elsewhere:

- **More numerous** - the kill-rate spawner (m00082) already converts player DPS into enemy density, and party size
  multiplies count (m00626). Nothing new is needed; density is self-balancing because the player's clear rate *is* the
  spawn rate.
- **Stronger** - enemy **HP** is the new dial, and it must be authored as a curve over the 15-minute run.

### Why HP, and not damage
Raising enemy *damage* punishes weak builds (they die) rather than strong ones (they kill fast), which inverts the
intent. Raising enemy *HP* taxes exactly the thing the player built, and it is invisible until it is not: the screen
stays full, the kills just take longer. It also fails gracefully in co-op, where scaling count too hard becomes a
performance problem while scaling HP does not.

### The budget view (why uncapped S is not a runaway)
A run is ~50 level-up picks. Every pick is one of: ability level, new ability, generic stat card, damage card, imbue.
Damage cards pay into two multiplying pools, so **spending every damage pick in one pool is the worst way to spend
them** - `(1+G)(1+S)` is maximised when the totals are equal. Practical ceiling with the average damage card (~+12%):

| Damage picks | Split evenly | One pool only | Efficiency |
|---|---|---|---|
| 6 | 1.85x | 1.72x | +8% |
| 10 | 2.56x | 2.20x | +16% |
| 20 | 4.84x | 3.40x | +42% |
| 30 | 7.84x | 4.60x | +70% |

So an uncapped S on one ability is real but *self-limiting*: at 20 picks, specialising costs more than half the
damage. This is the emergent behaviour to protect - **the game rewards breadth within the damage pools, not stacking
one spell** - and it needs no rule to enforce it.

### Provisional HP ramp - the AUTHORED baseline (working values, not locked)
Enemy HP multiplier by in-game minute, against the **median** build's damage multiplier (not the best build):

| Minute | Enemy HP | Median player damage | Relative clear speed |
|---|---|---|---|
| 0:00 | 1.00x | 1.00x | 1.00x |
| 3:00 | 1.60x | 1.90x | 1.19x |
| 5:00 | 2.20x | 3.00x | 1.36x |
| 6:00 | 2.70x | 3.90x | 1.44x |
| 9:00 | 4.20x | 6.00x | 1.43x |
| 10:00 | 5.00x | 7.00x | 1.40x |
| 12:00 | 7.00x | 10.50x | 1.50x |
| 15:00 | 11.00x | 16.00x | 1.45x |

The shape is deliberate: **clear speed rises a little all run (1.0x -> ~1.45x) and never spikes.** The player always
feels stronger, but the screen never becomes wallpaper, which is what happens if enemy HP lags the curve. The final
boss is hand-authored and does not use this table - it is the only place the ramp is allowed to be a wall.

Anchor note: the 15:00 multiplier is **~11x**, against a *max-build* multiplier closer to 25x. The gap is the power
fantasy; if playtest says the boss dies too fast, raise the boss's own HP, not the table, because the table governs
trash and the boss governs the ending.

These are also party-size inputs: count scales first, HP second, per m00626. Live sheet `Enemy ramp` holds both columns
as editable inputs with clear speed as a formula.

### Adaptive HP - the Tempo Governor (owner, m01656)

**Owner's proposal:** *"having an adaptive enemy hp pool could be good too. If the game runs a dps test in the background
and tries to spawn enemies that will take x amount of time for the average player in the party to kill. This also helps
allow for specialisation within parties. If one player focuses soley on DPS they will be able to clear enemies quicker
thus spawning enemies quicker, and the support classes in the party will have lower dps so they will actively make the
game faster by bringing the average enemy HP down."*

Agreed in principle, with three corrections that keep it from eating its own tail.

**Correction 1: measure TTK on real kills, never a synthetic DPS dummy.** A dummy measures single-target output, so an
AoE build - the entire point of a horde game - reads as weak, and a summoner reads as zero. Worse, a visible test rig is
exploitable: hold your burst until the probe fires. **Observed time-to-kill on trash is the honest signal**, because it
already contains AoE, minions, elements, crits and how many bodies were in the blast. The engine emits the damage events
anyway; this is bookkeeping, not a new system.

**Correction 2: adapt toward a TTK target, not toward a DPS number.** "Kill this in T seconds" is a *feel* the player
can verify on screen; "your DPS is 1,240" is not. The target **drifts faster across the run** (owner, m01674, choosing
drift over a flat target):

| Minute | 0:00 | 3:00 | 5:00 | 6:00 | 9:00 | 10:00 | 12:00 | 15:00 |
|---|---|---|---|---|---|---|---|---|
| Target TTK | 1.80 s | 1.62 s | 1.50 s | 1.44 s | 1.26 s | 1.20 s | 1.08 s | 0.90 s |

Linear in minute: `T*(m) = 1.80 - 0.90 x (m / 15)`. Drift rather than flat because power must be paid in **both**
volume (the kill-rate spawner converts clear speed into density) and **visible speed** - a flat target would mean a
level-200 monster and a fresh account both kill trash in the same 1.5 s, which kills the "break the game" fantasy
(m00088). A target in *seconds* is also what makes support classes work: a buff raises kills per second, which raises
spawn rate, which the player *sees* - it never gets silently converted into more enemy HP.

**Correction 3: bound the governor's authority, or it erases the run's arc.** If HP always tracks measured DPS, the
player never feels stronger and the meta shop, card rarities and the 15-minute curve all stop mattering. So:

| Parameter | Value | Why |
|---|---|---|
| Authored ramp | the §5.15 table | the intended power fantasy, and the thing players see as progress |
| Target TTK | **1.80 s -> 0.90 s, linear in minute** | drifts faster all run, so power is paid as volume *and* speed (m01674) |
| Governor authority | **x0.60 to x1.60** on top of the authored ramp | enough to rescue a bad comp, not enough to erase a good build |
| Signal | party damage per second, **EMA with tau = 12 s** | 12 s is about one wave; long enough to be stable, short enough to react |
| Also tracked | median TTK over the last ~20 trash kills | the actual target variable |
| Slew limit | correction moves at most **5% per 5 s** | full swing takes ~40 s; stops the governor oscillating with a burst cooldown |
| Locked at spawn | HP is fixed when the enemy spawns | retroactive HP loss mid-fight is unreadable and unteachable |
| Exempt | minibosses, final boss, hand-authored elites | a self-tuning boss is not a boss; boss HP is sized to a fixed TTK instead (below) |
| Anti-exploit | **median across living players**, floored at x0.60 | one player idling or tanking their numbers must not buy the party weaker enemies |
| Performance guard | count correction first, HP second | 4-player density is the body budget (m00626) |

**What the owner's specialisation argument actually delivers, stated honestly.** A party of four supports has poor TTK,
so the governor drops HP toward x0.60 and they keep pace - the composition is playable without being powerful. A party
with one DPS specialist and three supports runs at target TTK on the authored ramp, so the specialist carries the kills
and the supports are *visible as tempo* (more enemies dying, not easier enemies). That is the intended split: **the
governor equalises pace, never power.** If it were allowed to equalise power, class choice would stop mattering and
"play what you like" would become "play whatever, it's the same".

**The all-DPS case (owner, m01674).** *"it will also ensure that if everyone goes dps that the challenge will rise and
not become trivial."* Correct, and it is worth being precise about how far that goes. Four DPS players raise the measured
party DPS, so the correction climbs toward its ceiling, the target TTK drifts toward 0.9 s, and the trash they meet is
the hardest trash the authored ramp allows - **x1.60 of the curve**. Past that ceiling the difficulty rise moves to the
only unbounded lever: **count**. The kill-rate spawner feeds them more bodies, and the composition has no heals, no
barriers and no revives, so the pressure lands exactly where an all-DPS party is weak. That is the intended shape:
**HP punishes the comp up to a bound; density and the absence of support punish it without one.**

**Resolved/decided in this block:** the authored ramp **still climbs** (yes - it defines the arc, and the governor only
corrects within x0.60-x1.60); **solo uses the same numbers** (solo is untuned by policy, m00588); **target TTK drifts
1.80 s -> 0.90 s** (m01674).

### Boss TTK targets (owner, m01693)

*"minibosses should have a TTK target of 30 seconds. The final boss should be balanced around a 1 minute TTK."*

Recorded as the design targets for the three boss fights. They are **exempt from the Tempo Governor** (a self-tuning
boss is not a boss), so their HP is hand-authored - but it is authored *against* the same median-party damage curve the
governor moves around, which is the only way to keep 30 and 60 s meaningful as the run's power grows.

| Fight | Minute | Target TTK | Trash TTK then | HP in trash-equivalents | Enrage valve |
|---|---|---|---|---|---|
| Miniboss 1 | 5:00 | **30 s** | 1.50 s | **20 mobs** | 2x target = 60 s |
| Miniboss 2 | 10:00 | **30 s** | 1.20 s | **25 mobs** | 60 s |
| Final boss | 15:00 | **60 s** | 0.90 s | **67 mobs** | 120 s |

**Express boss HP in trash-equivalents, not in absolute numbers.** `boss_hp = target_TTK / trash_TTK(minute) x median
trash HP`. This is scale-free: when the ramp, the damage model or the HP baselines change, the boss resizes itself and
the fight stays 30 s. Absolute HP pools would silently turn into 12 s fights the moment any of those move.

**Sized against the median party, not the governor's measurement.** The tempting alternative is to hand the boss 30 s of
*measured* party DPS, which guarantees the length - but it also means a maxed build kills the miniboss in exactly 30 s,
so the boss can never be beaten by playing well. Recommendation: size against the median (so a strong party kills in
~20 s and a weak one in ~45 s), because variance is where the power fantasy lives and the governor already keeps the
*trash* pace honest. Not ruled.

**The enrage valve is the safety net, not the tuning knob.** If a fight passes 2x its target (60 s / 120 s), the boss's
damage ramps until it resolves. This exists so an all-support party cannot stall the run forever on a fixed HP pool, and
so a fight that goes wrong fails *loudly* instead of quietly costing ten minutes. It is not a DPS check: it should be rare
enough that a player who has built at all never sees it.

**Run budget.** 30 + 30 + 60 = **120 s of the 900 s run (13%)** spent in boss fights. That is the ceiling for boss
length; if a boss needs to be longer, the run gets shorter somewhere else, because the 3/6/9/12 scroll beats and the
5/10 miniboss beats are what the fifteen minutes are built from.

## 5.16 Boss kits - crowd control, single target, and what the player must do

**Owner ruling (m01713):** *"minibosses should also have strong crowd control and single target abilities. The final boss
should have aoe abilities that stun and knockback and single target abilities that apply multiple debuffs."*

The design job behind that sentence: **a boss is a puzzle with a body.** Every one of its abilities has to have a named
answer the player can perform, or the fight is a damage race with extra steps. Boss damage is the only pressure in the
game aimed at players rather than enemies, so it is the only place where *positioning, interruption and cleansing* can
be taught.

### Boss count and structure - DECIDED (owner, m01897): option A, with a shared tail

Owner: *"I think the best way would be to have each boss be unique. So lets go with A. Or perhaps a slight variation on
A, where each boss could have 3 unique abilities that set it apart and then 2 generic abilities from a shared pool of
boss abilities."*

Adopted: **3 launch maps, each with its own 5 minibosses and 3 bosses; every boss is a distinct entity.** The
"variation" is the structure, not a reduction in count:

| Tier | Count | Abilities per fight | Unique to it | From the shared pool |
|---|---|---|---|---|
| Minibosses | **15** (5 per map) | 3 | **1** (proposed - see below) | 2 |
| Final bosses | **9** (3 per map) | 5 | **3** | 2 |

**Why minibosses get one unique each (my proposal, m01897 turn).** With only the shared pool, fifteen minibosses are
permutations of the same six abilities and will read as the same fight reskinned - the map would not feel owned. One
unique ability per miniboss costs 15 authorings and gives each of them a signature the player can name. If that proves
too expensive, the cut is to zero unique miniboss abilities, not to fewer minibosses.

**The shared pool is a vocabulary, not filler.** Around **10** abilities that every boss can speak, chosen so the
answers are already taught by the player's kit: a telegraphed line (dodge sideways), a windup grab (interrupt or die),
a radial pulse (spread out), a ground sigil (leave the circle), a slow field (don't stand in it), an add summon
(kill it or drown), a reflect stance (stop hitting it), a knockback slam (anchor or get thrown), a debuff volley
(cleanse), and an enrage valve. Shared abilities are what makes a boss legible on first sight; the unique three are
what makes it memorable.

**Content budget this creates:** 9 x 3 = **27** unique boss abilities + 15 x 1 = **15** unique miniboss abilities =
**42 unique authorings, plus ~10 shared.** That is the largest single content line in the game and the doc says so
plainly. It is affordable only because a boss ability is a data row on an existing emitter plus a telegraph - the same
reuse that carries the 100 player cards.

**Authoring order to de-risk it:** finish one map's 5 + 3 completely (including its arena and enemy weighting), then
repeat. A finished map is a playable slice of the whole game; nine bosses spread one-per-map across all three maps is
nine unfinished maps.

### Minibosses - one shared pool of six, three picked per boss

> **SUPERSEDED (m01897, see the boss-count block above):** minibosses are now **1 unique ability + 2 from this
> pool**, not 3 from the pool. The six-ability pool below survives as the **shared two-thirds** of every
> miniboss, and each of the fifteen gets one signature ability of its own. The table is still the correct
> vocabulary for the shared part.

Two minibosses in a run, both hand-authored, but they should feel different without writing two bespoke kits. Write
**one six-ability miniboss pool** and give each miniboss **three**: one single-target, one crowd-control, one
self-defence. (Same content economy as the class pools - 6 rows of data, several possible bosses.)

| Ability | Type | Telegraph | Effect | The answer |
|---|---|---|---|---|
| **Skewer** | single-target | 0.8 s, line decal at the target | heavy hit on one player, marks them for 4 s (+25% damage taken) | dodge the line, or barrier/peel the marked player |
| **Crushing Grip** | single-target channel | 0.6 s, then 2 s channel | holds one player, ticking damage; the held player cannot move or cast | **interrupt** the boss (any stagger-effect ability in the window), or kill the add holding them |
| **Dread Shout** | CC, radius 8 m | 0.9 s, expanding ring | **stun 1.2 s** to everyone in the ring | leave the ring, or already be behind cover; barrier absorbs the stun |
| **Chains of Iron** | CC, zone | 1.0 s, ground sigil | **root 2.0 s** to anyone standing in it, plus a slow after | step out - it is a zone, not a lock-on |
| **Ground Pound** | CC, radial | 1.1 s, arena pulse | **knockback 6 m** + 30% slow for 2 s | eat it and keep pressing, or Blink/Dash out |
| **Bulwark Stance** | self-defence | 0.5 s, visual | 50% damage reduction 4 s, reflects 20% of melee | stop hitting it for four seconds and reposition |

Archtype picks (proposed): **Miniboss 1 at 5:00** = Skewer + Dread Shout + Bulwark (a controller that punishes clumping).
**Miniboss 2 at 10:00** = Crushing Grip + Chains of Iron + Ground Pound (a bruiser that separates the party). Both use the
same six rows, and the element imbue on top makes them read as different fights.

### The final boss - five abilities, one of each kind

| Ability | Type | Telegraph | Effect | The answer |
|---|---|---|---|---|
| **Rupture** | AoE stun | 1.2 s, large ground circle | **stun 1.5 s** + 60 damage to everyone inside | spread out; never stack four players in one circle |
| **Shockwave** | AoE knockback | 1.1 s, radial ring from the boss | **knockback 6 m** + 80 damage, pushes the party off the centre | respect the ring; the arena edge is a real place to be |
| **Brand of Ruin** | single-target, multi-debuff | 0.7 s, beam to one target | 3 stacks for 8 s: **-30% damage, -25% move speed, 20 dps bleed** | cleanse it (Absolution) or carry the marked player |
| **Sunder the Swarm** | anti-minion AoE | 1.4 s, wide arc | heavy damage to **minions and all lesser enemies** in the arc | do not bank an army through the last phase with no plan to replace it |
| **Enrage** | timer | at 120 s | damage ramp per 10 s until the fight resolves | kill it - this is the failsafe, not a phase |

**Why Sunder the Swarm exists.** Corpse-raised units became permanent at m00452, so the necromancer can arrive at 15:00
with a banked army that never expires. Without a minion-sweeping ability the final boss is a wall the summoner walks
through; with one, the bank becomes a resource you spend rather than a win condition you own. Same reasoning as the
anti-swarm note recorded with permanence.

### Cross-cutting rules (these are the ones that make CC feel fair rather than random)

1. **Telegraph before effect, always** - 0.6 s minimum, 1.1-1.4 s for anything that stuns or knockbacks. The legibility
   law (§5.13) applies to danger exactly as it applies to cards: the player must be able to *see* the hit before it lands.
2. **CC caps:** stun **1.5 s**, root **2.0 s**, knockback **6 m**. Nothing longer exists in PvE.
3. **Diminishing returns per player:** the 2nd stun/root within 15 s lasts **50%**, the 3rd grants **immunity for 10 s**.
   Without this, one miniboss plus trash can perma-lock a player, and a perma-lock is not a difficulty curve.
4. **Zones beat lock-ons.** Every AoE CC is a place on the ground; every single-target CC is a marked player. That is
   what makes the answer *movement or teamwork* rather than *stats*.
5. **Interrupts are a class fantasy.** Boss channels (Crushing Grip, Rupture windup) can be cancelled by stagger
   abilities - Shield Bash, Warhammer Hammerfall's stun, Martyr's Vow's shove. This is the one place a support or tank
   ability is the optimal play, and it is why bosses are immune to *sustained* CC but not to staged interrupts.
6. **Revive under fire is meant to be scary.** The 10 s channel breaks on damage (§5.9), and boss CC is exactly what
   makes that channel a decision. Do not shield the reviver from boss abilities.
7. **Players are exempt from execution** (§5.11) and now, in the same spirit, from any boss debuff that would kill rather
   than pressure. Debuffs drain, they do not execute.

**Open:** #77 whether the miniboss pool is 6 with 3 picks (recommended) or bespoke kits; #78 whether these exact CC
numbers survive playtest (they are working values); #79 whether the cleric's **Absolution** strips boss debuffs (strongly
recommended - it gives the last fight a support niche, and the cleric currently has nine usable abilities).

## 5.17 Maps - three ecosystems (my proposal; the owner has not confirmed the model)

The owner asked for **3 maps at launch** and did not choose between "new place, same monsters" and "different
ecosystem". House style says take the unanswered question as a stated proposal, so this is the proposal:

**Each map is an ecosystem, not a reskin.** All three draw from the same **12 enemy archetypes**, but each weights them
differently, biases one element among its elites, and owns one hazard. Nothing new is invented per map except art and
one hazard, so three maps cost weighting tables and palette work rather than three enemy rosters.

| | Map 1 - the safe one | Map 2 | Map 3 - the hard one |
|---|---|---|---|
| Archetype weighting | the honest baseline mix | skewed to fast/ambush archetypes | skewed to armoured/regenerating archetypes |
| Elite element bias | Fire and Poison | Ice, Water, Lightning | Acid, Light, Death |
| Hazard | none (the teaching map) | terrain that slows, forcing different movement | timed environmental damage, forcing tempo |
| Why you draft differently | nothing punishes you | mobility and cleanse matter | armour-strip and burst matter |

Rationale: **the reason to own three maps is that they change what a good draft looks like.** A map that only changes
the wallpaper makes map choice a coin flip, and the boss pools already carry the variety. Element bias is the cheap
lever because the element system exists; per-map archetype weights are one table each.

Consequence recorded: **basic enemies are never elemental** (§5.11) - elemental bias shows up on elites and bosses, so
map identity lives in the elite roll and in hazards, not in every trash mob's stat block.

## 5.18 Meta hub - main menu tabs, classes and quests (owner m01897; prices are my proposal)

Owner: *"the shop lives as a tab in the main menu of the game. There will also be a classes tab where you can spend
gold to unlock classes once you have fulfilled the requirements in another tab named quests."*

The between-runs hub is the **main menu**, with four tabs:

1. **Play** - choose map, choose class (the draft, one of each class per run).
2. **Shop** - the 21-stat meta shop (§5.5). Between runs only (§5.5 timing rule).
3. **Classes** - spend gold to unlock a class whose **quest requirement is already met**.
4. **Quests** - the objectives that gate class unlocks.

**Proposed class-unlock economy (mine, m01897 turn):**

- **Two classes unlocked from the start:** wizard and cleric - the launch pair, and the two that teach the three card
  languages between them.
- **The other eight are gated by quest first, gold second.** The quest is the real gate; the fee is symbolic, so a
  player cannot buy their way past content they have not touched.
- **Fee ladder by unlock order, not by class** (2,500 / 3,500 / 4,500 / 5,000 / 5,500 / 6,000 / 6,500 / 7,500 =
  **41,000 total**). A flat ladder rather than per-class pricing so no class reads as premium, and so the cheapest
  class is always the next one you have unlocked the quest for.
- **Meta length impact:** 234,618 (shop) + 41,000 (classes) = **275,618 gold**, about **+17%**, roughly **48 h** at
  1,400 gold/run. Acceptable; the alternative - expensive classes - makes the first hours a wall.
- **Quests are class-themed, not grind-themed:** each is a demonstration that you can already play the thing the class
  does, e.g. *clear a run with three different classes*, *land 100 executions*, *revive a downed ally 5 times*,
  *finish a run without taking an imbue*. Exact list is open (#99).

## 6. Open questions
**Answered, kept so nobody re-asks:**
- **Co-op transport: room codes over ENet for testing, Steam friends-list invites for release** (m01959). The
  networking layer is transport-agnostic behind a handshake; GodotSteam is the one sanctioned native exception to
  GDScript-only, and it is not needed until release.
- **The vertical slice is two-player from the start** (m01959) over a room code, because the pause, lockstep
  levelling, shared XP and 30-second auto-pick are the co-op core and must be proved before anything builds on them.
- **Meta shop is a between-runs screen only** (m01885) and lives as a **tab in the main menu** (m01897):
  Play / Shop / Classes / Quests. Unspent gold **survives a wipe** (m01897, #93 closed).
- **Boss structure is option A with a shared tail** (m01897): 15 minibosses and 9 bosses across 3 maps, each
  boss 3 unique + 2 shared abilities, each miniboss 1 unique + 2 shared (miniboss count proposed).
- **Three launch maps** (m01876); the ecosystem model in 5.17 is my proposal and is **not yet confirmed**.
- **Slot-1 basics are counted in the ten** (m01738) — 6 weapons, 4 cantrips, 100 cards total. Necromancer's
  Death Bolt is its cantrip; warlock's proposed cantrip costs it Shadow Step (#81).
- **Assassin has exactly one dash and one blink strike** (m01762) — Ghost Step moves, Backstab moves *and* hits;
  no second mobility, no ranged, no barrier.
- **All 10 class ability pools are confirmed** (m01839) — content-locked until playtesting; numbers inside them are
  still free to move.
- Ability Size is **area** (m00152) — +5%/lvl = +50% area at level 10 = radius ×1.225.
- Crit Chance is **+1.5%/lvl** (m00180) — +15% total, 20% with base. Crit must feel lucky; meta alone
  must never make it consistent.
- The hero **starts with 1 ability** (m00225), and it is that hero's unique starting ability.
- The **default attack occupies slot 1** (m00281). Ceiling = default attack + 3 earned abilities.
- **Abilities can be replaced on level-up**, toggleable off once the player is happy (m00281).
- Magic heroes **share the Arcane Bolt** as default attack (m00281); the pool is what differentiates them.
- **Every slot is replaceable, slot 1 included** (m00320) — abilities auto-cast, so the player never faces a
  dead input; the only cost of swapping the default attack is a lower damage floor.
- **Replacement keeps 80% of the levels** (m00336): `new level = L − ceil(0.2 × L)`, floor 1. The imbue
  travels only as far as that level allows, so an early swap is nearly free and a late one re-earns it.
- **Corpse-raised undead are permanent**; conjured minions keep their duration (m00452, §4 #10).
- **One of each class per run** (m00846) — no duplicates, so class stacking can never break an innate, and hero
  select is a draft. Solo is unrestricted.
- **All Exp bonuses are party-wide and summed** (m00792) — exp is the only stat with no `self` version.

1. **Is the 20-stat meta shop global across heroes, or per-hero?** Not stated. Recommend **global** —
   per-hero would multiply 219,884 gold by the roster size and turn every new hero into a grind wall.
2. ~~**Does the level and the imbue travel with the slot when an ability is replaced?**~~ **Answered
   (m00336): yes, minus 20% of the levels, rounded up.** See §4 #12 and §6 above.
3. **Launch roster size** — 10 classes is ~70 abilities (§5.8). Recommend shipping **2** (wizard +
   cleric — the pair covers all three card languages), then 4, then the rest.
4. ~~**Do heroes differ in base stats** (HP, move speed, damage) as well as ability pools?~~ **Answered
   (m00701): yes — each class gets different starting stats *and* a couple of innate bonuses.** Frame and a
   proposed table are in §5.10; the two open sub-questions moved to #24 and #25.
5. **Are martial "items" a real equipment system** (slots that persist and modify stats) or just the
   flavour name for weapon-technique ability cards? Assumed the latter — a full inventory is a large
   system that has not been designed.
6. **Scrolls that modify an element — allowed?** e.g. *"your fire spreads twice as far"*. Assumed yes:
   modify-yes, grant-no. Needs a one-line confirmation.
7. **Enemies before elements.** Enemies have elements and effects (m00034) from minute 0; the player has
   none until level 10 (~minute 8). Proposal: gate enemy elemental effects behind the 5:00 miniboss so
   the opening phase is a clean stat/positioning test rather than elemental damage the player cannot
   answer.
8. **Reroll / Banish at 10 each** — ten rerolls turns a 3-card choice into browsing a catalogue.
   Recommended: cap at 5 each (+1 every two levels). Not answered.
9. **How many hours until the shop is exhausted?** (15 / 40 / 100+). Asked; owner answered with the
   10-level structure instead. Still needed to set payout.
10. ~~**Co-op: solo-first with co-op architected in — confirmed?**~~ **Answered (m00588): the game is
    balanced around co-op.** Solo is supported but untuned — see §4 #15. The two follow-ups are also
    **answered (m00626)**: **gold is per-player and identical** (shop stays party-size-agnostic; ~40 h
    regardless of party size), and the **horde and bosses scale count and HP with party size**.
    **Still open from this:** how **XP** is distributed in co-op — one shared pool (the party levels together,
    which suits the group format) or per-player credit (each player levels to their own contribution). It
    decides whether a bystander falls behind, and it is the last number needed to write the economy section.
11. **Why The Spell Brigade specifically** — what it gives them that other survivors-likes don't.
    Never answered; would sharpen the pitch and the feel targets.
12. **Bespoke named combo spells** (e.g. Fireball + Lightning = "Storm Orb") vs hybrid behaviour on the
    existing ability. Assumed hybrid; not objected to.
13. **Revive Charges at +0.5/lvl** shows halves until level 2 — consider +1 every two levels so the
    number is always whole.
14. Content not yet defined: per-hero ability rosters, generic stat card list, tier-1/tier-2 scroll
    effect lists, full enemy roster and families, boss designs, arena layout, objective mechanic.
15. ~~**Can the cleric survive solo?**~~ **Closed as accepted (m00588).** Co-op is the balance target, so a
    cleric that struggles alone is expected, not a bug. The mace cleave stays its entire offence — I withdrew
    the "give it a damage tool" proposal. Only *bugs* (cannot kill at all) would reopen this.
16. **Do buffs stack in co-op, and on what?** Zeal on four players is four multipliers; two clerics is eight.
    Assumed: same-name buffs refresh, do not stack — needs a one-line confirmation.
17. **Revive details** (base mechanic confirmed m00552, specifics not): whose revive charge is spent when *you*
    revive a teammate; does the 10 s channel break when you take damage or move; does Revive AoE widen the
    reach, revive several corpses at once, or both; and what the base charge count is (assumed **1**).
18. **What does a revive charge do in solo?** Lower priority now (m00588): in co-op — the balance target — all
    three revive stats work, so this is a *solo cosmetics* issue, not an economy flaw. Proposal stands
    (**a charge can be spent to self-revive in place**) because it makes the three rows meaningful to solo
    players and gives the meta a difficulty valve, but it is no longer blocking anything.
19. ~~**Rally has no target in solo.**~~ **Accepted (m00588):** the solo cleric draws from nine abilities; Rally
    is a co-op ability. A self-use would be flavour, not balance.
20. ~~**"Sharded" XP — confirm the reading.**~~ **Answered (m00667): shards on the floor, shared on pickup.**
    Kills drop XP pickups; **one player collecting them credits everyone**, so the party levels **at the same
    moment**. Pickup Range still matters (it decides who can vacuum), and Exp Gain still matters (it multiplies
    what that player receives). See §4 #17.
21. ~~**Does the *shop's* Exp Gain also apply party-wide?**~~ **Answered (m00792): yes, everything does.** All Exp
    Gain sources — shop purchases by any player, cards, class innates — are summed into one party multiplier.
    This supersedes the "personal shop XP" model and retires the tier-preservation objection: Exp Gain is simply a
    **party-scope stat**, the clearest case of the `scope` field.
22. ~~**Auto-pick safety.**~~ **Answered (m00686):** the auto-pick may **not** hand out a replacement card; it may
    only **upgrade an existing ability or take a new ability when a slot is free**. I added the implementation
    choice — draw from the same three options that player was offered, skipping replacements, with the fallback
    chain upgrade → new ability → stat card — and one sub-question: **does that also exclude imbue cards?**
    (Assumed yes; an imbue reshapes a build the same way a replacement does.)
23. **Does a downed player pick cards?** Levelling is lockstep, so the screen can arrive while someone is
    awaiting revive. Assumed **yes** — their build keeps improving while they wait, and the 30 s auto-pick covers
    them if they cannot (or will not) choose.
24. **Do shop percentages multiply the class base, or add to the shared baseline?** (m00701 knock-on.) Multiplying
    preserves a class gap forever; adding **converges the roster** as meta fills in, which I recommend — the shop
    becomes the long-term equaliser and classes the short-term choice. Needs one word, because it decides whether
    the class table in §5.10 is balanced against a 0% or a 50%-complete shop.
25. **Are innate bonuses ever upgraded, or fixed for the life of the game?** Assumed **fixed** — they are the
    class's identity, not another progression track. A second per-class upgrade track would double the meta shop's
    surface for no design gain.
26. **Should the base-stat deltas be hidden or shown numerically?** Assumed shown on hero select (the player needs
    to know the cleric does 80% damage before picking it), with the *innates* in one line each. Not confirmed.
27. **Cast range as a per-ability stat** (wizard trait). Proposal: abilities carry `range`; Ability Size stays
    **area**; the wizard's ×1.25 multiplies range only. Keeps the shop at twenty stats and keeps distance and blast
    radius independent. Needs a nod.
28. ~~**How does a personal Exp Gain work under lockstep levelling?**~~ **Answered (m00792): there is no personal
    Exp Gain.** Every source is summed into one party multiplier: the wizard in the party levelling everyone 20%
    faster was the owner's own framing. Assumption left standing: sources **add** (sum), they do not multiply.
    A four-player party where each has +50% shop Exp Gain would therefore be **+200%**, i.e. triple XP; that may be
    exactly the co-op fantasy the owner wants, but it is the number the payout/level-curve tuning will have to
    absorb.
29. ~~**Caps on the two stacking innates.**~~ **Answered (m00819): capped as proposed, and explicitly tunable after
    playtesting.** Paladin: stacks only on heals that restore missing HP, **cap 10 (+50 armour)**. Knight: shield
    **cap 30 stacks (60 absorb)**. Both values live in class tuning data, not in code, because the owner expects to
    move them once the game is playable.
30. ~~**Dodge exclusion mechanics.**~~ **Answered, generalised and then refined (m00976, m01034): every class carries
    an excluded-stat list that blocks SELF-acquisition only.** Knight `Dodge`; sorcerer and assassin `Armour`. The
    list filters the player's own shop rows, level-up cards and any self-granting scroll or item; **armour granted by
    an ally still applies** (paladin aura included). This also settles the old global-vs-per-hero question in favour
    of **global shop minus the picking player's exclusions**.
31. **Does the affinity multiply the shop's flat bonuses too?** e.g. paladin +20% armour: does the shop's flat +2
    armour per level become +2.4, and does a scroll that adds armour get the same 1.2? Assumed **yes, all
    contributions in that category**, applied once — which makes affinities the strongest long-term investment and
    the reason a paladin should be the one buying armour.
32. **How is the draft run?** One-of-each is decided (m00846); the *order* is not. Options: **free pick with a live
    lock** (first to click a class owns it; simple, fast, no waiting — recommended), a **snake draft** (fairer,
    needs a lobby order and a countdown per turn), or **host assignment** (works for friends, bad for randoms).
    Recommended free-pick-with-lock, because the party is co-operative and the only real conflict is two players
    wanting the same class at the same second.
33. ~~**Does the numeric slot accept a flat trait, or only an affinity?**~~ **Answered by m00904:** the owner kept
    wizard cast range and cleric pickup range, so **any numeric self-modifier qualifies** — flat trait or affinity.
    Affinity remains the preferred shape where a class has a clear purchase identity.
34. ~~**Party-wide innate magnitudes.**~~ **Locked (m00931):** wizard +20% Exp, cleric pickup ×1.3, paladin +2
    armour, knight +5% max HP, sorcerer +1 Reroll, necromancer +10% Bounty, warlock +8% damage above 50% HP, rogue
    +10% Move Speed, assassin kill-rush +5%/cap +15%, ranger +15% Revive Speed. **These are now the level-20 values**
    (m00966 scaling below); they sum across up to four classes, so the dial if the party starts too strong is these
    numbers in class data (m00819) — not the shop.
35. ~~**Should party-wide innates scale?**~~ **Answered (m00966): yes, slowly.** `scale(L) = 0.25 + 0.75 ×
    MIN(1, (L−1)/19)` — 25% of full value at level 1, 100% at level 20. Full value at 20 because that is where a
    meta-less run ends, and because it sits after the level-10 imbue. Only the party-wide slot scales; numeric
    affinities and uniques stay flat (§5.10).
36. ~~**Minion damage is not a shop stat, and the necromancer's numeric slot is the price of that.**~~ **Answered
    (m00947): Minion Damage added as the 21st shop stat** — tier C, +5%/level, +50% at level 10, 130 base,
    14,734 to max; whole shop **234,618**. Minions use Minion Damage and **not** the player's Damage stat, which is
    why it is a separate stat. The **necromancer's numeric innate becomes Minion Damage ×1.2** (Ability Size was the
    stand-in and is now free). Open: the **warlock** also summons but giving it the same affinity would duplicate the
    necromancer's — it keeps **Max HP ×1.2** for now, and if that reads badly the fix is a second minion-flavoured
    axis rather than a shared one.
37. ~~**How do the excluded-stat classes survive mid-run?**~~ **Answered (m01034): ally armour applies.** Sorcerer and
    assassin cannot gain armour from their own shop, cards or scrolls, but ally-granted armour works normally — so a
    paladin in the party is a real solution, and solo they still have no mitigation route. Assassin also has dodge
    (15% at max shop); sorcerer has range. If either still dies to unavoidable chip damage on the final boss, the fix
    is the boss kit or their own abilities, **not** a quiet armour grant.
38. ~~**Are warlock demons also unhealable?**~~ **Answered (m01052): no — demons are healable.** The Death element
    exists precisely to unlock *undeath* for healing, which only makes sense if the line is **undead vs living**, not
    **minion vs player**. Demons are conjured living flesh: Mend, Hymn and Water heal them normally, and the summoner
    classes now have genuinely different support relationships — the warlock's swarm is disposable but mends itself
    through the party, the necromancer's army is permanent but needs a Death-imbued healer or the necromancer's own
    Soul Burst. Implementation: one `undead` flag on the minion base type, not one flag per class.
39. ~~**Does Death work on all healing, including heal-over-time and auras?**~~ **Answered (m01165): yes, every heal** —
    Mend, Hymn of Renewal (regen aura), Consecration (ground), Water's heal-over-time, and future heals. The aura case
    is the one that actually keeps an army alive, so it had to be included.
40. ~~**Can Death be imbued into a summon or a damage spell?**~~ **Answered (m01165, m01187): damage spells drain**
    (capped per cast); a **summon imbued with Death produces an undead minion** — it inherits the `undead` tag, so it
    leaves ordinary healing and takes bonus damage from Light. For the necromancer that is a no-op (already undead);
    for the **warlock** it converts a living, party-healable swarm into an unliving one that needs a Death healer.
    Same one flag on the minion base type, set at spawn from the summoning ability's imbue.
41. ~~**Are bosses executed?**~~ **Answered (m01165): no — bosses and minibosses are immune to execution effects, with
    no substitute burst.** An execute build shortens the road to the boss, never the boss. This also governs the
    assassin's Killing Blow, which keeps only its **+100% damage below 15% HP** against bosses.
42. **Is the necromancer's Death heal buff a class-level trigger or an ability-level one?** Assumed **class-level**:
    *any* Death imbue on his kit buffs **all** of his healing output (+10%, or +25% with double Death). The phrase
    "all his heals" points that way, and it makes a support-side necromancer a real build instead of an odd corner.
    Confirm before the doc encodes it.
43. **Execution cap value.** Formula proposed in §5.11: `max(source) + 0.5 × (all others)`, **cap 30%**. 30% is my
    recommendation (25% if executions feel frequent in playtest). Alternative considered and rejected as unreadable:
    probabilistic `cap × (1 − ∏(1 − Tᵢ/cap))`.
44. **Does the class execute count as a "other source"?** Assassin 15 + Death 10 gives 20%; refined Death 25 + 15 gives
    30% (capped). Proposed yes — the class execute is not privileged, only the largest source is.
45. **Double-imbue rate on elites past 10:00.** Proposed `clamp(0.10 × (minute − 9), 0, 0.50)` → 10% at 10:00 rising
    to 50% at 14:00. Needs a number before the doc.
46. ~~**Enemy Water heals its pack?**~~ **Answered (m01275): at full 100% effectiveness, and it cleanses the pack too,
    exactly as the player's Water does.** The owner's reasoning is the whole design rule for elites: *"Making them weak
    healers doesn't make them a priority."* If a full-strength healer proves oppressive in playtest, tune **pack size and
    the elite's own health**, not the heal percentage — weakening the heal turns a priority target back into scenery.
47. ~~**Do imbued enemies resist their own element?**~~ **Answered (m01263): yes — 50% damage reduction from their own
    element and complete immunity to its status.** This is why a second imbue at 15 matters: a mono-fire build meets a
    fire elite and fights at half output, so diversifying is the answer to a *threat*, not a checkbox.
48. **Are players exempt from execution?** Proposed **yes** — an enemy Death elite drains but never executes a player
    below 10% HP. Instant death at low health has no counterplay, and it contradicts "execution is for the horde".
49. **Which elements can which enemy families carry?** Proposed: all eight for elites, but **Death only on undead-family
    enemies** and **Light rare on living** (it reads as holy, not as a mortal weapon). Needs a family × element table.
50. ~~**Do martial classes need more than one weapon option?**~~ **Answered (m01300): yes — one weapon slot, but a
    *pool* of weapons that can appear in the draft mid-run**, so the player can swap the weapon and spend the other
    three slots on abilities. Written up in §5.8b with the shared pool and per-class allowlists.
51. **How many weapons may each class draw?** Allowlists currently give 2–4. More options = better run variety but a
    more diluted 3-card draft; working value **3**, revisit after the first playtest.
52. **Do hybrids share the martial weapon pool?** Recommended **yes** — a mace is a mace whether the cleric or the
    paladin holds it, and the overlap (mace, warhammer) is what makes the two hybrids feel related rather than parallel.
53. **Can slot 1 ever change kind?** Can a scroll put a cantrip on a knight, or a bow on a wizard? Recommended **no** —
    slot 1's *kind* (weapon vs cantrip) is a class property, and letting it drift deletes the magic/martial distinction
    the whole roster is built on.
54. ~~**Can a player stop being offered replacement cards?**~~ **Answered (m01327): yes — a "finalise build" button on
    the level-up screen**, after which no replacement cards (ability *or* weapon) appear for that player for the rest
    of the run. Rules written up in §5.4: per player, only at 4/4 slots, permanent behind one confirm, does not block
    imbues.
55. **Can a finalised build be unlocked?** Recommended **no** — the whole value of the button is that it is a
    commitment, and the level-up screen is paused, so the confirm press is free. If playtesting shows misclicks, the
    fix is a hold-to-confirm, not an undo.
56. **Should the auto-pick treat a locked build differently?** It already cannot hand out replacements (m00686), so a
    locked build's auto-pick pool and an unlocked build's safe pool are the same set. Assume **no special case** —
    worth confirming that a locked player's 30 s auto-pick still prefers upgrades over stat cards.
57. ~~**Are the rarity magnitudes right?**~~ **Answered (m01379): linear — Common ×1, Uncommon ×2, Rare ×3, Legendary
    ×4, Mythic ×5.** Effect recorded in §5.12: the average card rises to ×1.61 while the ceiling falls from ×7 to ×5,
    so the ladder adds power and removes swing at the same time. Discrete stats keep their own +1/+1/+2/+2/+3 ladder.
58. **Do ability cards really want rarity = level jumps (C+1 … M+5)?** Alternative: ability cards are always +1 and
    rarity is reserved for stat cards and weapons, which keeps the level curve linear and puts all the luck on stats.
    Recommend keeping the level jumps — "Arcane Blast +5" is the kind of spike the 1% is for.
59. **Do scrolls carry rarity too?** The owner said "cards and weapons"; scrolls are the run-defining behaviour axis
    (§5.7) and their tiers are already set by source (3:00 scroll vs miniboss reward). Recommend **no rarity on
    scrolls** — a randomised tier would blur the "miniboss gives better" promise that makes 5:00 and 10:00 matter.
60. ~~**Is Luck capped for the rarity roll?**~~ **Answered twice.** (m01406) Luck is a *number*, not a percentage — a
    count of points on the same footing as Reroll; the shop sells **+1 per level, 10 points max**; cards add +1/+1/+2/+2/+3
    on the discrete ladder; the rarity roll consumes points directly with **no cap** (Common absorbs the difference).
    (m01448) **The Luck stat is uncapped**, and so is its crit contribution as a *source*; the **total crit
    chance is capped at 50%** (m01599) — see §5.12. Watch list: Luck is the only stat that pays twice
    (rarity + crit); if it dominates, the levers are the cost tier or the 0.5%/point rate.
61. ~~**Does the numeric Luck need a display unit?**~~ **Answered (m01513): face shows `Luck +2`, detail shows the rest.**
    The detail layer prints `Luck 10 → 12 · Mythic 2.6% → 2.9% · crit +5.0% → +6.0%`; the face stays a bare count so it
    matches Reroll and Banish, and never pretends to be a percentage.
62. ~~**What happens when crit chance passes 100%?**~~ **Resolved (m01599): it cannot.** Total crit chance is capped at
    **50%**, so the overflow question is moot — see §5.12 for the reachability maths and for why crit *damage*
    becomes the post-cap axis. 63. **Can damage-over-time ticks crit?** §5.13 makes this unavoidable: if they can, a DoT card's printed delta must
    include the crit contribution; if they cannot (recommended), crit cards are suppressed for DoT-only abilities and the
    card must say `on hit` to be honest.
64. **Does Ability Size widen a `line`, or lengthen it?** Area is the stat (§5.2), so width is the consistent answer and
    length would collide with **cast range** (wizard trait). Widen-only means a "wide lane" identity is available later;
    confirming it now keeps the card printing `Lane width 2.0 m → 2.2 m`.
65. ~~**How much math does the card show?**~~ **Answered (m01513): the face states what the card is; the detail layer
    (hover / focus / hold) shows the arithmetic.** No DPS estimate on the face — the headline stays the stat being
    bought. Open sub-question: whether a DPS figure belongs in the detail layer at all, since it is the only number the
    player cannot verify by watching the screen (recommend **no**, and let the delta speak for itself).
66. **Do the shop rows get the same delta preview?** L4 says yes (`Cooldown 7.3 s → 7.0 s`), and it should also show the
    cost of the *next* level and the total remaining for that track (`5 levels left · 12,340 gold`). That is what makes
    a 21-stat shop decidable rather than a wall of percentages.

67. ~~**Is there a cap on ability-specific damage cards?**~~ **Answered (m01634): there is no cap.** The owner:
    *"lets not cap damage cards at 2, instead we can make enemies stronger or more numerous"*. The specific pool S
    may stack freely on one ability; the balance dial is **enemy HP and enemy count**, not a card restriction -
    see §5.15. Design consequence kept: because picks are the budget, S stacking costs card picks that would
    otherwise buy G or new abilities, so breadth is not strictly dominated (worked in §5.14).
68. ~~**Does uncapped crit run away?**~~ **Answered (m01599): the 50% cap removes the runaway.** At 50% chance and
    +210% bonus the crit factor is **2.55x** (was 3.10x at 100% chance), and the maximum reachable with +300% bonus is
    **3.00x**. What remains to watch is *ordering*, not ceiling: at the cap a Mythic crit-damage card is about +14.7%
    total damage against roughly +16% for a Mythic Damage card — close enough that neither dominates. If crit damage
    pulls ahead, the lever is its card magnitude (the x1.25 damage-type bonus), never the cap.
69. **Ranger's crit-chance affinity is half-dead at the cap.** `crit chance upgrades x1.2` is applied to the category
    total *before* the clamp, so it only helps a ranger reach 50% sooner and then does nothing. Options: keep it (strong
    early, dead late) or move the ranger's numeric to **crit damage x1.2** (grows forever, and crit damage is the
    post-cap axis). Recommendation: **swap to crit damage** — a ranger's precision should still pay in damage past the
    cap, not in more rolls. Not ruled. Crit is a third multiplier (`1 + cc(1+cd)`), and Luck raises cc with no cap
    (m01448). At 100% chance and +210% cd the factor is 3.10x on top of the two pools. The formula survives it; the
    question is whether the *endgame* is crit-or-nothing. Recommendation: leave uncapped, watch it, and if crit
    dominates shift the lever to card offer weights (fewer crit cards at high cc) rather than a cap.

**Added with the last three pools (m01738–m01762):**
- **#81 — warlock cantrip.** The class needs a slot-1 cantrip to satisfy the 10-card rule, so one existing card
  must go. Recommended: cut **Shadow Step** (both summon classes then share "no mobility, no barrier" as their
  hole, and the wall of bodies is the defence). Alternative: run 4 summons / 5 spells. Owner has not ruled.
- **#82 — dodge has no cap.** Bladestorm's +15% dodge, the rogue's dodge affinity, the shop's +15% and the
  Swiftness buff all stack. Recommended: **cap total dodge at 60%**, for the same reason crit is capped at 50% —
  an uncapped chance-based defence eventually makes a character unkillable rather than resilient. Needs a ruling
  before the stat table is final.
- **#83 — Backstab's "always a critical".** It is a guaranteed crit, not a crit-chance buff, so it does not touch
  the 50% cap. Under the §5.14 formula a 100% crit on one ability is a large, build-independent multiplier —
  acceptable only if its base is low enough that its *average* stays in line; the number is a playtest value.
- **#84 — Shadow Twin and Minion Damage.** The decoy scales with the assassin's own damage and is explicitly
  excluded from Minion Damage. That means the minion base needs a per-entity flag rather than a class-wide rule,
  and it should be the same flag the warlock/necromancer check.
- **#85 — does an elite's Death drain heal it, or only the player's?** Enemy elements were written symmetric
  (§5.11) except execution, which players are exempt from. Drain symmetry is unstated: a Death elite healing
  itself 10% of every tick is very different from a Death elite that only marks.
- **#86 — the ranger's crit-chance affinity is nearly dead** under the 50% cap (it reaches the cap sooner and then
  does nothing). Recommended swap to **crit damage x1.2**, matching the assassin; #69 raised this, still open.

## 7. Files in this workspace

| Path | What it is |
|---|---|
| `D:\Deepseek Workspaces\horde survival\HANDOFF.md` | this file |
| D:\\Deepseek Workspaces\\horde survival\\docs\\superpowers\\specs\\2026-11-16-horde-survival-design.md | **THE DESIGN DOC** - the shape of the game for a builder: intent, goals, anti-goals, constraints, approaches considered, the run, heroes, build system, elements, enemies, maps + bosses, meta hub, co-op, content budget, and what is left to the builder. **APPROVED by the owner (m01977, "let's build it from the plan")**; the §4 gate is satisfied. HANDOFF stays the source of truth for numbers. |
| D:\\Deepseek Workspaces\\horde survival\\docs\\superpowers\\plans\\2026-11-16-vertical-slice.md | **THE IMPLEMENTATION PLAN** written with `writing-plans` (m01978). 20 TDD tasks, Godot 4.7.2 GDScript only, project root `game/`, in-repo test harness, 2-player room-code slice ending at 300 s. Each task = Files / Interfaces / failing test / red run / implement / green run / commit. Ends at `TESTS 90 passed 0 failed`. |
| `D:\Deepseek Workspaces\horde survival\docs\testing-results.csv` | **THE TEST LOG** — one row per completed task: date, green commit, cumulative passing tests, the RED run before it, defects that task surfaced, and a note. **Append a row when each task's suite goes green, then re-run the report script.** |
| `D:\Deepseek Workspaces\horde survival\docs\testing-results.md` | generated table view of that CSV (do not hand-edit) |
| `D:\Deepseek Workspaces\horde survival\docs\testing-progress.png` | generated chart: cumulative passing tests per task against the 90-test target, plus defects surfaced per task |
| `D:\Deepseek Workspaces\horde survival\tools\testing_report.py` | generator for the `.md` and `.png` (Pillow only, no matplotlib; run with the DSH Python in §3) |
| `D:\Deepseek Workspaces\horde survival\game\` | the Godot project — `core/`, `ability/`, `cards/`, `combat/`, `progress/`, `scenes/`, `tests/`, `assets/` |
| `D:\Deepseek Workspaces\horde survival\meta-progression-tuning.xlsx` | live tuning workbook: **Meta shop** (21×10 grid, editable per-level cells, formulas for every cost and total), **Power check** (2.85× damage / 2.25× minion throughput, live), **Execution maths** (the §5.11 stacking formula with editable inputs + 8 worked cases, and the enemy imbue/double-imbue ramp by minute), **Open questions**, **Class bases**, **Class innates** (three-slot rule + party-wide scaling table), **Weapons** (10-weapon pool, arc/reach/cadence/cleave/allowlists), **Rarity** (weights, `k` per Luck point, chance table, expected hits, magnitude ladder), **Legibility** (§5.13 card template, 21-stat display table, emitter × stat compatibility matrix, the four blocking questions) |
| `D:\Deepseek Workspaces\horde survival\build_tuning_sheet.py` | generator for that workbook (openpyxl; run with the DSH Python in §3) |

Workbook editing notes: formulas are written by openpyxl and then recalculated with
`soffice --headless --calc --convert-to "xlsx:Calc MS Excel 2007 XML"` so cached values exist.

## 8. Process state — read this before doing anything

The owner's `~/.dsh/AGENTS.md` mandates the Superpowers skill collection. The active process skill is now
**`subagent-driven-development`** (chosen by the owner at m02050: "lets do it via 1").

- **WHERE THE WORK IS:** a second milestone is in progress on branch **`milestone/fifteen-minute-run`** (cut from
  `ab661e4`): the 15-minute run, a 4-slot draft, a second hero and the meta shop. Design
  `docs/superpowers/specs/2026-11-26-fifteen-minute-run-design.md`, plan
  `docs/superpowers/plans/2026-11-26-fifteen-minute-run.md` (24 tasks, contract **228** tests), ledger
  `.superpowers/sdd/2026-11-26-fifteen-minute-run/progress.md`. **Tasks 1–11 are done; the suite is at
  `TESTS 163 passed 0 failed`** (`392ea44`, log commit `aa5de50`). Live and unit-tested but **not yet wired into
  the playable run**: `RunModifiers` + the 18-scroll catalogue, the modifier seams in
  `DamageModel`/`Ability`, `MeleeArc`, `Blessing`, `Aura`, elites, `Timeline`/`due_events`/`RUN_END = 900`,
  `Reliquary`, `ScrollPool`, `RunProfile`, `RunHooks`. Task 7 retired `RunClock.SLICE_END`, so the playable
  slice's clock now runs to 15:00 with nothing ending the run — the boss and the run-end wiring land in Tasks 12
  and 20.
  The **shipped playable build** is still the phase-1 solo slice on `slice/vertical-slice` at `63f3aac`, with
  `TESTS 95` at the time and `builds\windows\HordeSurvival.exe` as a release export. Read `CODEX_HANDOFF.md` for
  the present-tense status; this section keeps the design history and the working method.
  Each task: brief (`sdd.ps1 brief N`) → implementer subagent (always `provider: "deepseek-account"`,
  `model: "deepseek-flash"`) → I re-run the suite myself → review/fix loop → defect row in the ledger → append to
  `docs/testing-results.csv` and re-run `tools/testing_report.py`. Defects D1–D61 are logged; every one was caught
  by a review, an audit or an implementer refusing to improvise, never by a red suite.
  Standing rulings: the test total is a contract; never round-trip a UTF-8 file through PowerShell 5.1 or
  `Path.write_text` (both rewrite line endings); docs commits are batched between tasks, never made while an
  implementer runs; briefs are regenerated after any plan edit.
- **SCOPE CHANGE — the first playable is single-player; co-op is phase 2** (owner, m03682). The plan's run
  loop is written around one player, one build and one ability, and the plan audit found no join step, so
  the build this plan produces cannot be two-player. The owner chose speed to a playable build over
  re-architecting now. `RoomCode`, `Transport`/`EnetTransport`, `Snapshot`, `SessionModel` and `RunHost` are
  therefore built and tested in phase 1 with **no caller in the shipped build** — do not mistake them for
  live features. Phase 2 (a short separate plan) wires them into real two-player pause + lockstep levelling
  + shared XP + 30 s auto-pick, and is where those get proved. Costs roughly 1–1.5 weeks, moved out of
  phase 1. The slice's acceptance test is now: one wizard, 60 enemies, eight imbues, working cards, 5:00
  clock, 60 fps on the dev box.
- **Three read-only plan audits have run** (before Tasks 4 and 13, plus a third pass on Task 13's own
  script). They are worth their cost: the first found ten defects including a Task 20 listing that would
  have shipped a run that never casts; the second found sixteen, including a shipped scene that never calls
  `start_run()`, a level-up screen that is never instantiated (permanent softlock on the first level), and
  `ability.level` never being fed from the build; the third found that `CardScreen` never instantiated a
  `CardView`, so the screen would have rendered **no cards** while auto-picking after 30 s. Audit before
  dispatching a task's neighbours, not after.
- **Standing engine facts** (each cost a blocked task): an unparented `Node3D` reports `global_position` as
  the origin and logs `!is_inside_tree()`, and a child added inside `SceneTree._initialize` reports
  `in_tree == false` for the first frame — use the `is_inside_tree()`-else-`position` guard; **`@onready`
  never fires in the harness** for the same reason, so scripts must use `get_node("…")`; `Array.filter()`
  returns an untyped `Array`, so assigning it to `Array[float]` is a runtime error — use `.assign(...)`.
- **Test-strength traps found so far** (each shipped green before being pinned): a round-off within the
  epsilon, a constant result cap that hid which operand was clamped, ladder tests that checked indices 0/2/4
  only, a `roll()` that could always return the same index, `event_kind` that was only ever `"hit"`, a death
  test that recorded a boolean, a ring assertion whose offset let an origin-centred mutant pass ~6% of runs,
  a card screen whose `_process` could be deleted, a chooser test whose "safe" card sat first so `offers[0]`
  passed as the chooser, and a boundary assertion that ticked 29.9 + 0.1 — which on 4.7.2 leaves +1.4e-15,
  so neither `<=` nor `<` fired and the test proved nothing (use binary-exact ticks: 29.0 + 1.0).
  Ask of every test: what single deletion makes this fail, and with what exact message?
- **External hazard:** at 19:04:39 on 2026-11-16 an unknown process rewrote `game/combat/spawner.gd` with a
  character-level corruption; the reviewer detected and restored it. Always `git status` and re-run the
  suite before dispatching, and treat unexplained worktree writes as a hazard rather than your own mistake.
- **Test counts are a contract.** Every task pins a cumulative total (68/72/79/82/86/88/90 remain). New
  assertions go inside existing `test_*` functions; adding a function re-chains every later total and the
  plan's expected-output lines.
- **Retired history (do not re-open):** the design gate. The design doc was approved at m01977
  ("let's build it from the plan"); the plan exists and is the authority for build order. The old rule was
  "nothing gets built until the design doc is approved" — satisfied.
  - Original **HARD GATE: nothing gets built until the design doc is approved.** No product code, no
    scaffolding, no installing dependencies, no Godot project. Reading, exploring and design artifacts were fine.
  - A **spike** may be built only if the owner explicitly says yes. One was offered (a throwaway look
    test: grey-box arena, one wizard, 60 outlined enemies, one fireball, one outline shader) and was
    **not** accepted.
  - This is a **project-sized** piece of work, so the full written design + a builder-check subagent pass
    (`C:\Users\Clintoris\.dsh\skills\brainstorming\builder-check-prompt.md`) was expected before handover.
    That pass ran (m01942-m01946) and its ten questions are answered in the doc's §14.
- The workspace **is** a git repo (`git init -b main` in Task 1), initial commit `98339e6`; work happens on
  branch `slice/vertical-slice`. `.superpowers/` is gitignored — the ledger and briefs live there but do not
  reach the product history.

## 9. House style for future agents

- Windows / PowerShell (`pwsh`) is the shell. Multi-path commands are easier batched in one call.
- The owner moves fast and answers with mechanics, often skipping direct questions — take the
  unanswered one as a proposal of your own **stated out loud**, rather than re-asking repeatedly.
- Numbers are argued with, not praised. Push back with a specific counter-number.
- Keep design content in Data/resources later, not in scripts: elements, stat curves, card pools.
- GDScript only (standard Godot build, no .NET).

## Cleric sustain (decided 2026-11-27, owner)

- **No self-heal from his own spells while allies are present.** Mend, Absolution and
  every targeted heal skip the cleric when anyone else is in the party.
- **Solo fallback (owner, m07192): a targeted heal heals him at 50% when he is alone.**
  The solo slice has one body, so without this the cleric's two heal buttons would do
  nothing at all. Co-op keeps the full restriction.
- **No self-heal from his own spells.** Mend, Absolution and every heal that targets
  a body other than himself skip the cleric. The one exception is standing inside his
  own aura (Hymn of Renewal, Sanctuary), which is the reward for holding ground.
- **Higher natural regeneration.** His class row's `regen` is raised above every other
  class (wizard 0, cleric 0.3 -> the "higher" value is set when the healing pass lands);
  regen is his floor, not his engine.
- **Early game: a rescue tool, not a wall.** At run start a heal is worth roughly one
  second of contact damage from the crowd around the target, on a several-second
  cooldown, so a second spike cannot be covered immediately. His job early is to pull a
  player out of a momentary bad situation, not to hold a position.
- **Late game: he CAN out-heal, if the run feeds him.** Owner ruling (m07179): with good
  upgrades he should be able to out-heal the horde in the late run, but that must be
  *earned* and never guaranteed. Mechanism: `heal_mult` grows from ability levels, heal
  cards and scrolls, while incoming damage grows on the authored enemy ramp; the two
  curves are tuned so a cleric who drafted healing overtakes the horde in the last third
  of the run, and one who drafted damage does not. No hidden scaling - it is the same
  `heal_mult` the player can see on a card.
- **Solo consequence:** with no allies and no aura, the cleric's only sustain is regen,
  so his solo power budget sits in the mace and the damaging half of Absolution.

## Cleric model brief (asked 2026-11-27, m07217)

Owner: "give the cleric his own unique model in the same art style as the rest of the game".
Where it goes: `game/visuals/actor_visual.gd` already owns one enum, `ActorVisual.Model`,
and one builder per character (`WIZARD` today) plus the shared outline shell. Add
`Model.CLERIC` and a `_build_cleric()` beside the wizard builder; `game/player/wizard.gd:_ready`
sets `rig.model` from the chosen class, so the cleric path is one assignment, not a new scene.
Style rules: low-poly primitives, flat vertex-colour palette, unshaded-ish toon shading, and the
same black outline shell every other body wears (scaled duplicate with `cull_front`) - no new
shader.

Silhouette must read differently from the wizard at 20 m and from behind:
- **Mitre**, not a pointed hat: a wide, tall trapezoid with a vertical gold band, flat-topped,
  so the head shape is instantly not the wizard's cone.
- **Robe** built from a tapered cylinder to the ankles, wider at the hem than the wizard's, with
  a **stole** (two narrow ribbons) down the front in cream - a vertical accent the wizard lacks.
- **Mace** in the right hand: short haft plus a blocky flanged head, held low, versus the wizard's
  staff which is tall and central.
- Palette: deep blue-violet robe, cream stole and mitre band, muted gold trim, skin tone shared
  with the wizard so they read as the same world.

Animation: reuse the existing pose path (`pose(facing, speed, delta, cast)`) - same walk bob and
cast lunge; the mace swings on cast instead of the staff raising. No new rig.


## Ten-class roster (2026-11-28)

All ten launch classes are now selectable on the hero screen and walk into the meadow with their
own generated body: wizard, cleric, paladin, knight, rogue, assassin, ranger, sorcerer, necromancer,
warlock. Spec: `docs/superpowers/specs/2026-11-28-ten-class-roster-design.md`; plan:
`docs/superpowers/plans/2026-11-28-ten-class-roster.md`.

- Eight bodies in `game/visuals/actor_models_roster.gd` (`class_name ActorModelsRoster`), dispatched
  from `ActorVisual._model_parts` via `ActorVisual.model_for_class`, which is total over the ten ids
  and reports a loud error (not a wizard) for anything else.
- Per-class walk and fallback attack styles in `ActorVisual._profile` (cast, swing, overhead, thrust,
  stab, draw, incant) consumed by the shared `pose()`; the enemy branches are untouched.
- Ten rows in `game/classes/classes.json` with the spec stats and three innates each. The class
  stat deviation is seeded into `build.stats` as Move Speed / Cast Speed / Critical Chance at
  `Main._build_member`, so the two shipped classes shift too (wizard +5 cast, cleric -5 move).
  Twenty-four innates are marked `deferred: true` (plus cleric's Martyr's Grip) and are shown as
  "(soon)" on the hero screen; their behaviour systems are not in this slice.
- Eight first-pass kits in `game/classes/{paladin,knight,rogue,assassin,ranger,sorcerer,necromancer,warlock}.json`,
  ten rows each, row 0 the opener in `game/classes/class_openers.json`. The cleric stays at nine rows:
  Rally needs a revive-channel system that does not exist.
- Nineteen rows name an effect with no live form in this slice and therefore resolve to a generic
  cast or nothing: rogue Dash, Shadowstep, Smoke Bomb; assassin Ghost Step, Shadow Twin; ranger
  Barbed Net, Backstep; necromancer's five summons and Grasping Hands; warlock's five summons and
  Hellgate. The spell-animations slice is the follow-up that implements those shapes.
- Hero select is a two-column grid plus a detail panel (HP, Move, Damage, Cast, Crit and the three
  innate labels). Armour is shown nowhere because nothing in combat consumes it yet.
- Two approximations the playtest will notice: the cleric's mace now swings on cast (it lives in the
  right arm, so the old wizard-style lunge looked like a left-hand cast), and class stats are build
  stat deltas rather than a separate baseline layer.
- Suite is `TESTS 741 passed 0 failed` (the merged tree also carries the icon-first hud and spell-help slices).
