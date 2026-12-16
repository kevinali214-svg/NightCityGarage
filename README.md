# Night City Garage (v0.2.0)

A Cyber Engine Tweaks mod for Cyberpunk 2077 that adds fuel, wear and per-class handling to the
vehicles you drive. It is a standalone mod. It does not need Night City Menu.

## Requirements
- Cyberpunk 2077 (tested against patch 2.x)
- [Cyber Engine Tweaks](https://www.nexusmods.com/cyberpunk2077/mods/107) 1.38 or newer
- [Codeware](https://www.nexusmods.com/cyberpunk2077/mods/7780) (recommended). The dashboard HUD is
  drawn with the game's own UI widgets through Codeware. Without it, a simpler HUD is drawn by CET
  instead.

## Install
1. Install Cyber Engine Tweaks.
2. Unpack the zip into the game folder (the one with `bin` and `r6` in it). The mod's files land in
   `bin\x64\plugins\cyber_engine_tweaks\mods\NightCityGarage\`.
   A mod manager (Vortex, MO2) does the same.
3. Start the game and open the CET overlay (`~` by default). The **Night City Garage** window is there.
4. In CET's **Bindings** tab, bind **Refuel / repair** to a key. You can also bind **Show / hide the
   fuel HUD**.

**Upgrading from a test build called "Vehicle Overhaul":** the mod folder is now `NightCityGarage`
instead of `VehicleOverhaul`. Copy `config.json`, `vehicles.json` and `stations.json` from the old
folder into the new one if you want to keep your settings, fuel levels and found stations. Then
delete the old `VehicleOverhaul` folder so that only one copy loads. Fuel and condition are also
stored in your saves, so they come back either way. The hotkeys must be bound again in CET's
Bindings tab, because CET keeps bindings per mod folder.

To uninstall, delete the `NightCityGarage` folder. Your saves are not harmed. The mod only writes a
few quest facts named `vo_...`, which the game ignores without the mod.

## Features

### Fuel
- Each vehicle has its own tank. Tank size and consumption depend on its class: car, bike,
  truck / van, or sports car.
- Fast driving and hard acceleration use more fuel. So does sitting in the driver's seat with the
  engine idling.
- When the tank runs dry the engine dies and stays off until you refuel.
- A warning appears when fuel runs low, at 15% by default.
- **Refuelling at gas stations:**
  - The game has no list of gas stations that a mod can read, so the mod finds them by their pumps.
    Drive slowly past the pumps and the spot is remembered as a station ("Gas station found").
    Every pump it sees is remembered, so you can refuel at any of them.
  - You can also save any spot as a station yourself, on the **Stations** tab.
  - At a station, press your **Refuel / repair** key, or use the buttons on the **Vehicle** tab.
- **Roadside delivery:** away from any station, the same key brings fuel to you at a higher price,
  3x by default. You can turn this off.
- If you can't afford a full tank, you get as much fuel as your eddies cover.

### Wear
- Condition drops with distance and with crash and gunfire damage.
- A worn vehicle loses power and grip, down to 60% of normal by default. Below 35% condition the
  engine sometimes stalls for a few seconds, and it uses more fuel.
- Repair at a gas station for eddies. By default a repair also fixes the bodywork and glass.

### Handling per class
- Power, brakes and grip multipliers for cars, bikes, trucks and sports cars.
- The changes go into the game's vehicle data, and the game only reads that data when a vehicle
  appears. **Summon your car again (or get a new one) to feel a change.**
- Turning the mod off puts every original value back.

### Dashboard HUD
- Fuel and condition gauges appear beside the game's speedometer while you are in the driver's
  seat. They are drawn in the game's own HUD style: Rajdhani font, HUD red labels, segmented bars,
  cyan when fine, amber when getting low, red when critical.
- **Fuel:** a slanted segmented gauge with a pump icon, the percentage and the estimated range in
  km. It turns amber under 25%. Below the low-fuel level (10% by default) it turns red and pulses,
  and a one-time **LOW FUEL** message appears.
- **Condition:** a slimmer gauge with an engine icon. A **NEEDS REPAIR** tag shows under 50%.
- **At a gas station:** a game-style prompt with the key and the price, e.g.
  `[F]  REFUEL & REPAIR  €$ 1082`. CET doesn't tell mods which key you bound, so choose the key to
  show under HUD > "Key shown in the prompt".
- Refuelling, repairs, an empty tank, a stalled engine and newly found stations each get a short
  game-style message.
- The gauges fade and slide in and out, and their values ease to new levels. Turn this off under
  HUD > Animations.
- **Hidden automatically** in menus, inventory, the map, the pause screen, photo mode, scenes,
  braindances, tutorial pop-ups and loading screens.
- You can move the gauges (anchor corner plus left/right and up/down offsets) and change their size
  and the faint shade behind them. They scale with your resolution and sit correctly on 16:9 and
  21:9 screens.

### Settings window
- It opens with the CET overlay and is styled like Night City Menu.
- Every number the mod uses has a control, and every control has a tooltip.
- Each section has its own reset button.
- While the window is open, the HUD shows a live preview, even on foot.
- Settings are saved to `config.json` in the mod folder.

### Saving
- Fuel, condition and odometer are stored in two places:
  - in the save itself, as quest facts, so loading an older save brings back that save's fuel and
    condition;
  - in `vehicles.json`, as a fallback for vehicles a save has no record of.
- For your own vehicles, state belongs to the model. Your Archer Hella has one tank, however often
  you summon it.
- A vehicle you don't own (stolen, borrowed or a quest car) gets its own temporary tank. It starts
  at the "new vehicle" fuel level and is not saved.
- Found and saved stations are kept in `stations.json`.

## Known limits (v0.1)
- **Gas stations must be discovered.** Pump detection depends on how the game names the pump
  objects. If no station is ever found, use **Stations > Troubleshooting > Scan** next to a pump and
  report what it lists. Saving spots by hand always works.
- **Handling applies from the next time a vehicle spawns.** The engine, drive and wheel data are
  shared between models, so a multiplier can also affect NPC traffic of the same model.
- Wear only lowers power and grip on engine and wheel data that a single one of your vehicles uses.
  Data shared with your other cars keeps the class multiplier alone, so one car's wear can't spread
  to the others. Fuel use and stalls still follow each car's own condition.
- Only the driver's seat counts. Riding as a passenger uses no fuel.

## For developers
```
src/init.lua            entry point: main loop, prices, CET events and hotkeys
src/modules/config.lua  every tunable (one SCHEMA list; the settings window is drawn from it)
src/modules/state.lua   per-vehicle fuel / condition / km: vehicles.json + quest facts in the save
src/modules/vehicle.lua every call into the game (protected; the only module that touches the game)
src/modules/handling.lua TweakDB multipliers per class, with full restore
src/modules/stations.lua pump detection, saved stations, nearest-station lookup
src/modules/hudmodel.lua dashboard HUD layout, animation and toasts (a list of shapes; no game calls)
src/modules/inkhud.lua  draws those shapes as the game's own ink widgets on the HUD layer (Codeware)
src/modules/hud.lua     ImGui fallback for the same shapes when ink cannot be used
src/modules/anim.lua    easing helpers
src/modules/theme.lua   settings-window theme (from Night City Menu) and the HUD colours
src/modules/settings.lua the CET settings window
src/modules/gui.lua     guarded ImGui: closes whatever a failed draw left open
tools/test.ps1          LuaJIT compile + mock CET runs (full, bare, 5x chaos)
tools/deploy.ps1        test, then copy into the game (then "Reload All Mods" in CET)
tools/package.ps1       test, then build dist/NightCityGarage-<version>.zip
```

```powershell
powershell -ExecutionPolicy Bypass -File tools\test.ps1
```

License: MIT (see LICENSE).
