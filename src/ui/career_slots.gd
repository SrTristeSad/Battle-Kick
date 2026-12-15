class_name CareerSlots
extends Screen
## Three career slots. Inspect all recovery candidates before offering to open.

var status_label: Label
var delete_dialog: ConfirmationDialog
var recover_dialog: ConfirmationDialog


func _ready() -> void:
	base("Carreira", "64 clubes · 4 divisões · Copa Pitchbox", 840.0, true)
	for slot in 3:
		var inspection := Career.inspect_slot(slot)
		var status := str(inspection["status"])
		var summary := Career.inspection_summary(inspection)
		var panel := Screen.panel()
		content.add_child(panel)
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 5)
		panel.add_child(stack)
		stack.add_child(UiTheme.label("VAGA %d" % (slot + 1), 16, UiTheme.MUTED))
		var row := Screen.hbox(8)
		stack.add_child(row)
		var action: Button
		match status:
			"empty":
				action = UiTheme.button("+  Nova carreira", func(): _new(slot), 0)
			"corrupt":
				action = UiTheme.button("Carreira danificada", func(): pass, 0)
				action.disabled = true
			"recovered":
				action = UiTheme.primary(UiTheme.button("Recuperar · " + summary, func(): _confirm_recovery(slot), 0))
			_:
				action = UiTheme.primary(UiTheme.button(summary, func(): _open(slot), 0))
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action.custom_minimum_size.y = 62.0
		action.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		action.tooltip_text = summary
		row.add_child(action)
		if status != "empty":
			row.add_child(UiTheme.button("Excluir", func(): _confirm_delete(slot), 120))
		if status == "corrupt" or status == "recovered":
			var note := UiTheme.label("Nenhuma cópia válida. Preserve os arquivos se quiser tentar recuperação externa." if status == "corrupt" else "O arquivo principal está ausente ou danificado. Uma cópia íntegra está disponível.", 16, Color("e9b971"))
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			stack.add_child(note)
	status_label = UiTheme.label("", 17, Color("fca5a5"))
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(status_label)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	focus_first()


func _new(slot: int) -> void:
	if Career.inspect_slot(slot)["status"] != "empty":
		return
	var screen := NewCareer.new()
	screen.slot = slot
	Game.show_menu(screen)


func _open(slot: int) -> void:
	var c := Career.load_slot(slot)
	if c == null:
		status_label.text = "Não foi possível abrir esta carreira. Os arquivos foram preservados."
		return
	Game.career = c
	Game.career_slot = slot
	Game.career_save_error = false
	if c.pending_summary:
		Game.show_menu(UpgradeScreen.new())
	else:
		Game.show_menu(CareerHub.new())


func _confirm_recovery(slot: int) -> void:
	if is_instance_valid(recover_dialog):
		recover_dialog.queue_free()
	recover_dialog = ConfirmationDialog.new()
	recover_dialog.title = "Recuperar carreira?"
	recover_dialog.dialog_text = "Será aberta a cópia válida mais recente disponível. Ela pode não conter a última alteração. O arquivo danificado será preservado até uma nova gravação, quando será arquivado."
	recover_dialog.ok_button_text = "Recuperar"
	recover_dialog.cancel_button_text = "Cancelar"
	recover_dialog.confirmed.connect(func(): _open(slot))
	add_child(recover_dialog)
	recover_dialog.popup_centered()


func _confirm_delete(slot: int) -> void:
	if is_instance_valid(delete_dialog):
		delete_dialog.queue_free()
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.title = "Excluir carreira da vaga %d?" % (slot + 1)
	delete_dialog.dialog_text = "Isso exclui a carreira, sua cópia de segurança e os arquivos de recuperação desta vaga. Esta ação não pode ser desfeita."
	delete_dialog.ok_button_text = "Excluir"
	delete_dialog.cancel_button_text = "Cancelar"
	delete_dialog.confirmed.connect(func():
		if Career.delete_slot(slot):
			Game.show_menu(CareerSlots.new())
		else:
			status_label.text = "Não foi possível excluir todos os arquivos da vaga.")
	add_child(delete_dialog)
	delete_dialog.popup_centered()
