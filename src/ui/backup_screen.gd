class_name BackupScreen
extends Screen
## Explicit target selection; preview and confirm before restoring one item.

var target := 0 # 0 options, 1..3 career slots
var local_picker: OptionButton
var preview: Label
var status_label: Label
var restore_button: Button
var export_button: Button
var selected: Dictionary = {}
var dialog: FileDialog
var confirm_dialog: ConfirmationDialog
var local_paths: Array[String] = []


func _ready() -> void:
	base("Backup e restauração", "Cópias locais · sem envio pela internet", 740.0, true)
	content.add_child(Screen.cycler("Dados", ["Configurações", "Carreira 1", "Carreira 2", "Carreira 3"], target, func(i):
		target = i
		_clear_preview()))
	content.add_child(UiTheme.button("Criar backup dos dados selecionados", _create_local, 0))
	var folder_note := UiTheme.label("Pasta de backups: " + ProjectSettings.globalize_path(BackupStore.FOLDER), 16, UiTheme.MUTED)
	folder_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(folder_note)
	if not OS.has_feature("mobile"):
		content.add_child(UiTheme.button("Abrir pasta de backups", func():
			if DirAccess.make_dir_recursive_absolute(BackupStore.FOLDER) == OK:
				OS.shell_open(ProjectSettings.globalize_path(BackupStore.FOLDER)), 0))
	content.add_child(Screen.section("Selecionar backup"))
	local_picker = OptionButton.new()
	local_picker.custom_minimum_size.y = UiTheme.button_h()
	local_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	local_picker.item_selected.connect(_select_local)
	content.add_child(local_picker)
	content.add_child(UiTheme.button("Atualizar lista local", _refresh_local, 0))
	content.add_child(UiTheme.button("Abrir arquivo de backup", _choose_import, 0))
	preview = UiTheme.label("", 18, UiTheme.MUTED)
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(preview)
	export_button = UiTheme.button("Salvar cópia do backup em outro local", _choose_export, 0)
	content.add_child(export_button)
	restore_button = UiTheme.button("Restaurar nos dados selecionados", _confirm_restore, 0)
	content.add_child(restore_button)
	status_label = UiTheme.label("", 18, UiTheme.ACCENT)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(status_label)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	_refresh_local()
	focus_first()


func _kind() -> String:
	return "settings" if target == 0 else "career"


func _destination() -> String:
	return Game.SETTINGS_PATH if target == 0 else Career.slot_path(target - 1)


func _target_name() -> String:
	return "Configurações" if target == 0 else "Carreira %d" % target


func _refresh_local() -> void:
	local_paths = BackupStore.list_local()
	local_picker.clear()
	local_picker.add_item("Escolher uma cópia local...")
	for path in local_paths:
		local_picker.add_item(path.get_file())
	local_picker.select(0)
	_clear_preview()


func _clear_preview() -> void:
	selected = {}
	preview.text = "Destino: " + _target_name() + ". Escolha um backup para verificar seu conteúdo."
	restore_button.disabled = true
	export_button.disabled = true


func _select_local(index: int) -> void:
	if index <= 0 or index > local_paths.size():
		_clear_preview()
		return
	_preview_file(local_paths[index - 1])


func _preview_file(path: String) -> void:
	_clear_preview()
	selected = BackupStore.read(path)
	if selected.is_empty():
		status_label.text = "Arquivo ilegível, incompatível ou com integridade inválida."
		return
	var kind := str(selected["kind"])
	var description := "Configurações"
	if kind == "career":
		description = Career.inspection_summary({"data": selected["data"], "status": "ok"})
	preview.text = "%s\nCriado em: %s UTC\nVersão: %s\nDestino: %s" % [description, selected["created_utc"], selected["game_version"], _target_name()]
	export_button.disabled = false
	restore_button.disabled = kind != _kind()
	status_label.text = "Backup verificado." if kind == _kind() else "Escolha um destino do mesmo tipo antes de restaurar."


