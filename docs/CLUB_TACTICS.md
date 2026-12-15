# Identidade tática dos clubes — etapa 87

Nas partidas oficiais disputadas pelo jogador no modo carreira, os adversários passam a ter um perfil fixo, derivado do ID permanente do clube. A distribuição inicial é equilibrada: 16 clubes por perfil, quatro de cada em cada divisão original. Promoção, relegamento, edição do nome e mudanças de formação não alteram a identidade. Nenhum campo novo é necessário no save. A ficha da próxima partida apresenta o perfil e uma descrição.

- Equilibrado: comportamento anterior.
- Pressão alta: linha defensiva mais adiantada, cobertura mais próxima e apoio ligeiramente mais ofensivo.
- Posse de bola: aproxima opções de apoio, valoriza passes curtos em linhas abertas e permite reciclar a posse sem repetir imediatamente o último passe.
- Contra-ataque: bloco recuado e compacto, cobertura mais profunda; após recuperar a bola, privilegia apoios avançados e passes que progridem por linhas seguras.

As variações atuam sobre decisões e posições da IA, respeitam limites de formação e não modificam atributos, física, dificuldade, alcance de desarmes ou velocidade máxima. O clube do jogador conserva o comportamento anterior nesta etapa. Partidas rápidas, Gozinho, treinos e simulação de resultados da liga permanecem inalterados. A auditoria automatizada verifica isolamento, geometria, segurança de passe, estabilidade e conclusão de partidas; o equilíbrio real e a variedade perceptível ainda precisam de dados de jogo.


## Etapa 88 — escolha da estratégia do jogador

O menu Táticas da carreira permite selecionar os mesmos quatro perfis para os próprios companheiros controlados pela IA. A escolha é explícita, independente da identidade permanente dos adversários e da formação do elenco. A tela mostra descrição e implicações de cada perfil, formação atual e perfil do próximo adversário. O botão Salvar estratégia grava a preferência; sair antes de aplicar mantém a anterior. A central informa a estratégia selecionada e a passa ao simulador somente nas partidas oficiais de carreira, seja em casa ou fora. A preferência é persistida em opts.tactic; saves anteriores usam Equilibrado. Não há custo, alteração de atributos, RNG ou calendário. Troca em tempo real durante a partida e ajustes finos serão trabalhos posteriores. Os perfis continuam com os mesmos parâmetros da etapa 87.


## Etapa 89 — instruções táticas durante o jogo

O menu de pausa das partidas oficiais da carreira passa a incluir um botão Tática: [perfil]. Pressionar alterna entre os quatro perfis na ordem estabelecida; a seleção é aplicada ao simulador e o menu permanece aberto. A retomada da partida usa a nova estratégia. O cache de apoios e marcações é invalidado, e os papéis defensivos são recalculados no próximo tick de jogo. A instrução não muda o adversário, posse, trajetória da bola, posições, relógio, placar, atributos ou controles. O novo contador transitório de mudanças não é salvo nem influencia recompensas. A estratégia em campo é temporária: uma nova partida começa com a preferência salva no menu da carreira. Treinos, partidas rápidas, Gozinho e confrontos exclusivamente CPU não recebem esse botão. Não há mudança durante reprise, cerimônia ou após o fim da partida. A interface e a percepção dos ajustes ainda requerem teste jogável.


## Etapa 90 — adaptação do adversário ao placar

A identidade do clube continua fixa. Nas partidas oficiais de carreira com adversário CPU, o perfil efetivo pode mudar apenas durante jogo ativo: desvantagem de dois ou mais gols a partir da metade do tempo, ou qualquer desvantagem no terço final, seleciona Pressão alta; vantagem no quarto final seleciona Contra-ataque (bloco mais recuado). Empate e demais situações mantêm ou restauram a identidade original. Tempo ilimitado e gol de ouro usam o perfil original. A decisão é determinística e não altera atributos, dificuldade, RNG, posse, relógio ou controles. Não há ajustes baseados em precisão de passes, chutes ou estatísticas de desempenho nesta etapa. O cache tático é recalculado na ordem usual; um perfil já ativo não conta como mudança. A interface pode mostrar uma notificação breve quando não há aviso mais importante; o relatório final inclui perfis e contagem de alterações. Testes cobrem limites de tempo, mando, isolamento, identidade, recálculo e ausência de teleporte. As metas são iniciais e ainda precisam de validação em partidas reais.

