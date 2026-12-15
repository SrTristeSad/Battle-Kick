class_name TrainingMenu
extends Screen
## Optional entry point. Never block the two normal match modes.


func _ready() -> void:
	base("Aprender a jogar", "Treino no seu ritmo", 720.0, true)
	var note := UiTheme.label("%d exercícios interativos: movimento, passes, chute, troca de atleta, elevação da bola, finta, defesa e poder. Escolha um campo para começar." % PracticeCoach.lesson_count(), 19, UiTheme.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(note)
	for field: int in [C.FIELD_COURT, C.FIELD_STREET]:
		var complete := PracticeCoach.course_completed(Game.settings, field)
		var name: String = C.FIELD_NAMES[field]
		var button := UiTheme.button(name + (" · Treino concluído" if complete else " · Iniciar treino"), func(): _open(field, true), 0)
		content.add_child(UiTheme.primary(button) if not complete else button)
	content.add_child(Screen.section("Treinar sem objetivos"))
	content.add_child(UiTheme.button("Treino livre", func(): _open(-1, false), 0))
	var help := UiTheme.label("As instruções acompanham o seu controle. Você pode sair a qualquer momento e repetir o treino. O registro de conclusão é salvo separadamente para cada campo.", 17, UiTheme.MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(help)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	focus_first()


func _open(field: int, guided: bool) -> void:
	var screen := MatchSetup.new()
	screen.practice = true
	screen.selected_field = field
	screen.requested_training = 1 if guided else 0
	Game.show_menu(screen)
