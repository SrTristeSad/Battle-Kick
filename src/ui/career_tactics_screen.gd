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
var selected_formation := "2-2-1"
var selected_orders: Array = []
var formation_detail: Label
var detail: Label
var status: Label


func _ready() -> void:
	c = Game.career
	if c == null or c.pending_summary:
		Game.show_menu.call_deferred(CareerHub.new() if c != null else null)
		return
	selected = c.user_tactic()
	selected_formation = c.user().formation
	selected_orders = c.user_orders()
	base("Estratégia da equipe", "%s · Formação %s" % [c.user().name, c.user().formation], 760.0, true)
	var note := UiTheme.label("Escolha a formação e as preferências de posicionamento dos companheiros controlados pela IA. Seus comandos e atributos não mudam.", 18, UiTheme.MUTED)
	content.add_child(note)
	content.add_child(Screen.section("Estilo para as próximas partidas"))
	content.add_child(Screen.cycler("Estratégia", ClubTactics.NAMES, selected, _select_style))
	detail = UiTheme.label("", 20, UiTheme.ACCENT2)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(detail)
	status = UiTheme.label("", 17, UiTheme.MUTED)
	content.add_child(status)
	content.add_child(Screen.section("Formação e instruções por posição"))
	content.add_child(Screen.cycler("Formação", TeamData.FORMATION_ORDER, TeamData.FORMATION_ORDER.find(selected_formation), _select_formation))
	formation_detail = UiTheme.label("", 17, UiTheme.MUTED)
	formation_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(formation_detail)
	for slot in range(1, 6):
		var pd := c.user().players[slot] as PlayerData
		content.add_child(Screen.cycler("#%d %s" % [pd.number, pd.name.left(19)], IndividualTactics.NAMES, int(selected_orders[slot - 1]), _select_order.bind(slot)))
	var guide := UiTheme.label("Ficar atrás: apoios recuados. Apoiar ataque: mais profundidade. Abrir pelas alas: opções laterais. São preferências, não ordens rígidas; marcação, cobertura e recepção da bola mantêm prioridade. A instrução pertence à posição do elenco.", 16, UiTheme.MUTED)
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(guide)
	_select_formation(TeamData.FORMATION_ORDER.find(selected_formation))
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


func _select_formation(index: int) -> void:
	selected_formation = TeamData.FORMATION_ORDER[clampi(index, 0, TeamData.FORMATION_ORDER.size() - 1)]
	var slots: Array = TeamData.FORMATIONS[selected_formation]
	var names := PackedStringArray()
	for slot in range(1, 6):
		var pd := c.user().players[slot] as PlayerData
		names.append("#%d %s" % [pd.number, C.role_name(str(slots[slot - 1][0]))])
	formation_detail.text = "Goleiro fixo · " + " · ".join(names)


func _select_order(order: int, slot: int) -> void:
	if slot >= 1 and slot <= IndividualTactics.SLOT_COUNT and order >= 0 and order < IndividualTactics.NAMES.size():
		selected_orders[slot - 1] = order


func _apply() -> void:
	if Game.career != c or not c.set_user_plan(selected, selected_formation, selected_orders):
		status.text = "Não foi possível aplicar a estratégia."
		return
	if not Game.save_career():
		status.text = "Plano aplicado na memória; gravação não confirmada. Tente salvar novamente."
		return
	Game.show_menu(CareerHub.new())


func back() -> void:
	Game.show_menu(CareerHub.new() if Game.career != null else null)
