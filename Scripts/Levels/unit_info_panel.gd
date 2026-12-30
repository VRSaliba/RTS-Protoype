class_name UnitInfoPanel
extends VBoxContainer
## Everything about the selected unit, in the bottom left corner: portrait, health, mana,
## stats and skills, with its buffs and debuffs above them. It reads the unit every frame,
## so nothing has to tell it about changes.
## The player's units also show their job (see ObjectiveTactics), dimmed while Auto is off because they
## do not act on it then. The jobs of the other teams are not shown, to not give away their plans.

const ICON_SLOT: PackedScene = preload("uid://ctl1wopoqjkek")

@export var buff_color: Color = Color(0.2, 0.75, 0.35)
@export var debuff_color: Color = Color(0.85, 0.2, 0.2)
## Color of the unit's job while Auto is on, and while it is off.
@export var job_color: Color = Color(0.45, 0.9, 0.45)
@export var inactive_job_color: Color = Color(1.0, 1.0, 1.0, 0.5)

var _unit: BaseUnit

@onready var _buffs: Container = $Effects/Buffs
@onready var _debuffs: Container = $Effects/Debuffs
@onready var _portrait: IconSlot = $Panel/Margin/Content/Identity/Portrait
@onready var _name_label: Label = $"Panel/Margin/Content/Identity/Name"
@onready var _job_label: Label = $"Panel/Margin/Content/Numbers/Job"
@onready var _health_bar: ProgressBar = $"Panel/Margin/Content/Numbers/Health Bar"
@onready var _health_label: Label = $"Panel/Margin/Content/Numbers/Health Bar/Label"
@onready var _mana_bar: ProgressBar = $"Panel/Margin/Content/Numbers/Mana Bar"
@onready var _mana_label: Label = $"Panel/Margin/Content/Numbers/Mana Bar/Label"
@onready var _melee_attack: Label = $"Panel/Margin/Content/Numbers/Stats/Attack/Melee Attack"
@onready var _gun_attack: Label = $"Panel/Margin/Content/Numbers/Stats/Attack/Gun Attack"
@onready var _artillery_attack: Label = $"Panel/Margin/Content/Numbers/Stats/Attack/Artillery Attack"
@onready var _skill_power: Label = $"Panel/Margin/Content/Numbers/Stats/Other/Skill Power"
@onready var _physical_defense: Label = $"Panel/Margin/Content/Numbers/Stats/Other/Physical Defense"
@onready var _magic_defense: Label = $"Panel/Margin/Content/Numbers/Stats/Other/Magic Defense"
@onready var _crit_chance: Label = $"Panel/Margin/Content/Numbers/Stats/Attack/Crit Chance"
@onready var _crit_damage: Label = $"Panel/Margin/Content/Numbers/Stats/Attack/Crit Damage"
@onready var _attack_speed: Label = $"Panel/Margin/Content/Numbers/Stats/Attack/Attack Speed"
@onready var _move_speed: Label = $"Panel/Margin/Content/Numbers/Stats/Other/Move Speed"
@onready var _cooldown_reduction: Label = $"Panel/Margin/Content/Numbers/Stats/Other/Cooldown Reduction"
@onready var _passive_box: Control = $Panel/Margin/Content/Skills/Passive
@onready var _passive: IconSlot = $Panel/Margin/Content/Skills/Passive/Slot
## The passives that the unit's enhancer items give, apart from its natural one.
@onready var _item_passives_box: Control = $"Panel/Margin/Content/Skills/Item Passives"
@onready var _item_passives: Container = $"Panel/Margin/Content/Skills/Item Passives/Slots"
@onready var _active_box: Control = $Panel/Margin/Content/Skills/Active
@onready var active_slot: IconSlot = $Panel/Margin/Content/Skills/Active/Slot
## Covers the slot of the active skill. The battle UI decides what pressing it does.
@onready var skill_button: Button = $Panel/Margin/Content/Skills/Active/Slot/Button

