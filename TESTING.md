# Night City Garage: in-game test list

The automated tests (`tools\test.ps1`) run the mod in a mock CET. These checks need the real game.

1. **Loads:** load a save. The CET console shows `[NightCityGarage] 0.2.0 loaded` and no errors. The
   **Night City Garage** window opens with the overlay.
2. **Hotkeys:** bind **Refuel / repair** in CET's Bindings tab. Bindings made under the old name
   (VehicleOverhaul) do not carry over.
3. **Driving:** drive one of your own cars. The gauges appear beside the speedometer, in the game's
   font and colours, and fade in. On the Vehicle tab, fuel and condition go down at a sensible rate.
   - At 3440x1440: the gauges must not overlap the speedometer. If they do, adjust HUD > Move
     left/right and report the value that looks right, so the default can be fixed.
   - The CET console must not show "native HUD unavailable". If it does, the simpler ImGui HUD is in
     use; report the message.
4. **HUD hidden:** open the map, inventory, pause menu, photo mode and a braindance. The gauges are
   hidden in all of them. They also hide during a quest scene in a car. They must **not** hide while
   you drive normally; if they do, say so, because scene detection would be the cause.
5. **Preview:** on foot, open the CET overlay. The gauges show with sample values while the Night City
   Garage window is open, and move as you drag the HUD sliders.
6. **Station detection (biggest open question):** pull slowly into a gas station. "Gas station found"
   appears, and the `[KEY]  REFUEL  €$ …` prompt shows above the gauges. If it never does, go to Stations > Troubleshooting > Scan next to a pump and report what it
   lists.
7. **Refuel and repair at a station:** your eddies go down by exactly the price shown, and a repair
   fixes the bodywork and glass.
8. **Empty tank:**
   - run the tank dry: the car stops and won't restart;
   - roadside delivery refuels it at 3x the price;
   - get out and back in with a dry tank: still dead; refuel: it starts.
9. **Wear:** set condition low (crash a lot, or raise "Wear per km"). The engine stalls now and then,
   and a repair stops it.
10. **Handling:**
   - set Sports cars > Power to 1.5, summon your car again: it pulls harder;
   - untick "Mod enabled" and summon again: it is back to normal.
11. **Saves:** save, drive until the fuel drops, then load that save. Fuel goes back to the saved
    amount.
12. **Stolen car:** take a traffic car of a model you own. It has its own tank and does not change
    your car's fuel.
13. **Upgrade from the old name:** after deploying, `mods\VehicleOverhaul` is gone (or at least has
    no `init.lua`). The fuel levels from before the rename are still there.
