class_name TouchLayoutEditor
extends Screen
## Edits a temporary copy of both presets. No gameplay input is generated.
var draft := {}
var style_draft := {}
const SIZE_CHOICES := [0.75, 0.85, 1.0, 1.10, 1.25, 1.40]
const OPACITY_CHOICES := [-1.0, 0.30, 0.45, 0.55, 0.70, 0.85]
var size_picker: OptionButton
var opacity_picker: OptionButton
var edited_preset := MatchLayout.COMPACT
var preview: TouchLayoutPreview
var picker: OptionButton
var message: Label
var dirty := false
var leave_dialog: ConfirmationDialog


func _ready() -> void:
	base("Personalizar controles", "Arraste os botões ou use as setas", 900.0, true)
	draft = MatchLayout.sanitize_offsets(Game.settings.get("touch_button_offsets", {}))
	style_draft = MatchLayout.sanitize_style_profiles(Game.settings.get("touch_button_styles", {}))
	edited_preset = MatchLayout.preset(str(Game.settings.get("touch_layout", "compact")))
	content.add_child(Screen.cycler("Perfil em edição", ["Compacto", "Clássico"], 1 if edited_preset == MatchLayout.CLASSIC else 0, func(i):
		edited_preset = MatchLayout.CLASSIC if i == 1 else MatchLayout.COMPACT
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
		_sync_style_pickers()
		preview.queue_redraw())
	content.add_child(picker)
	var arrows := Screen.hbox(6)
	arrows.alignment = BoxContainer.ALIGNMENT_CENTER
	for data in [["←", Vector2.LEFT], ["↑", Vector2.UP], ["↓", Vector2.DOWN], ["→", Vector2.RIGHT]]:
		var direction: Vector2 = data[1]
		var button := UiTheme.button(str(data[0]), func(): _nudge(direction), 48)
		arrows.add_child(button)
	content.add_child(arrows)
	size_picker = _style_row("Tamanho individual", ["75%", "85%", "100% (padrão)", "110%", "125%", "140%"], _resize_selected)
	opacity_picker = _style_row("Opacidade individual", ["Usar opção geral", "30%", "45%", "55%", "70%", "85%"], _opacity_selected)
	content.add_child(UiTheme.button("Restaurar perfil original", _reset_profile, 0))
	message = UiTheme.label("", 17, UiTheme.MUTED)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)
	footer.add_child(UiTheme.button("Voltar", back, 150))
	footer.add_child(UiTheme.primary(UiTheme.button("Salvar", _save, 150)))
	_refresh_preview()
	focus_first()


func _profile() -> Dictionary:
	return draft.get(edited_preset, {})


func _styles() -> Dictionary:
	return style_draft.get(edited_preset, {})


func _style_row(label_text: String, choices: Array, callback: Callable) -> OptionButton:
	var row := Screen.hbox(8)
	var label := UiTheme.label(label_text, 19, UiTheme.MUTED)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var option := OptionButton.new()
	option.custom_minimum_size.y = UiTheme.button_h()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.fit_to_longest_item = false
	for choice in choices:
		option.add_item(str(choice))
	option.item_selected.connect(callback)
	row.add_child(option)
	content.add_child(row)
	return option


func _nearest_index(values: Array, amount: float) -> int:
	var index := 0
	for i in values.size():
		if absf(float(values[i]) - amount) < absf(float(values[index]) - amount):
			index = i
	return index


func _sync_style_pickers() -> void:
	if size_picker == null or opacity_picker == null:
		return
	var style: Dictionary = _styles().get(preview.selected, {})
	size_picker.select(_nearest_index(SIZE_CHOICES, float(style.get("scale", 1.0))))
	opacity_picker.select(_nearest_index(OPACITY_CHOICES, float(style.get("opacity", -1.0))))


func _resize_selected(index: int) -> void:
	var result := MatchLayout.resize_button(preview.reference_area(), preview.multiplier, true, edited_preset, _profile(), _styles(), preview.selected, float(SIZE_CHOICES[index]))
	if not bool(result["ok"]):
		_sync_style_pickers()
		message.text = "Tamanho indisponível nesta posição. Afaste o botão dos demais antes de aumentá-lo."
		return
	if result["styles"] != _styles():
		style_draft[edited_preset] = result["styles"]
		dirty = true
	_refresh_preview()


