# Lumen Deep

Pip, Mica and Sol are the first Glimmers to wonder what they could make. They begin with bare paws, wild sunberries and golden reeds. They share a Simple nest and know how to weave another. They have no tools or stockpile. Two loose stones lie at opposite ends of the ledge.

![The starting grove](preview.png)

## Play

On this PC, double-click **Play.cmd**. The launcher imports assets before starting the game. It uses the installed Godot 4.7 executable, with a fallback to `godot` on PATH. To edit the game, import **project.godot** in Godot 4.7 and press **F5**.

**Space** pauses time so you can plan. **P** opens the population panel and 24-block daily schedule. **H** opens the field guide. One cycle takes two minutes (1,200 ticks) at 1×.

## Stone Age progression

1. Press **1** (**Gather**) and click a golden reed clump. Each cut drops 2 kg of fiber.
2. Idle Glimmers haul fiber and loose stones to the starting nest. Mark a pile with **Gather** to prioritize it. The **Free** column includes loose materials within reach, so you can spend them immediately.
3. Press **R** to open Research:
   - **Fiber binding** (1 RP, fiber) unlocks **Ladder** (2 RP; costs 2 kg fiber per tile).
   - **Leverage** (2 RP, stone) unlocks **Stone pick** (2 RP + 1 kg stone + 1 kg fiber) and **Floor** (2 RP; costs 2 kg stone per tile).
   - **Simple nest** is known from the start and costs 4 kg of fiber on three open tiles over solid ground.
4. Once you invent the **Stone pick**, Glimmers gain level 1 digging to mine rock, sunstone and deeper minerals. You can equip or unequip unlocked tools per Glimmer in the **P** panel's **Tool** column.
5. Reach the Stone Age settlement milestone by inventing the **Stone pick** and having at least two Simple nests, a ladder and a stone floor, then continue exploring for the three purple lumen cores.

## Material piles and global inventory

The left panel tracks **Loose** materials on the ground, **Stored** materials in nests, and **Free** materials available to spend. **Free** equals all reachable loose and stored stock minus active construction reservations. Carried loads and materials already delivered to a construction site are excluded. The top bar and research costs use this same free amount.

Placing a building reserves its cost and creates a **Supply** phase followed by a **Build** phase:

- The scheduler evaluates the complete navigable walking route (`Glimmer -> Material source -> Construction site`), including ladders, ledges and adjacent interaction cells, and retains the chosen source.
- The assigned Glimmer travels to that source, carries up to **10 kg** as an adult or **5 kg** as a hatchling, and delivers to the site across as many trips as needed. If the chosen source is depleted, moved or blocked, the Glimmer recalculates the shortest remaining route.
- A turquoise bar shows delivery progress and a gold bar shows building progress. Hover over a site to see exact kilograms and phase. Once all materials arrive, the job hands off to the **Build** phase so any nearby worker can finish construction.
- Canceling an order releases uncollected reservations, drops carried cargo where the worker stands, and drops already-delivered materials at the site.

| Source | Drop | Dig level |
| --- | --- | --- |
| Golden reeds | 2 kg fiber | Gather |
| Brown dirt | 2 kg dirt | 0 (bare paws) |
| Rock | 3 kg stone | 1 (Stone pick) |
| Sunstone | 8 kg sunstone | 1 (Stone pick) |
| Purple core | 1 kg lumen core | 1 (Stone pick) |

Each Simple nest stores up to **40 kg** of dry materials and **4 food units** (300 kcal each = 1,200 kcal). Excess stays on the ground. When a supporting tile disappears, items fall and stack on the next solid surface.

![Loose fiber, dirt and gray stones waiting to be gathered](materials.png)

## Research

Completed harvests, meals, deliveries to storage or construction sites, digging, construction, rest and egg laying each earn 1 RP. Walking, issuing orders, canceling orders and passive plant growth earn none. Fiber, dirt and fruit are basic resources. The first discovery of stone, sunstone or a lumen core adds 2 RP per material.

The **R** panel separates **Theories** from **Inventions**. Read the amber requirements to see what is missing, then click the gold RP button to learn. Building material costs are separate from research costs (except the Stone pick, which consumes 1 kg stone and 1 kg fiber when invented).

![Theory and invention requirements](research.png)

## Job assignment, tools and unreachable orders

- **Individual tools & dig levels**: Bare paws dig level 0 (dirt). The **Stone pick** enables level 1 digging. Click any Glimmer's **Tool** slot in **P** to toggle between unlocked tools and `None`. Dig orders that no Glimmer can currently dig are rejected with a red flash; if the last qualified Glimmer unequips their tool, pending dig orders requiring that level are canceled.
- **Reassignment**: Before work starts (and before construction cargo is picked up), a closer qualified Glimmer can take over an untaken or in-transit job. Once digging, building or carrying site cargo begins, the active worker stays committed.
- **Unreachable jobs**: Orders that are currently blocked by solid terrain or missing ladders remain queued rather than failing. Hover over an order to see `! Too far to reach · Order queued`; workers pick it up automatically as soon as a path opens.
- **Hungry workers**: When a Glimmer becomes hungry, it checks for reachable food and prioritizes eating if any is accessible. If no food is currently reachable (for example, behind a dirt block), it keeps working eligible jobs and periodically re-evaluates food availability, switching to eat as soon as a path to food opens.

## Natural food, storage and schedules

