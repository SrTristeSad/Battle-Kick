class_name TouchLayoutEditor
extends Screen
## Edits a temporary copy of both presets. No gameplay input is generated.
var draft := {}
var layout_mode := MatchLayout.COMPACT
var preview: TouchLayoutPreview
var picker: OptionButton
var message: Label
var dirty := false
var leave_dialog: ConfirmationDialog


func _ready() -> void:
	base("Personalizar controles", "Arraste os botões ou use as setas", 900.0, true)
	draft = MatchLayout.sanitize_offsets(Game.settings.get("touch_button_offsets", {}))
	layout_mode = MatchLayout.preset(str(Game.settings.get("touch_layout", "compact")))
	content.add_child(Screen.cycler("Perfil em edição", ["Compacto", "Clássico"], 1 if layout_mode == MatchLayout.CLASSIC else 0, func(i):
		layout_mode = MatchLayout.CLASSIC if i == 1 else MatchLayout.COMPACT
		_refresh_preview()))
	preview = TouchLayoutPreview.new()
	preview.custom_minimum_size = Vector2(0, 275)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.selection_changed.connect(_select_action)
	preview.position_proposed.connect(_move_action)
	preview.resized.connect(func(): preview.queue_redraw())
	content.add_child(preview)
	picker = OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.custom_minimum_size.y = UiTheme.button_h()
	var titles := ["Chute", "Passe", "Passe alto", "Voleio", "Trocar atleta", "Golpe", "Defesa", "Poder", "Finta"]
	for title in titles:
		picker.add_item(title)
	picker.item_selected.connect(func(i):
		preview.selected = MatchLayout.CUSTOM_ACTIONS[i]
		preview.queue_redraw())
	content.add_child(picker)
	var arrows := Screen.hbox(6)
	arrows.alignment = BoxContainer.ALIGNMENT_CENTER
	for data in [["←", Vector2.LEFT], ["↑", Vector2.UP], ["↓", Vector2.DOWN], ["→", Vector2.RIGHT]]:
		var direction: Vector2 = data[1]
		var button := UiTheme.button(str(data[0]), func(): _nudge(direction), 48)
		arrows.add_child(button)
	content.add_child(arrows)
	content.add_child(UiTheme.button("Restaurar perfil original", _reset_profile, 0))
	message = UiTheme.label("", 17, UiTheme.MUTED)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)
	footer.add_child(UiTheme.button("Voltar", back, 150))
	footer.add_child(UiTheme.primary(UiTheme.button("Salvar", _save, 150)))
	_refresh_preview()
	focus_first()


func _profile() -> Dictionary:
	return draft.get(layout_mode, {})


func _refresh_preview() -> void:
	preview.mode = layout_mode
	preview.multiplier = clampf(float(Game.settings.get("touch_size", 1.0)), 0.65, 1.8)
	preview.offsets = _profile().duplicate(true)
	preview.queue_redraw()
	if not preview.profile_fits():
		message.text = "Perfil incompatível com esta tela ou tamanho. O jogo usa o padrão; restaure o perfil para começar outra edição."
	else:
		message.text = "Mantenha os botões na área inferior direita, sem sobreposição. A pausa e o direcional permanecem fixos."


func _select_action(id: String) -> void:
	var index := MatchLayout.CUSTOM_ACTIONS.find(id)
	if index >= 0:
		picker.select(index)


func _move_action(id: String, at: Vector2) -> void:
	var result := MatchLayout.move_button(preview.reference_area(), preview.multiplier, true, layout_mode, _profile(), id, at)
	if not bool(result["ok"]):
		message.text = "Posição indisponível. Mantenha o botão dentro da área de ações e longe dos outros."
		return
	var next: Dictionary = result["offsets"]
	if next != _profile():
		draft[layout_mode] = next
		dirty = true
	_refresh_preview()


func _nudge(direction: Vector2) -> void:
	var area := preview.reference_area()
	for region in preview.regions():
		if region["id"] == preview.selected:
			var at: Vector2 = region["at"]
			_move_action(preview.selected, at + direction * MatchLayout.action_radius(area, preview.multiplier, true, layout_mode) * 0.25)
			return


func _reset_profile() -> void:
	dirty = dirty or draft.has(layout_mode)
	draft.erase(layout_mode)
	_refresh_preview()
	message.text = "Perfil original restaurado na prévia. Salve para aplicar."


func _save() -> void:
	Game.settings["touch_button_offsets"] = MatchLayout.sanitize_offsets(draft)
	if Game.save_settings():
		dirty = false
		message.text = "Posições salvas. Aplicadas nas próximas partidas e no controle remoto."
	else:
		message.text = "Não foi possível gravar as opções. As posições permanecem na memória; tente salvar novamente."


func back() -> void:
	if not dirty:
		Game.show_menu(OptionsScreen.new())
		return
	if is_instance_valid(leave_dialog):
		leave_dialog.queue_free()
	leave_dialog = ConfirmationDialog.new()
	leave_dialog.title = "Descartar alterações?"
	leave_dialog.dialog_text = "As posições que não foram salvas serão descartadas."
	leave_dialog.ok_button_text = "Descartar"
	leave_dialog.cancel_button_text = "Continuar editando"
	leave_dialog.confirmed.connect(func(): Game.show_menu(OptionsScreen.new()))
	add_child(leave_dialog)
	leave_dialog.popup_centered()
