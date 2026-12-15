# Diagnóstico de desempenho — Battle Kick

Em **Opções > Diagnóstico de desempenho**, ative **Registrar desempenho** antes de iniciar uma partida. Jogue normalmente, encerre a partida e volte às opções. O resumo mostra FPS médio, tempo de carregamento e pico de memória estática reportada pelo motor, quando disponível. **Copiar relatório de desempenho** copia o histórico JSON (quando o sistema oferece área de transferência). O arquivo local é `user://battle_kick_performance.json`. A opção começa desativada, não envia dados pela rede e conserva apenas os últimos 12 registros. Nenhum diagnóstico é produzido no renderizador headless.

## Métricas

- Carregamento: tempo desde a solicitação da partida até os primeiros três quadros apresentados.
- FPS médio: quadros contados divididos pelo tempo real de jogo ativo; pausas, trânsito, replays, apresentações e intervalos entre sessões de jogo são excluídos.
- Pior intervalo entre quadros e número de intervalos de pelo menos 50 ms.
- Uma amostra por segundo ativo dos monitores de processamento, física, draw calls, primitivas e nós, com média e pico amostrado.
- Memória estática do motor e memória de vídeo reportada, em MiB. Valores não disponibilizados pelo motor/renderizador são nulos; não são RAM total do processo nem VRAM total do dispositivo.
- Pontos de comparação antes de carregar, nos primeiros quadros e após a limpeza do histórico/áudio no fim da partida (a cena ainda não foi destruída).

Os relatórios registram plataforma, renderizador, versão, modo, superfície, perfil gráfico e limite de FPS. Partidas abandonadas são identificadas. A coleta agrega contadores em memória e grava uma vez por partida; não armazena dados por quadro.

## Roteiro de comparação

No mesmo dispositivo, use o mesmo perfil de gráficos, limite de FPS e duração. Faça uma partida de aquecimento, depois três partidas de Fut Fight e três de Gozinho. Compare FPS, travamentos, tempo de carga e memória **antes da carga** em partidas consecutivas. Repita no perfil baixo e alto. Compare apenas sessões de configuração equivalente; uma tendência de memória crescente merece investigação, mas não prova vazamento. Não trate o pico amostrado como máximo absoluto.

Os testes automatizados cobrem contadores e limites, não medem FPS de um dispositivo real. A validação visual e a coleta em Windows/Android ainda são necessárias.