Three native sunberry bushes grow in the starting grove. Each bush ripens **600 kcal** (2 food units) every 30 seconds (**2,400 kcal per cycle**, up to 3,600 kcal stored on the bush), for **7,200 kcal per cycle** total — naturally sustaining **six adult Glimmers** under normal feeding. Their leaves also release oxygen into nearby open cells.

- **Adult consumption**: **1,200 kcal per cycle** (1,500 kcal/cycle while Well Fed).
- **Hatchling consumption**: **600 kcal per cycle** (750 kcal/cycle while Well Fed) until maturity at cycle 4.
- **Storage & spoilage**: Select **Gather** on a ripe bush to pick its fruit onto the ground. Idle Glimmers haul loose fruit into reachable Simple nests. Each food unit holds **300 kcal**, and each nest stores **4 food units (1,200 kcal)**. Unpicked fruit stays fresh; loose fruit spoils in 1 cycle, and stored fruit spoils at half speed (2 cycles). The top bar shows total available calories across bushes, loose fruit, stored food and carried fruit.
- **24-block daily schedule (`P`)**: Each cycle is divided into 24 equal blocks (`Work / Auto`, `Eat`, `Sleep`). Click or drag across blocks to paint, or pick a preset (`Auto 20%`, `1 Meal + Sleep`, `2 Meals + Sleep`):
  - **Work / Auto** (default): Glimmers eat automatically at **20% hunger** (360 kcal) up to **1,440 kcal** (satiated, no extra burn) and sleep at **20% stamina** in a nest bed (up to 3 per nest, recovering faster than on the ground).
  - **Eat**: Glimmers feast to **1,800 kcal**, gaining **Well Fed** for one cycle (+25% work speed, 2× egg progress, and +25% calorie burn).
  - **Sleep**: Glimmers head to a nest bed to recover stamina.

![Life in the nest](population.png)

| Stage or condition | Effect |
| --- | --- |
| Hatchling | Can take jobs immediately. Consumes 600 kcal/cycle and carries 5 kg. Matures at 4 cycles of age. |
| Fed adult | Consumes 1,200 kcal/cycle and carries 10 kg. Gains an egg after 26 cycles of fed adult life across a 40-cycle lifespan. |
| Well Fed | Triggered by feasting to 1,800 kcal on scheduled Eat blocks. Grants 2× egg progress, +25% work speed and +25% calorie burn for 1 cycle. |
| Starving | At 0 kcal, egg progress stops and work speed halves. Half a cycle at 0 kcal is fatal. |
| Egg | Incubates for 3 cycles before hatching. The colony survives as long as one Glimmer or egg remains. |

The three founders begin at maturity (4 cycles). Egg progress is individual and inherits the parent's coat color. Air spreads through open cells; below 15% local oxygen, Glimmers draw on their breath reserve and seek fresher air when possible. Use **O** to inspect oxygen levels.

## Toolbar, controls and customizable shortcuts

The bottom toolbar is organized into **Actions** (`Gather`, `Dig`, `Clear`) and **Buildings** (`Simple nest`, plus `Ladder` and `Floor` once researched).

- **Toolbar number hotbar (`1`–`9`, `0`)**: Right-click any action or building button on the toolbar (or hover and press `Ctrl+number`) to assign it to a number key. Press `Backspace` or `Delete` while assigning to clear a button's number. Starting a new game or loading a save resets the toolbar to **Actions → Gather** while preserving your custom shortcuts and hotbar assignments.
- **System shortcuts (`Esc` → Shortcuts)**: Rebind system keys (`Research`, `Population`, `Pause / Resume`, `Air overlay`, `Recenter`, `Mute sound`) or reset all shortcuts and toolbar numbers to defaults. Preferences save automatically to `user://keybinds.cfg` and `user://hotbar.cfg`.
- **Saves**: One manual save at `user://outpost.dat` (`F5` save, `F9` load). Loading pauses play.

| Input | Action |
| --- | --- |
| Left click or drag | Place orders (drag vertically for ladders, horizontally for floors) |
| Short right-click | Quick-cancel 1 queued tile or dismantle 1 structure |
| Right-click on toolbar button | Assign a number key (`1`–`9`, `0`) to that action or building |
| `1` / `2` / `3` / `4` / `5` / `9` (default hotbar) | Gather / Dig / Simple nest / Ladder / Floor / Clear |
| `R` / `P` | Research / Population & 24-block schedule |
| `O` / `H` / `M` | Air overlay / Field guide / Mute sound |
| `WASD` or right / middle drag | Pan camera |
| Mouse wheel / `Home` | Zoom at pointer / recenter |
| `Space` | Pause or resume at selected speed |
| `F5` / `F9` | Save / load |
| `Esc` | Cancel drag, open menu or close modal |

## Development

The simulation runs at 10 ticks per game second in `colony.gd` (1,200 ticks = 1 cycle). Glimmers walk and climb 5 tiles per game second. Rendering uses a cached cave layer in `cavern.gd`, animated sprites in `actors.gd`, and a separate interface in `hud.gd`.

Run all automated test suites from the project folder with Godot 4.7:

```powershell
godot --headless --import
godot --headless --script res://tests/origins.gd
godot --headless --script res://tests/life.gd
godot --headless --script res://tests/smoke.gd
godot --headless --script res://tests/logistics.gd
godot --headless --script res://tests/orders.gd
godot --headless --script res://tests/ecosystem.gd
```

All tests use isolated temporary paths so they never modify your saved game, keyboard shortcuts or hotbar configuration.
