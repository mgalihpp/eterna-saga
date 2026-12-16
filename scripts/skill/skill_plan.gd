class_name SkillPlan
extends RefCounted
## Points clicked into the skill window but not applied yet (the green +N). Every rule is the player's own
## (Player.learn_blocker with the pending levels counted), so the window can never plan what the
## logic would refuse. apply() learns them for real, one level at a time, parents first.

signal changed

var player: Player
## Skill id -> planned extra levels.
var pending: Dictionary[String, int] = {}


func _init(p: Player) -> void:
	player = p


func total() -> int:
	var n := 0
	for id in pending:
		n += pending[id]
	return n


func points_left() -> int:
	return player.skill_points - total()


func planned(id: String) -> int:
	return pending.get(id, 0)


## Learned plus planned.
func level(id: String) -> int:
	return player.skill_level(id) + planned(id)


## Why one more point cannot go into the skill, or "".
func add_blocker(id: String) -> String:
	return player.learn_blocker(id, pending)


func add(id: String) -> bool:
	if add_blocker(id) != "":
		return false
	pending[id] = planned(id) + 1
	changed.emit()
	return true


## A planned point can only be taken back while nothing planned still needs it.
func can_remove(id: String) -> bool:
	if planned(id) < 1:
		return false
	var after := pending.duplicate()
	after[id] -= 1
	for other: String in after:
		if after[other] > 0 and player.requirement_problem(other, after) != "":
			return false
	return true


func remove(id: String) -> bool:
	if not can_remove(id):
		return false
	pending[id] -= 1
	if pending[id] <= 0:
		pending.erase(id)
	changed.emit()
	return true


func cancel() -> void:
	if not pending.is_empty():
		pending.clear()
		changed.emit()


## Learns the plan for real. Returns how many points were spent.
func apply() -> int:
	var spent := 0
	var progress := true
	while progress and not pending.is_empty():
		progress = false
		for id: String in pending.keys():
			if player.learn_skill(id):
				spent += 1
				progress = true
				pending[id] -= 1
				if pending[id] <= 0:
					pending.erase(id)
	if not pending.is_empty():
		push_warning("SkillPlan: %s could not be learned" % [pending])
		pending.clear()
	changed.emit()
	return spent


## The requirements of a skill as lines for the window: {text, ok, parent_job}. parent_job is the name
## of an earlier job when the needed skill belongs to it, "" otherwise. `any` marks either-or lines.
func requirement_lines(id: String) -> Array[Dictionary]:
	var s := SkillDB.get_skill(id)
	var lines: Array[Dictionary] = []
	for q: Dictionary in s.requires:
		lines.append(_line(q, false, s.job))
	for q: Dictionary in s.requires_any:
		lines.append(_line(q, true, s.job))
	return lines


func _line(q: Dictionary, any: bool, own_job: String) -> Dictionary:
	var need := SkillDB.get_skill(q.skill)
	return {
		"skill": q.skill,
		"text": "%s%s Lv %d" % ["Salah satu: " if any else "", need.name, q.level],
		"ok": level(q.skill) >= q.level,
		"parent_job": SkillDB.job_info(need.job).name if need.job != own_job else "",
		"any": any,
	}
