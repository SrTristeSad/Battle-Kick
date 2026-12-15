class_name CareerTacticsScreen
extends Screen
## Pre-match selection is separate from the opponent's permanent identity.

const TRADEOFFS := [
	"Flexível: sem alterar o comportamento original.",
	"Linha adiantada: aproxima a cobertura, mas deixa mais espaço nas costas.",
	"Apoios curtos: facilita a circulação, mas reduz a profundidade das opções.",
	"Bloco recuado: protege o centro e acelera a transição, mas cede espaço na frente."
]
var c: Career
var selected: int = ClubTactics.BALANCED
var detail: Label
var status: Label


func _ready() -> void:
	c = Game.career
	if c == null or c.pending_summary:
		Game.show_menu.call_deferred(CareerHub.new() if c != null else null)
		return
	selected = c.user_tactic()
	base("Estratégia da equipe", "%s · Formação %s" % [c.user().name, c.user().formation], 760.0, true)
	var note := UiTheme.label("Escolha como os companheiros controlados pela IA se posicionam e decidem. Seus comandos, atributos e formação não mudam.", 18, UiTheme.MUTED)
	content.add_child(note)
	content.add_child(Screen.section("Estilo para as próximas partidas"))
	content.add_child(Screen.cycler("Estratégia", ClubTactics.NAMES, selected, _select_style))
	detail = UiTheme.label("", 20, UiTheme.ACCENT2)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(detail)
	status = UiTheme.label("", 17, UiTheme.MUTED)
	content.add_child(status)
	var fx := c.next_user_fixture()
	if not fx.is_empty():
		var opponent := c.team(int(fx[1] if int(fx[0]) == c.user_team else fx[0]))
		var style := ClubTactics.for_club(opponent.id)
		content.add_child(Screen.section("Próximo adversário"))
		content.add_child(UiTheme.label("%s · %s · %s" % [opponent.name, opponent.formation, ClubTactics.title(style)], 21, UiTheme.TEXT))
		content.add_child(UiTheme.label(ClubTactics.description(style) + "\nO adversário pode ajustar sua estratégia nos minutos finais conforme o placar.", 17, UiTheme.MUTED))
	content.add_child(UiTheme.label("A estratégia salva inicia cada partida. Durante o jogo, alterne a tática no menu de pausa sem mudar a preferência salva. Não custa sessões de treino.", 17, UiTheme.MUTED))
	content.add_child(Screen.section("Desempenho tático · Temporada %d" % c.season))
	for line in CareerTacticArchive.lines(c.tactical_season):
		var label := UiTheme.label(line, 17, UiTheme.TEXT)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(label)
	var coverage := UiTheme.label("Inclui apenas partidas oficiais com análise disponível. Ações e tempo não demonstram causalidade entre estratégia e resultado.", 15, UiTheme.MUTED)
	coverage.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(coverage)
	footer.add_child(UiTheme.button("Voltar", back, 180))
	footer.add_child(UiTheme.primary(UiTheme.button("Salvar estratégia", _apply, 240)))
	_select_style(selected)
	focus_first()


func _select_style(style: int) -> void:
	selected = ClubTactics.normalized_style(style)
	detail.text = ClubTactics.description(selected) + "\n" + TRADEOFFS[selected]
	status.text = "Estratégia atual: " + ClubTactics.title(c.user_tactic())


func _apply() -> void:
	if Game.career != c or not c.set_user_tactic(selected):
		status.text = "Não foi possível aplicar a estratégia."
		return
	if not Game.save_career():
		status.text = "Estratégia aplicada na memória; gravação não confirmada. Tente salvar novamente."
		return
	Game.show_menu(CareerHub.new())


func back() -> void:
	Game.show_menu(CareerHub.new() if Game.career != null else null)
