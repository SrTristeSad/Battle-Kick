# Identidade tática dos clubes — etapa 87

Nas partidas oficiais disputadas pelo jogador no modo carreira, os adversários passam a ter um perfil fixo, derivado do ID permanente do clube. A distribuição inicial é equilibrada: 16 clubes por perfil, quatro de cada em cada divisão original. Promoção, relegamento, edição do nome e mudanças de formação não alteram a identidade. Nenhum campo novo é necessário no save. A ficha da próxima partida apresenta o perfil e uma descrição.

- Equilibrado: comportamento anterior.
- Pressão alta: linha defensiva mais adiantada, cobertura mais próxima e apoio ligeiramente mais ofensivo.
- Posse de bola: aproxima opções de apoio, valoriza passes curtos em linhas abertas e permite reciclar a posse sem repetir imediatamente o último passe.
- Contra-ataque: bloco recuado e compacto, cobertura mais profunda; após recuperar a bola, privilegia apoios avançados e passes que progridem por linhas seguras.

As variações atuam sobre decisões e posições da IA, respeitam limites de formação e não modificam atributos, física, dificuldade, alcance de desarmes ou velocidade máxima. O clube do jogador conserva o comportamento anterior nesta etapa. Partidas rápidas, Gozinho, treinos e simulação de resultados da liga permanecem inalterados. A auditoria automatizada verifica isolamento, geometria, segurança de passe, estabilidade e conclusão de partidas; o equilíbrio real e a variedade perceptível ainda precisam de dados de jogo.


## Etapa 88 — escolha da estratégia do jogador

O menu Táticas da carreira permite selecionar os mesmos quatro perfis para os próprios companheiros controlados pela IA. A escolha é explícita, independente da identidade permanente dos adversários e da formação do elenco. A tela mostra descrição e implicações de cada perfil, formação atual e perfil do próximo adversário. O botão Salvar estratégia grava a preferência; sair antes de aplicar mantém a anterior. A central informa a estratégia selecionada e a passa ao simulador somente nas partidas oficiais de carreira, seja em casa ou fora. A preferência é persistida em opts.tactic; saves anteriores usam Equilibrado. Não há custo, alteração de atributos, RNG ou calendário. Troca em tempo real durante a partida e ajustes finos serão trabalhos posteriores. Os perfis continuam com os mesmos parâmetros da etapa 87.
