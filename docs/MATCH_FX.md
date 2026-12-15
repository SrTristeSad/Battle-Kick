# Efeitos visuais de partida

Os poderes mantêm o halo de identificação e as cores originais. Superforça ganha pequenos fragmentos facetados, velocidade usa rastros alongados e fogo usa brasas ascendentes e rastro quente mais fino, preservando os painéis da bola. Impactos são gerados por eventos reais de liberação de chute, ativação de poder, defesa, golpe, trave e gol, não pelo botão pressionado. Um passe comum não ganha explosão visual. As partículas são curtas, sem colisão, sem RNG da partida e sem efeitos de tela cheia. A luz local é limitada, sem sombras, e decai rapidamente.

| Perfil | Partículas simultâneas | Ondas no chão | Segmentos do rastro de fogo | Luzes extras |
|---|---:|---:|---:|---:|
| Automático (gráficos altos) | 48 | 6 | 8 | 1 |
| Reduzido / gráficos baixos | 20 | 3 | 4 | 0 |
| Mínimo | 0 | 0 | 2 | 0 |

O perfil Mínimo mantém as informações essenciais de poder e bola. O automático acompanha a configuração gráfica, que usa Baixo por padrão em celulares. Efeitos visuais pode ser ajustado em Opções para a próxima partida. A geometria das partículas é agrupada em um MultiMesh; ondas e luz são reutilizadas, sem alocação de nós por evento. A lotação descarta efeitos de menor prioridade antes dos impactos importantes. Pausa, trânsito, reposição, reprise e fim de jogo limpam os impactos transitórios; os estados de poder e rastro de fogo continuam sendo apresentados pelas informações já gravadas na reprise. Não foi alterado o formato da gravação nem foram inventados eventos de impacto na reprise.

A iluminação do Gozinho fica mais quente, e a do Fut Fight mais neutra, com alterações moderadas na luz principal e preenchimento. Não há novas luzes fixas no cenário nem pós-processamento obrigatório. Dano, recargas, alcance, energia, física da bola e controles continuam iguais. Os testes verificam orçamentos, reutilização, prioridade, remoção e preservação da simulação. O smoke exercita a geometria dos efeitos nos executáveis exportados. A aparência e o custo real na GPU de um celular precisam ser avaliados em jogo.
