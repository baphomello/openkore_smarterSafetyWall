# Safety Wall glossary

[Back to the README](README.md)

Terms used to describe protection and positioning during a monster
encounter.

## Protection

### Safety Wall

A ground skill that protects a character standing on its cell from
eligible short-range attacks.

### Current wall

The character's own Safety Wall on the standing cell.

### Replacement wall

A Safety Wall placed on another cell for the character's next step.

### Attack budget

An estimate of how many attacks a wall can take before it needs a
replacement.

### Spent wall

A wall considered too close to breaking or expiring for continued use.

### Skill lock

The period during a cast or volley when the character cannot start the
next action.

## Positioning

### Listed monster

A monster with a configured Safety Wall profile.

### Pattern

The placement strategy for a listed monster, chosen from `kite`, `around`,
and `hold`.

### Footing

A condition a standing cell needs to meet, such as being a water cell.

### Hold strip

A short set of standing cells along one face of a map wall.

### Hold anchor

The specified starting cell for a hold strip or a stationary hold.

### Retreat

An OpenKore `runFromTarget` route that deliberately moves away from an enemy.
