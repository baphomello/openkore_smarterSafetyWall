# Glossary

| Term | Meaning |
|---|---|
| **MVP** | A boss monster. Here: Ancient Golden Thief Bug, Fallen Orc Hero and Maya. |
| **Memorial Dungeon** | An instanced dungeon with its own boss and rules. |
| **Safety Wall** (`MG_SAFETYWALL`) | Ground skill that blocks melee physical hits for whoever stands on its cell, until its hit or durability budget runs out or it expires. |
| **Energy Coat** (`MG_ENERGYCOAT`) | Self buff that reduces damage taken by spending SP. |
| **Block budget** | How many more hits the current Safety Wall is expected to absorb. |
| **Safe window** | Expected time, in seconds, before the character takes an unblocked melee hit while standing still. |
| **Cast profile** | What the plugin has learned about one skill and level: observed cast duration and after-cast delay. |
| **Threat profile** | What the plugin has learned about one MVP: swing interval, hit rate and damage per hit. |
| **Action** | One tactical option (Meteor Storm, heal, rebuff, place Safety Wall, reposition, escape) with a duration, a value and preconditions. |
| **Planner** | Chooses the best action that fits in the safe window. Decides only. |
| **Executor** | Turns the chosen action into OpenKore AI tasks. Acts only. |
| **Observer mode** | The plugin computes and prints decisions without acting. |
| **Act mode** | The plugin acts on its decisions. |
