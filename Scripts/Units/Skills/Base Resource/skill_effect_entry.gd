@tool
class_name SkillEffectEntry
extends Resource
## One place in a skill's Effects list: which effect happens, and how likely it is in this
## skill. Skills can use the same effect file with different chances.

## Drag an effect file here.
@export var effect: SkillEffect
## How likely the effect is to work, in percent. It is rolled separately for every unit
## it would affect.
@export_range(0.0, 100.0, 1.0, "suffix:%") var chance: float = 100.0
## Seconds of battle time to wait after this effect before the next effects in the list
## happen. 0 = the next one happens at once. Pausing the battle stops the wait.
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var wait_after: float = 0.0

## Applies `entries` in order to the units each effect is for, waiting each entry's
## Wait After before the ones that follow. Stops if the caster dies while waiting, and
## leaves out targets that died meanwhile. `credit` is the skill, for the statistics.
static func apply_all(entries: Array[SkillEffectEntry], caster: BaseUnit, targets: Array[BaseUnit],
		credit: UnitBattleStats.Source, event_damage: float = 0.0, from_passive: bool = false) -> void:
	var living: Array[BaseUnit] = targets.duplicate()
	for i in entries.size():
		var entry := entries[i]
		entry.effect.apply(caster, living, entry.chance, credit, event_damage, from_passive)
		if entry.wait_after <= 0.0 or i == entries.size() - 1:
			continue
		await caster.wait_battle_time(entry.wait_after)
		if not BaseUnit.is_alive(caster):
			return
		living.assign(living.filter(BaseUnit.is_alive))