A validação das etapas 88 e 89 permaneceu bloqueada por workflows que terminaram sem etapas ou logs disponíveis. A etapa 89 foi reexecutada nas três verificações, novamente sem logs. Isso não comprova erro de compilação nem sucesso: não há confirmação de uma build jogável posterior à etapa 87.


## Etapa 92 — cobertura automatizada das táticas

A matriz headless cobre todas as 16 combinações de estratégias iniciais em ambos os mandos (32 partidas), além de oito partidas com uma mudança de instrução na metade do tempo. Usa os mesmos elencos gerados por seed, mandos invertidos, dificuldade normal e comandos de jogo do controlador simulado. Registra tempo de jogo em cada perfil e mudanças automáticas/manuais; verifica decisão efetiva, invariantes físicas, continuidade do relógio, ausência de teleporte e conclusão. Os resultados detalhados incluem placar e estatísticas existentes. É uma auditoria de estabilidade, não uma medição conclusiva de equilíbrio entre estilos. Nenhuma regra tática ou atributo foi modificado. A matriz ainda precisa ser executada com Godot, pois o GitHub Actions permanece bloqueado.


## Etapa 93 — relatório de desempenho por estratégia

Nas partidas oficiais da carreira, cada lado acumula oito registros fixos no total (quatro perfis por equipe), sem armazenar dados por frame. Cada registro contém ticks efetivamente jogados, gols feitos e sofridos, chutes executados, passes iniciados e concluídos e ticks de posse. A amostragem envolve exclusivamente a atualização de jogo ativo; pausas, celebrações e reprises não acrescentam tempo. Ações são atribuídas ao perfil em vigor quando ocorreram, portanto um passe iniciado sob uma estratégia pode ser concluído sob outra. Por esse motivo o relatório mostra contagens, não uma precisão percentual por perfil. A tela final apresenta tempo, proporção do tempo, gols e ações de cada perfil utilizado, separadamente para os dois clubes. Os dados são copiados no relatório da partida, sem persistência adicional no save ou efeito sobre recompensas. Os resultados ajudam a investigar o comportamento da IA, mas não demonstram causalidade ou equilíbrio competitivo por si sós. Não foram alterados os parâmetros ou decisões táticas.


## Etapa 94 — histórico tático por temporada

As partidas oficiais concluídas com relatório consistente acumulam os dados da equipe do jogador por perfil: partidas em que foi utilizado, tempo efetivo, gols feitos/sofridos, chutes, passes iniciados/concluídos e posse. A contagem de partidas analisadas e de trocas acompanha os totais. Os relatórios de ambos os lados devem concordar com o placar e tempo de jogo; perfis duplicados, números inválidos e relatórios ausentes não geram registros. Isso não altera o resultado oficial nem suas recompensas. Abandonos e resultados anteriores à introdução da análise não são estimados. A partida final é registrada antes de arquivar a temporada, e uma nova temporada inicia com quatro registros zerados. O menu Táticas exibe os dados atuais e Histórico mostra as temporadas arquivadas. Saves anteriores continuam válidos, sem inventar dados. Não se atribuem vitórias inteiras a perfis utilizados durante apenas parte da partida. Nenhum parâmetro competitivo foi alterado.


## Etapa 95 — formação e instruções dos atletas