func _create_local() -> void:
	var data: Dictionary = Game.settings.duplicate(true) if target == 0 else Career.inspect_slot(target - 1)["data"]
	if target > 0 and Game.career != null and Game.career_slot == target - 1:
		status_label.text = "Feche a carreira antes de criar um backup."
		return
	var package := BackupStore.create(_kind(), data)
	if package.is_empty():
		status_label.text = "Não há dados válidos para copiar nesta vaga."
		return
	var path := BackupStore.save_local(BackupStore.FOLDER, package)
	if path == "":
		status_label.text = "Não foi possível criar o backup. Verifique o espaço disponível."
		return
	_refresh_local()
	var index := local_paths.find(path)
	if index >= 0:
		local_picker.select(index + 1)
	_preview_file(path)
	status_label.text = "Backup criado: " + path.get_file()


func _file_dialog(mode: int) -> FileDialog:
	if is_instance_valid(dialog):
		dialog.queue_free()
	dialog = FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	dialog.filters = PackedStringArray(["*.bkbackup ; Backup Battle Kick"])
	dialog.use_native_dialog = true
	dialog.title = "Abrir backup" if mode == FileDialog.FILE_MODE_OPEN_FILE else "Salvar cópia"
	dialog.current_dir = ProjectSettings.globalize_path(BackupStore.FOLDER)
	add_child(dialog)
	return dialog


func _choose_import() -> void:
	DirAccess.make_dir_recursive_absolute(BackupStore.FOLDER)
	var picker := _file_dialog(FileDialog.FILE_MODE_OPEN_FILE)
	picker.file_selected.connect(_preview_file)
	picker.popup_centered_ratio(0.85)


func _choose_export() -> void:
	if selected.is_empty():
		return
	var package := selected.duplicate(true)
	var picker := _file_dialog(FileDialog.FILE_MODE_SAVE_FILE)
	picker.current_file = "BattleKick-" + str(package["kind"]) + BackupStore.EXT
	picker.file_selected.connect(func(path: String):
		if not path.to_lower().ends_with(BackupStore.EXT):
			path += BackupStore.EXT
		status_label.text = "Cópia salva em " + path if BackupStore.write_new(path, package) else "Não foi possível salvar. Escolha um nome novo e uma pasta acessível.")
	picker.popup_centered_ratio(0.85)


func _confirm_restore() -> void:
	if selected.is_empty() or str(selected["kind"]) != _kind():
		return
	if target > 0 and Game.career != null:
		status_label.text = "Feche a carreira atual antes de restaurar outra."
		return
	var chosen_target := target
	var package := selected.duplicate(true)
	if is_instance_valid(confirm_dialog):
		confirm_dialog.queue_free()
	confirm_dialog = ConfirmationDialog.new()
	confirm_dialog.title = "Restaurar " + _target_name() + "?"
	confirm_dialog.dialog_text = "Os dados selecionados serão substituídos. Uma cópia de segurança dos dados atuais será criada antes da gravação. As outras vagas não serão alteradas."
	confirm_dialog.ok_button_text = "Restaurar"
	confirm_dialog.cancel_button_text = "Cancelar"
	confirm_dialog.confirmed.connect(func(): _restore(chosen_target, package))
	add_child(confirm_dialog)
	confirm_dialog.popup_centered()


func _restore(chosen_target: int, package: Dictionary) -> void:
	if chosen_target != target or (target > 0 and Game.career != null):
		status_label.text = "Destino alterado ou carreira aberta. Escolha novamente."
		return
	var result := BackupStore.restore_to(_destination(), _kind(), package, BackupStore.FOLDER, Game.DEFAULT_SETTINGS, Game.settings if target == 0 else {})
	if not bool(result["ok"]):
		status_label.text = str(result["error"])
		return
	if target == 0:
		Game.settings = result["data"]
		Game.settings_status = "ok"
		Game.settings_save_error = false
		Game._apply_window()
		Game.apply_graphics()
		Game.start_phone_link()
	_refresh_local()
	status_label.text = "Restauração concluída. " + ("Cópia anterior preservada: " + str(result["safety"]).get_file() if str(result["safety"]) != "" else "O destino estava vazio.")


func back() -> void:
	Game.show_menu(OptionsScreen.new())