## Shows `unit`, or hides the panel when it is null.
func show_unit(unit: BaseUnit) -> void:
	_unit = unit
	visible = unit != null
	if unit == null:
		return
	_portrait.show_icon(unit.unit_data.icon, unit.unit_data.display_name)
	_name_label.text = "%s\nLevel %d" % [unit.unit_data.display_name, unit.level]
	var passive: PassiveSkillData = unit.skills.passive_skill
	_passive_box.visible = passive != null
	if passive:
		_passive.show_skill(passive, unit.base_stats)
	_item_passives_box.visible = not unit.skills.item_passives.is_empty()
	for slot in _item_passives.get_children():
		_item_passives.remove_child(slot)
		slot.queue_free()
	for item_passive in unit.skills.item_passives:
		var slot: IconSlot = ICON_SLOT.instantiate()
		slot.custom_minimum_size = _passive.custom_minimum_size
		_item_passives.add_child(slot)
		slot.show_skill(item_passive, unit.base_stats)
	var active: ActiveSkillData = unit.skills.active_skill
	_active_box.visible = active != null
	if active:
		active_slot.show_skill(active, unit.base_stats)
	_refresh()

func _process(_delta: float) -> void:
	if _unit:
		_refresh()

func _refresh() -> void:
	var stats: UnitBaseStats = _unit.base_stats
	_show_bar(_health_bar, _health_label, stats.current_health_points, stats.max_health_points)
	_show_bar(_mana_bar, _mana_label, stats.mana_points, stats.max_mana_points)
	_melee_attack.text = str(stats.melee_attack)
	_gun_attack.text = str(stats.gun_attack)
	_artillery_attack.text = str(stats.artillery_attack)
	_skill_power.text = str(stats.skill_power)
	_physical_defense.text = str(stats.physical_defense)
	_magic_defense.text = str(stats.magic_defense)
	_crit_chance.text = "%d%%" % roundi(stats.crit_chance)
	_crit_damage.text = "+%d%%" % roundi(stats.crit_damage)
	_attack_speed.text = _signed_percent(stats.attack_speed)
	_move_speed.text = "%.1f" % stats.movement_speed
	_cooldown_reduction.text = _signed_percent(stats.skill_cooldown_reduction * 100.0)
	var skills: SkillComponent = _unit.skills
	active_slot.show_cooldown(skills.get_cooldown_ratio())
	if skills.passive_skill:
		_passive.show_cooldown(skills.get_passive_cooldown_ratio(skills.passive_skill))
	for i in skills.item_passives.size():
		var slot: IconSlot = _item_passives.get_child(i)
		slot.show_cooldown(skills.get_passive_cooldown_ratio(skills.item_passives[i]))
	_refresh_job()
	_refresh_statuses()

# An objective unit of the player is always the squad's leader, which has no job.
func _refresh_job() -> void:
	var job := _unit.describe_job()
	_job_label.visible = _unit is PlayerUnit and (_unit.is_objective or not job.is_empty())
	_job_label.text = "Leader" if _unit.is_objective else "On Auto: " + job
	_job_label.modulate = job_color if _unit.is_objective or PlayerUnit.auto_mode else inactive_job_color

# With a plus when it is good for the unit.
func _signed_percent(value: float) -> String:
	return ("+%d%%" if value > 0.0 else "%d%%") % roundi(value)

# Health is rounded up, so a living unit never shows 0. A bar whose maximum is 0 would look
# full instead of empty, so the maximum is at least 1.
func _show_bar(bar: ProgressBar, label: Label, value: float, max_value: float) -> void:
	bar.max_value = maxf(max_value, 1.0)
	bar.value = value
	label.text = "%d / %d" % [ceili(value), ceili(max_value)]

func _refresh_statuses() -> void:
	var buffs: Array[StatusComponent.Status] = []
	var debuffs: Array[StatusComponent.Status] = []
	for status in _unit.statuses.statuses:
		if status.effect.status_name.is_empty() and status.effect.status_icon == null:
			continue
		if status.effect.is_harmful():
			debuffs.append(status)
		else:
			buffs.append(status)
	_fill_list(_buffs, buffs, buff_color)
	_fill_list(_debuffs, debuffs, debuff_color)

# One icon per effect. Icons that are not needed right now are hidden and used again later.
func _fill_list(list: Container, statuses: Array[StatusComponent.Status], color: Color) -> void:
	while list.get_child_count() < statuses.size():
		var slot: IconSlot = ICON_SLOT.instantiate()
		slot.self_modulate = color
		list.add_child(slot)
	for i in list.get_child_count():
		var slot: IconSlot = list.get_child(i)
		slot.visible = i < statuses.size()
		if slot.visible:
			slot.show_status(statuses[i])