func _opacity_selected(index: int) -> void:
	var candidate := _styles().duplicate(true)
	var style: Dictionary = candidate.get(preview.selected, {})
	var amount := float(OPACITY_CHOICES[index])
	if amount < 0.0:
		style.erase("opacity")
	else:
		style["opacity"] = amount
	if style.is_empty():
		candidate.erase(preview.selected)
	else:
		candidate[preview.selected] = style
	if candidate != _styles():
		style_draft[edited_preset] = candidate
		dirty = true
	_refresh_preview()


func _refresh_preview() -> void:
	preview.mode = edited_preset
	preview.multiplier = clampf(float(Game.settings.get("touch_size", 1.0)), 0.65, 1.8)
	preview.offsets = _profile().duplicate(true)
	preview.styles = _styles().duplicate(true)
	preview.global_opacity = float(Game.settings.get("touch_opacity", 0.55))
	_sync_style_pickers()
	preview.queue_redraw()
	if not preview.profile_fits():
		message.text = "Perfil incompatível com esta tela ou tamanho. O jogo usa o padrão; restaure o perfil para começar outra edição."
	else:
		message.text = "Mantenha os botões na área inferior direita, sem sobreposição. A pausa e o direcional permanecem fixos."


func _select_action(id: String) -> void:
	var index := MatchLayout.CUSTOM_ACTIONS.find(id)
	if index >= 0:
		picker.select(index)
		_sync_style_pickers()


func _move_action(id: String, at: Vector2) -> void:
	var result := MatchLayout.move_button(preview.reference_area(), preview.multiplier, true, edited_preset, _profile(), id, at, _styles())
	if not bool(result["ok"]):
		message.text = "Posição indisponível. Mantenha o botão dentro da área de ações e longe dos outros."
		return
	var next: Dictionary = result["offsets"]
	if next != _profile():
		draft[edited_preset] = next
		dirty = true
	_refresh_preview()


func _nudge(direction: Vector2) -> void:
	var area := preview.reference_area()
	for region in preview.regions():
		if region["id"] == preview.selected:
			var at: Vector2 = region["at"]
			_move_action(preview.selected, at + direction * MatchLayout.action_radius(area, preview.multiplier, true, edited_preset) * 0.25)
			return


func _reset_profile() -> void:
	dirty = dirty or draft.has(edited_preset) or style_draft.has(edited_preset)
	draft.erase(edited_preset)
	style_draft.erase(edited_preset)
	_refresh_preview()
	message.text = "Perfil original restaurado na prévia. Salve para aplicar."


func _save() -> void:
	var old_offsets: Variant = Game.settings.get("touch_button_offsets", {})
	var old_styles: Variant = Game.settings.get("touch_button_styles", {})
	Game.settings["touch_button_offsets"] = MatchLayout.sanitize_offsets(draft)
	Game.settings["touch_button_styles"] = MatchLayout.sanitize_style_profiles(style_draft)
	if Game.save_settings():
		dirty = false
		message.text = "Controles salvos. Aplicados nas próximas partidas e no controle remoto."
	else:
		Game.settings["touch_button_offsets"] = old_offsets
		Game.settings["touch_button_styles"] = old_styles
		message.text = "Não foi possível gravar as opções. Suas alterações permanecem na prévia; tente salvar novamente."


func back() -> void:
	if not dirty:
		Game.show_menu(OptionsScreen.new())
		return
	if is_instance_valid(leave_dialog):
		leave_dialog.queue_free()
	leave_dialog = ConfirmationDialog.new()
	leave_dialog.title = "Descartar alterações?"
	leave_dialog.dialog_text = "As alterações que não foram salvas serão descartadas."
	leave_dialog.ok_button_text = "Descartar"
	leave_dialog.cancel_button_text = "Continuar editando"
	leave_dialog.confirmed.connect(func(): Game.show_menu(OptionsScreen.new()))
	add_child(leave_dialog)
	leave_dialog.popup_centered()
