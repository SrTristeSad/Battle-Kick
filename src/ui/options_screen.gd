class_name OptionsScreen
extends Screen
## Settings, controls reference and league files.
var settings_notice: Label


func _ready() -> void:
	base("Opções", "", 760.0, true)
	var st := Game.settings
	settings_notice = UiTheme.label("", 17, UiTheme.MUTED)
	settings_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(settings_notice)
	_refresh_settings_notice()
	var vols := ["Desativado", "20%", "40%", "60%", "80%", "100%"]
	content.add_child(Screen.cycler("Volume geral", vols, clampi(roundi(float(st.get("volume", 0.8)) * 5.0), 0, 5), func(i): _setv("volume", i / 5.0)))
	content.add_child(Screen.cycler("Efeitos sonoros", vols, clampi(roundi(float(st.get("effects_volume", 1.0)) * 5.0), 0, 5), func(i): _setv("effects_volume", i / 5.0)))
	content.add_child(Screen.cycler("Torcida", vols, clampi(roundi(float(st.get("crowd_volume", 1.0)) * 5.0), 0, 5), func(i): _setv("crowd_volume", i / 5.0)))
	content.add_child(Screen.cycler("Ambiente e trânsito", vols, clampi(roundi(float(st.get("ambience_volume", 0.8)) * 5.0), 0, 5), func(i): _setv("ambience_volume", i / 5.0)))
	content.add_child(Screen.section("Narração"))
	content.add_child(Screen.cycler("Narração", ["Ativada", "Desativada"], 0 if st.get("commentary_enabled", true) else 1, func(i): _setv("commentary_enabled", i == 0)))
	content.add_child(Screen.cycler("Comentarista", ["Ativado", "Desativado"], 0 if st.get("commentator_enabled", true) else 1, func(i): _setv("commentator_enabled", i == 0)))
	content.add_child(Screen.cycler("Volume da narração", vols, clampi(roundi(float(st.get("commentary_volume", 0.8)) * 5.0), 0, 5), func(i): _setv("commentary_volume", i / 5.0)))
	content.add_child(Screen.cycler("Legendas da narração", ["Ativadas", "Desativadas"], 0 if st.get("commentary_subtitles", true) else 1, func(i): _setv("commentary_subtitles", i == 0)))
	var frequencies := ["low", "normal", "high"]
	var frequency := frequencies.find(str(st.get("commentary_density", "normal")))
	content.add_child(Screen.cycler("Frequência das falas", ["Discreta", "Normal", "Intensa"], 1 if frequency < 0 else frequency, func(i): _setv("commentary_density", frequencies[i])))
	content.add_child(Screen.section("Partida e vídeo"))
	content.add_child(Screen.cycler("Câmera — Fut Fight", CameraRig.names_for(C.FIELD_COURT), CameraRig.mode_index(C.FIELD_COURT, int(st.get("camera_court", 0))), func(i):
		var mode := CameraRig.mode_at(C.FIELD_COURT, i)
		_setv("camera_court", mode)
		_setv("camera", mode)))
	content.add_child(Screen.cycler("Câmera — Gozinho", CameraRig.names_for(C.FIELD_STREET), CameraRig.mode_index(C.FIELD_STREET, int(st.get("camera_street", CameraRig.STREET_DEFAULT))), func(i): _setv("camera_street", CameraRig.mode_at(C.FIELD_STREET, i))))
	content.add_child(Screen.cycler("Apresentação das equipes", ["Ativada", "Desativada"], 0 if st.get("match_intro", true) else 1, func(i): _setv("match_intro", i == 0)))
	content.add_child(Screen.cycler("Comemoração de fim de jogo", ["Ativada", "Desativada"], 0 if st.get("match_finale", true) else 1, func(i): _setv("match_finale", i == 0)))
	content.add_child(Screen.cycler("Reprises de gols", ["Ativado", "Desativado"], 0 if st.get("replays", true) else 1, func(i): _setv("replays", i == 0)))
	content.add_child(Screen.cycler("Troca automática na defesa", ["Ativado", "Desativado"], 0 if st.get("auto_switch", true) else 1, func(i): _setv("auto_switch", i == 0)))
	content.add_child(Screen.cycler("Marcadores dos jogadores", ["Todos", "Apenas controlados"], 0 if st.get("markers", "all") == "all" else 1, func(i): _setv("markers", "all" if i == 0 else "human")))
	content.add_child(Screen.cycler("Radar da partida", ["Ativado", "Desativado"], 0 if st.get("radar_visible", true) else 1, func(i): _setv("radar_visible", i == 0)))
	content.add_child(Screen.cycler("Indicador de passe", ["Ativado", "Desativado"], 0 if st.get("pass_indicator", true) else 1, func(i): _setv("pass_indicator", i == 0)))
	content.add_child(Screen.cycler("Faltas e cartões", ["Ativado", "Desativado"], 0 if st.get("fouls", true) else 1, func(i): _setv("fouls", i == 0)))
	if not OS.has_feature("mobile"):
		content.add_child(Screen.cycler("Tela", ["Janela", "Tela cheia"], 1 if st.get("fullscreen", false) else 0, func(i): Game.set_fullscreen(i == 1)))
	content.add_child(Screen.cycler("Gráficos", ["Automático", "Alto", "Baixo"], ["auto", "high", "low"].find(st.get("graphics", "auto")), func(i):
		_setv("graphics", ["auto", "high", "low"][i])
		Game.apply_graphics()))
	var fx_modes := ["auto", "reduced", "minimal"]
	content.add_child(Screen.cycler("Efeitos visuais", ["Automáticos", "Reduzidos", "Mínimos"], maxi(0, fx_modes.find(st.get("visual_fx", "auto"))), func(i): _setv("visual_fx", fx_modes[i])))
	content.add_child(Screen.cycler("Tremor de câmera", ["Desativado", "Ativado"], 1 if st.get("camera_impacts", true) else 0, func(i): _setv("camera_impacts", i == 1)))
	var fps_modes := ["auto", "30", "45", "60", "120", "unlimited"]
	content.add_child(Screen.cycler("Limite de FPS", ["Automático", "30 FPS", "45 FPS", "60 FPS", "120 FPS", "Sem limite"], maxi(0, fps_modes.find(str(st.get("fps_limit", "auto")))), func(i):
		_setv("fps_limit", fps_modes[i])
		Game.apply_graphics()))
	content.add_child(Screen.section("Diagnóstico de desempenho"))
	content.add_child(Screen.cycler("Registrar desempenho", ["Desativado", "Ativado"], 1 if st.get("performance_diagnostics", false) else 0, func(i): _setv("performance_diagnostics", i == 1)))
	var perf_history := MatchDiagnostics.read_history()
	var perf_label := UiTheme.label(MatchDiagnostics.describe_latest(perf_history), 17, UiTheme.MUTED)
	perf_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(perf_label)
	var perf_status := UiTheme.label("", 17, UiTheme.ACCENT)
	perf_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(UiTheme.button("Copiar relatório de desempenho", func():
		var reports := MatchDiagnostics.read_history()
		if reports.is_empty():
			perf_status.text = "Nenhuma partida registrada."
		elif DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			DisplayServer.clipboard_set(JSON.stringify(reports, "  "))
			perf_status.text = "Relatório copiado."
		else:
			perf_status.text = "Relatório local: " + ProjectSettings.globalize_path(MatchDiagnostics.REPORT_PATH)))
	content.add_child(perf_status)
	content.add_child(Screen.section("Toque e movimento"))
	content.add_child(Screen.cycler("Distribuição dos botões", ["Compacta", "Clássica"], 1 if st.get("touch_layout", "compact") == "classic" else 0, func(i): _setv("touch_layout", "classic" if i == 1 else "compact")))
	content.add_child(UiTheme.button("Personalizar botões de toque", func(): Game.show_menu(TouchLayoutEditor.new()), 0))
	var ops := ["30%", "45%", "55%", "70%", "85%"]
	var opv := [0.3, 0.45, 0.55, 0.7, 0.85]
	content.add_child(Screen.cycler("Opacidade dos botões", ops, _nearest(opv, float(st.get("touch_opacity", 0.55))), func(i): _setv("touch_opacity", opv[i])))
	var szs := ["Pequeno", "Médio", "Grande", "Extra grande"]
	var szv := [0.8, 1.0, 1.2, 1.4]
	content.add_child(Screen.cycler("Tamanho dos botões", szs, _nearest(szv, float(st.get("touch_size", 1.0))), func(i): _setv("touch_size", szv[i])))
	var steering_modes := ["stick", "fixed", "tilt"]
	content.add_child(Screen.cycler("Movimentação por toque", ["Flutuante", "Fixo", "Inclinar celular"], maxi(0, steering_modes.find(st.get("steering", "stick"))), func(i): _setv("steering", steering_modes[i])))
	var dead_values := [0.10, 0.15, 0.20, 0.25, 0.30, 0.35]
	content.add_child(Screen.cycler("Zona morta do analógico", ["10%", "15%", "20%", "25%", "30%", "35%"], _nearest(dead_values, float(st.get("pad_deadzone", 0.20))), func(i): _setv("pad_deadzone", dead_values[i])))
	content.add_child(Screen.cycler("Movimento do controle", ["Desativado", "Ativado"], 1 if st.get("pad_tilt", false) else 0, func(i): _setv("pad_tilt", i == 1)))
	content.add_child(Screen.cycler("Celular como controle (Wi-Fi)", ["Ativado", "Desativado"], 0 if st.get("phone_link", true) else 1, func(i):
		_setv("phone_link", i == 0)
		Game.start_phone_link()))
	content.add_child(Screen.section("Controles"))
	content.add_child(UiTheme.button("Testar e configurar joystick", func(): Game.show_menu(PadSettingsScreen.new()), 0))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 6)
	var bindings := InputRouter.pad_bindings(st.get("pad_buttons", {}))
	var rows := [
		["", "Teclado 1", "Teclado 2", "Controle"],
		["Mover", "W A S D", "Setas", "Analógico esquerdo"],
		["Passe", "E / J", ",", InputRouter.BUTTON_NAMES[bindings["pass"]]],
		["Chute / carrinho", "K, Espaço", ".", InputRouter.BUTTON_NAMES[bindings["shoot"]] + " / RT"],
		["Passe alto", "X / L", "/", InputRouter.BUTTON_NAMES[bindings["lob"]]],
		["Voleio / bicicleta", "V / I", ";", InputRouter.BUTTON_NAMES[bindings["aerial"]]],
		["Trocar jogador", "Q", "'", InputRouter.BUTTON_NAMES[bindings["switch"]]],
		["Finta / arrancada", "Shift", "Num 8", InputRouter.BUTTON_NAMES[bindings["skill"]]],
		["Golpe", "F", "Num 4", InputRouter.BUTTON_NAMES[bindings["attack"]]],
		["Defesa", "G", "Num 6", "LT"],
		["Poder", "R", "Num 7", InputRouter.BUTTON_NAMES[bindings["power"]]],
		["Pausa / câmera", "Esc · C", "", "Start / Back"],
	]
	var extra := UiTheme.label("Mouse: apontar para mover; clique esquerdo: passe; direito: chute; roda: passe alto; Shift: voleio; Tab: troca; E: finta.\nCelular: direcional à esquerda, ações à direita.", 17, UiTheme.MUTED)
	for r: int in rows.size():
		for col: int in 4:
			var cl := UiTheme.label(rows[r][col], 18, UiTheme.MUTED if r == 0 or col == 0 else UiTheme.TEXT)
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if col == 0 else HORIZONTAL_ALIGNMENT_CENTER
			cl.custom_minimum_size.x = 160 if col == 0 else 116
			cl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			grid.add_child(cl)
	content.add_child(grid)
	content.add_child(extra)
	var tip := UiTheme.label("Segure o chute para carregar a força e solte para finalizar.", 17, UiTheme.MUTED)
	content.add_child(tip)
	content.add_child(Screen.section("Dados e segurança"))
	content.add_child(UiTheme.button("Backup e restauração", func(): Game.show_menu(BackupScreen.new()), 0))
	content.add_child(Screen.section("Arquivos da liga"))
	var info := UiTheme.label("Pasta da liga: " + LeagueIO.folder(), 18, UiTheme.MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(info)
	var status := UiTheme.label("", 18, UiTheme.ACCENT)
	var r := Screen.hbox(16)
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_child(UiTheme.button("Exportar CSV da liga", func():
		var c := Career.create(2026)
		var lg := Game.world_teams()
		var path := LeagueIO.export_league(lg, c.divisions)
		status.text = "Salvo em " + path if path != "" else "Falha na exportação"))
	r.add_child(UiTheme.button("Recarregar liga", func():
		Game.reload_world()
		if LeagueIO.has_league():
			var res := LeagueIO.import_league()
			status.text = res["error"] if res.has("error") else "Liga personalizada carregada (64 clubes)"
		else:
			status.text = "Usando clubes padrão"))
	content.add_child(r)
	content.add_child(status)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	focus_first()


func _setv(k: String, v) -> void:
	Game.settings[k] = v
	Game.save_settings()
	_refresh_settings_notice()


func _refresh_settings_notice() -> void:
	if settings_notice == null:
		return
	var message := ""
	if Game.settings_save_error:
		message = "Não foi possível salvar as opções. Verifique espaço e permissões; as alterações continuam na memória."
	elif Game.settings_status == "recovered":
		message = "Opções recuperadas de uma cópia local. A próxima alteração salvará a versão recuperada."
	elif Game.settings_status == "corrupt":
		message = "As opções anteriores estão ilegíveis. Valores padrão carregados; arquivos antigos preservados."
	settings_notice.text = message
	settings_notice.visible = message != ""


static func _nearest(vals: Array, v: float) -> int:
	var best := 0
	for i in vals.size():
		if absf(float(vals[i]) - v) < absf(float(vals[best]) - v):
			best = i
	return best
