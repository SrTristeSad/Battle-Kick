class_name CareerSlots
extends Screen
## Three career save slots.


func _ready() -> void:
	base("Carreira", "64 clubes · 4 divisões · Copa Pitchbox")
	for slot in 3:
		var sum := Career.slot_summary(slot)
		var row := Screen.hbox()
		content.add_child(row)
		row.add_child(Screen.cell("VAGA %d" % (slot + 1), 84, UiTheme.MUTED, 18))
		var main_b: Button
		if sum == "":
			main_b = UiTheme.button("+  Nova carreira", func(): _new(slot), 0)
		else:
			main_b = UiTheme.primary(UiTheme.button(sum, func(): _open(slot), 0))
		main_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		main_b.custom_minimum_size.y = 58
		row.add_child(main_b)
		if sum != "":
			row.add_child(UiTheme.button("Excluir", func(): _delete(slot), 140))
		else:
			var gap := Control.new()          # keeps the rows the same width
			gap.custom_minimum_size = Vector2(140, 0)
			row.add_child(gap)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	focus_first()


func _new(slot: int) -> void:
	var s := NewCareer.new()
	s.slot = slot
	Game.show_menu(s)


func _open(slot: int) -> void:
	var c := Career.load_slot(slot)
	if c == null:
		return
	Game.career = c
	Game.career_slot = slot
	if c.pending_summary:
		Game.show_menu(UpgradeScreen.new())
	else:
		Game.show_menu(CareerHub.new())


func _delete(slot: int) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Career.slot_path(slot)))
	Game.show_menu(CareerSlots.new())

