class_name UnitTypes
## The two categories every unit belongs to: its role and how it moves. A UnitData has one of
## each, and every skill lists which of them can equip it (see SkillData). The order matters:
## the check boxes in SkillData follow it, and .tres files save the numbers. Add new values at
## the end, here and in SkillData.

enum Role { TANK, FIGHTER, ASSASSIN, DISRUPTER, SUPPORT }
enum Movement { GROUND, FLYING }
