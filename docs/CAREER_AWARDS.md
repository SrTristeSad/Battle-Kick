# Metas e troféus da carreira

A carreira preserva o Fut Fight, a divisão inicial, o regulamento da liga e os atributos existentes. Na tela **Metas e troféus**, o jogador pode acompanhar quatro metas a cada temporada: 18 pontos na liga, quatro rodadas sem sofrer gols, classificação entre os oito melhores e acesso (ou título da Copa Pitchbox, na primeira divisão).

Cada meta concluída registra uma medalha. A fase final não conta para as metas de pontos e partidas sem sofrer gols da liga. A classificação só é confirmada após a última rodada; acesso e título são confirmados ao encerrar a fase final. O resumo de partida avisa quando uma meta ou troféu é conquistado. Ao terminar a temporada, o histórico conserva as metas e o número de medalhas, sem contar a mesma temporada duas vezes.

Oito troféus permanentes registram a primeira vitória, primeira partida sem sofrer gols, três vitórias seguidas na mesma temporada, classificação, liga invicta, título de divisão, acesso e Copa Pitchbox. Não existe moeda, compra de vantagens, bônus de atributo nem metas diárias. Os prêmios são registros de desempenho, não uma mudança no equilíbrio esportivo.

O save v3 guarda os troféus e as notificações de resultado. Saves v1/v2 continuam compatíveis: fatos comprovados pelo histórico e resultados da temporada atual são recuperados; medalhas de temporadas passadas cujos resultados não foram arquivados não são inventadas. A correção do teste anterior usa uma conversão explícita para int, pois o dicionário de estatísticas fornece Variant.

As metas de 18 pontos e quatro jogos sem sofrer gols são parâmetros iniciais, não uma avaliação de equilíbrio em partidas humanas. O sistema de gravação de arquivos ainda não tem recuperação automática contra corrupção.