O menu Táticas permite escolher uma das cinco formações existentes (2-2-1, 1-2-2, 2-1-2, 3-1-1 e 1-3-1), manter o goleiro fixo e definir uma preferência para cada uma das cinco posições de linha: Equilibrado, Ficar atrás, Apoiar ataque e Abrir pelas alas. A formação, a estratégia coletiva e as instruções são validadas juntas ao salvar. Nenhum atleta é substituído, nenhum atributo é alterado e a escolha não consome RNG, créditos ou partidas. As instruções acompanham as posições do elenco, não uma identidade global do atleta; a formação pode mudar a função de uma posição.

A IA aplica pequenas variações de profundidade/abertura na zona ofensiva, profundidade defensiva na instrução de recuo e pontuação dos apoios seguros. Não são ordens absolutas: recepção de passe, jogadas combinadas, pressão, cobertura e marcação têm prioridade. O goleiro e o atleta controlado diretamente permanecem com os controles anteriores. Somente os companheiros IA do clube do jogador nas partidas oficiais recebem as preferências; mudar o perfil coletivo na pausa não altera as individuais. As preferências individuais e a formação são configuradas antes da partida. Saves antigos usam instruções equilibradas. A matriz tática anterior continua verificando o comportamento padrão; novos testes cobrem persistência, geometria dos posicionamentos, proteção de jogadas prioritárias por isolamento do controlador, lado e modos. A intensidade dos ajustes é inicial e deve ser observada em jogos reais.


## Etapa 96 — instruções individuais nas combinações sem bola

As preferências individuais também orientam as tabelinhas após a recepção de um passe rasteiro confirmado. Ficar atrás prefere uma corrida curta e só participa da corrida opcional se outro atleta de linha disponível estiver pelo menos 1,5 m atrás do receptor e dentro da largura útil do campo. Se essa cobertura desaparecer, a combinação opcional termina sem alterar a posse. Apoiar ataque valoriza destinos mais profundos; Abrir pelas alas valoriza a lateral correspondente à posição da formação. Os bônus são aplicados depois das verificações existentes de espaço, linha de passe, distância, tempo restante e alcance físico.

No planejamento de apoios, o último atleta com instrução Ficar atrás fica disponível para a opção recuada quando há outro candidato de linha com uma instrução diferente para apoiar à frente. Sem alternativas, a seleção normal continua possível. O goleiro, o atleta sob controle humano, a recepção efetiva, a marcação e as ações defensivas urgentes não são restringidos. Equilibrado preserva a lógica anterior; adversários, partidas rápidas, Gozinho e treinos não recebem as preferências individuais. Não são adicionados passes automáticos, velocidade extra ou tempo adicional de combinação. Os testes cobrem os dois lados do campo, perda de cobertura, rejeição de linhas fechadas, instruções de ala e prioridade do controle manual.


## Etapa 97 — recomposição defensiva orientada pelas instruções individuais

A perda de posse precisa ser confirmada pelo mecanismo de transição já existente. Uma indicação de destino de passe não é suficiente. Enquanto durar a janela de recomposição (até 2,2 s), atletas de linha com Apoiar ataque ou Abrir pelas alas recebem uma zona defensiva ligeiramente mais recuada e compacta, limitada pela profundidade de sua função e pelas dimensões da quadra. A ala mantém o lado da formação; o centro não se torna um destino comum a todos. A zona é também referência do planejador de marcações existente, mas os alvos efetivos de marcação, pressão, cobertura e recepção continuam com prioridade.

O atleta com Ficar atrás pode ganhar uma preferência de 0,24 s no custo de seleção de cobertura durante essa mesma janela, somente se já estiver do lado defensivo da bola. A distância, velocidade real, disponibilidade, controle humano e margem de continuidade permanecem critérios de seleção. O algoritmo não modifica atributos, velocidade, comandos humanos, probabilidade de desarme ou tempo de transição. O perfil Equilibrado, os rivais e modos não oficiais preservam a lógica anterior. Os novos testes cobrem perda real versus bola solta, duração, profundidade, lateralidade, prioridade de cobertura e atletas indisponíveis nos dois lados. Não se considera a intensidade calibrada até que haja observação em partidas jogáveis.
