# Battle Kick — roteiro de teste alfa 0.1.1-alpha.1

## Antes de jogar
- Obtenha o artefato correspondente à plataforma no GitHub Actions. No Windows, aguarde o teste nativo e use **BattleKick-Windows-x86_64**, não o pacote candidato. No Android, use **BattleKick-Android-arm64**.
- BUILD-INFO.json contém a versão, o commit, a plataforma e o SHA-256 do binário. Compare a versão mostrada no menu com o arquivo.
- Extraia o ZIP inteiro. Windows: execute Iniciar.bat. Android: instale o APK manualmente ou use Instalar-com-ADB.bat (Python 3 e Android SDK Platform-Tools).
- O pacote Android é ARM64, assinado apenas para teste. Não é uma versão para publicação na Play Store. Não desinstale uma versão com assinatura diferente sem salvar os dados importantes.

## Partidas e regressões
- [ ] Fut Fight: iniciar partida, mover, passar, carregar/soltar chute, fintar, bloquear, usar poder, defender e marcar gol.
- [ ] Gozinho: jogar no asfalto e na terra; conferir a bola fora, gols improvisados, passagem de um/dois carros e retomada exata do jogo.
- [ ] Usar os dois esquemas de toque, verificar todos os botões enquanto mantém o direcional pressionado, testar teclado e joystick quando disponíveis.
- [ ] Trocar controles durante a pausa, desconectar/reconectar joystick e verificar ausência de comandos presos.
- [ ] Pausar/retomar, abrir e sair da reprise, terminar a partida e jogar novamente.
- [ ] Selecionar clubes, sortear, trocar os lados, alterar câmera, duração e dificuldade; confirmar que as escolhas retornam por modo.
- [ ] Verificar que os limites de controles são respeitados: três humanos por time na rua e cinco na quadra.
- [ ] Conferir narração/legendas, volumes e o pacote opcional de vozes.
- [ ] Em Android, alternar de aplicativo e retornar; conferir áudio, orientação, safe area, controles e ausência de travamento.
- [ ] Fazer duas partidas completas consecutivas em cada modo, testar desempenho e temperatura.

## Relato de erro
Informe versão e commit (BUILD-INFO.json), plataforma/aparelho, modo, passos para reproduzir, resultado esperado e observado. Windows: BattleKick.log gerado por Iniciar.bat. Android: com depuração USB autorizada, execute `python android_test.py --log BattleKick-Android.log` enquanto o jogo estiver aberto. O utilitário coleta somente o log recente do processo atual, não apaga configurações nem instala nada sem solicitação. Revise os arquivos antes de compartilhá-los.

A compilação e os testes automatizados não certificam a qualidade visual, ergonomia, desempenho em aparelhos reais ou aprovação pela Play Store. A narração definitiva não está embutida; as legendas funcionam sem pacote de vozes.

## Atualização e recuperação de opções

O instalador ADB do ZIP verifica os metadados e o SHA-256 do APK antes de acessar o dispositivo. Um APK avulso ainda pode ser instalado pelo script sem manifesto, caso nenhum arquivo de integridade esteja presente; o BAT do pacote exige os dois arquivos. A verificação detecta corrupção, não autentica o autor do pacote. Atualizações continuam usando apenas `adb install -r`: não há downgrade forçado, desinstalação nem limpeza de dados. A chave de depuração do CI é descartável e sua continuidade depende do cache; incompatibilidade de assinatura exige uma atualização assinada de forma compatível, não remoção dos dados.

As opções usam `settings.json`, `settings.json.tmp` e `settings.json.bak` na pasta de dados do jogo. O JSON antigo continua compatível. A leitura prioriza a versão principal válida, depois a pendente e a cópia anterior. Arquivos ilegíveis são preservados como `.damaged` na próxima gravação bem-sucedida. Valores conhecidos inválidos são ajustados aos padrões ou limites do jogo; opções desconhecidas são mantidas. Em Opções, uma mensagem informa recuperação, uso de padrões ou erro de gravação. A carreira e seus arquivos continuam com o sistema de recuperação próprio. Nenhum identificador de pacote ou caminho de dados foi alterado. Teste manualmente atualização sobre uma instalação anterior com saves e preferências reais.

## Backups pelo menu do jogo

Em Opções > Backup e restauração, escolha configurações ou uma das três vagas. Crie um backup local (arquivo `.bkbackup` em `user://backups`), selecione na lista ou abra um arquivo externo. A prévia indica o tipo, a data, a versão e a carreira quando aplicável. Confirme o destino antes de restaurar. A cópia anterior é gerada antes da substituição; se isso falhar, a restauração é cancelada. Arquivos sem versão válida são arquivados separadamente antes da tentativa. O formato inclui SHA-256 para detectar corrupção, não assinatura criptográfica do autor. Apenas uma vaga ou as configurações são restauradas por vez; nenhuma outra vaga é alterada. Uma carreira aberta deve ser fechada primeiro. O backup não inclui liga CSV, pacote de vozes, relatórios de desempenho ou arquivos de depuração. No Windows é possível abrir a pasta local e salvar outra cópia pelo seletor. No Android, o armazenamento local funciona dentro dos dados do app; a escolha de pastas externas depende das permissões e do suporte do seletor do sistema e ainda precisa de teste real. Não desinstale o jogo contando com a sobrevivência de um backup na pasta interna: exporte uma cópia acessível fora dos dados do app antes.

## HUD e toque responsivos

O posicionamento de avisos e instruções considera a altura dos painéis superiores visíveis. O aviso de trânsito substitui temporariamente os banners de eventos. Legendas não reservam altura para o radar quando ele está desativado ou não cabe. As regiões dos botões são reutilizadas entre desenho e hit-test e recalculadas ao mudar tamanho, perfil, área segura ou combate. O direcional flutuante é desenhado dentro da metade esquerda da área segura; a direção física do comando não é alterada. Os tamanhos de fonte e margens foram ajustados para telas estreitas. Verifique visualmente o HUD em ambos os modos, com radar ligado/desligado, os dois layouts de toque, recorte de tela e tamanhos extremos de botões. Os testes geométricos não substituem a avaliação de conforto e legibilidade em aparelhos físicos.

## Personalização dos controles de toque

Em Opções > Personalizar posição dos botões, escolha o perfil Compacto ou Clássico, arraste uma ação na prévia ou selecione-a e use as setas. As nove ações são ajustáveis; pausa e direcional ficam fixos para preservar as áreas reservadas. Salvar grava os deslocamentos em unidades do raio dos botões, não pixels de uma resolução específica. O perfil ativo continua definido nas opções. O desenho, o hit-test, o radar e as legendas usam a mesma geometria efetiva. Uma mudança de tela ou tamanho que torne o perfil inválido ativa o padrão completo sem apagar as posições salvas. Os controles remotos usam a preferência do aparelho que os desenha. Restaurar perfil original altera apenas o perfil em edição e exige Salvar. A prévia usa a configuração com combate, que é a atual dos dois modos principais. Verifique manualmente arraste, setas, salvamento, recortes de tela, reinício, ambos os perfis e controle remoto; os testes automatizados cobrem a geometria e serialização, não a ergonomia real.

## Tamanho, opacidade e confirmação de jogadas

O editor de botões permite escolher tamanho individual (75% a 140% do raio padrão ajustado) e opacidade individual (30% a 85%, ou herdar a opção geral), separadamente nos dois perfis. As posições da etapa anterior continuam compatíveis. A validação usa o raio real para impedir colisões e preservar as áreas reservadas; se a combinação de posições e tamanhos não couber em outra tela, a geometria volta ao padrão e a opacidade permanece personalizada. O menu permite restaurar apenas o perfil editado. Durante partidas com toque local, passes, chutes, elevação/voleio, finta, poder, golpe, defesa confirmada e troca manual recebem um breve anel de confirmação quando a simulação registra a ação do atleta controlado. Trocas automáticas não acendem o botão, e ações da CPU não contam. O controle remoto conserva as personalizações locais, mas não recebe a confirmação de eventos da simulação do anfitrião por Wi-Fi. A duração do destaque é de 0,22 s; ainda é necessário avaliar a legibilidade e conforto em aparelhos físicos.

## Resposta dos comandos na recuperação

A janela existente de 0,42 s aceita um comando de futebol no fim da recuperação ou do acompanhamento de um chute já liberado. A posse e o contato atual precisam continuar válidos; o comando mais recente tem prioridade e a execução usa o tempo normal de chute. Comandos preparados para bola em movimento são ligados ao identificador de contato. Um novo toque/desvio ou mudança de posse invalida o comando; a recepção normal ainda pode acontecer. A transferência de controle também limpa a intenção anterior da IA. Não há fila ilimitada, cancelamento de derrubadas nem redução do tempo físico de recuperação. Teste manualmente passes de primeira, tap/hold de chute, finta seguida de passe, reposições, desarmes e troca de atleta em ambos os campos.

## Finalizações e rebotes

Em Fut Fight e Gozinho, compare toque rápido e chute carregado perto do gol, parado, em corrida e sob marcação. O chute colocado usa a carga já existente, não exige novo botão. Verifique chutes de primeira, poderes, penalidades, reação dos goleiros e rebotes em ambas as superfícies. O teste automatizado cobre perfis, seleção de alvo e validade da oportunidade; não mede a sensação subjetiva de precisão ou dificuldade.

## Apresentação dos contatos

Teste corrida e parada, mudanças rápidas de direção, carrinhos que acertam ou erram, golpes normais e fortes, queda e retorno aos comandos, bicicleta e defesa do goleiro. Pause durante o contato, reproduza um gol que inclua queda ou carrinho e verifique se a pose segue o instante da simulação. Confira as duas qualidades gráficas e os dois campos. Os testes automatizados verificam clipes existentes, progressão temporal, subtipos e limites de inclinação; a aparência, contato dos pés com o chão e transições entre clipes ainda exigem teste visual.

## Passada, apoio e orientação do pé

Compare trote/corrida e parada junto à lateral, com e sem bola, em ambos os perfis gráficos. Observe mudanças de fase da passada, apoio do modelo, pequenos giros do tornozelo somente ao conduzir uma bola baixa e próxima, replays e interrupções. A simulação não usa a posição dos ossos para decidir desarmes ou chutes. Os testes exercitam a biblioteca real de animações, a presença dos ossos, os limites geométricos e o reset temporal. O ajuste de altura é limitado e não representa IK completa; não foram medidas diferenças de FPS ou de deslizamento em aparelhos reais.

## Variedade de animações

Teste passe rasteiro, passe alto, cruzamento, chute colocado curto, chute carregado, chute de fogo, elevação e chute de primeira nos dois campos. Compare o instante de liberação com a pose e o replay. Durante a janela original de escolha após gol, teste passe, chute, passe alto, voleio (braços abertos) e troca de atleta (soco no ar). A escolha não muda o tempo de parada. Verifique pedaladas para ambos os lados, cortes, giros e arrancadas. As novas poses utilizam os clipes e rig existentes; os testes verificam subtipos, tempos, snapshots e curvas de pose, não a qualidade estética final.

## Impactos especiais e câmera

Teste cruzamentos, fintas com posse, carrinhos, chutes fortes, poderes, bloqueios e defesas espalmadas em Fut Fight e Gozinho. Partículas usam o registro de contato da simulação (traves usam a posição ao final do tick de colisão), e poeira tem cor diferente na terra, asfalto e quadra. O perfil mínimo não cria as novas partículas nem tremores; o reduzido conserva o orçamento anterior e reduz o tremor. Em Opções, Tremor de câmera pode ser desativado independentemente do perfil. Compare a câmera normal e de campo inteiro, incluindo chute em direção ao gol, chute para fora, pausa, trânsito, replay e diferentes proporções de tela. A antecipação é apenas uma estimativa visual da passagem próxima ao gol, sem determinar resultado. A torcida escolhe a reação mais forte de cada tick, sem somar impactos repetidos. Os testes verificam os limites, os metadados e a seleção das reações; a intensidade visual, o conforto e o FPS em aparelhos físicos ainda precisam ser avaliados.

## Narração contextual das jogadas especiais

Com legendas e/ou vozes locais instaladas, compare os subtipos de finalização, fintas, domínio de peito real, chute de fogo seguido de defesa/trave/gol, rebotes após troca de posse, cruzamentos e pausa do trânsito. Verifique se chamadas não iniciadas são descartadas quando o lance muda, se o resultado substitui o chute e se a retomada cancela a fala de carro chegando. Teste as três densidades, comentarista desativado, pausa, replay e volume zerado. O pacote de prévia é sintético; os testes não certificam naturalidade, ritmo subjetivo ou a qualidade de uma gravação profissional.

## Ambientação sonora e passos

Teste quadra, asfalto e terra: trote/corrida, parada contra limites, recepções no pé/peito, cabeçadas, elevação, carrinho sem contato e com desarme, golpes normais/fortes/guardados e espalmadas. Em cooperação e versus, verifique os passos próximos dos dois controles. Compare torcida da arena e murmúrio de bairro, trânsito, controles de volume, narração, pausa e replay. Os testes verificam seleção, cache, atenuação, cadência e limites, não a qualidade acústica final. Nenhum arquivo externo é necessário para estes efeitos.

## Apresentação da partida — etapa 72

A tela de carregamento mostra o confronto e o modo real (inclusive final, rivalidade ou mata-mata), preservando as fases de progresso. Os dois primeiros frames completos sob a tela de carregamento não avançam o relógio da partida nem a introdução. A abertura opcional mostra a visão do campo, a equipe da casa, a visitante e uma breve volta ao campo antes do início. As escalações apresentam número, nome, função, atleta sob controle humano e desenho da formação real; Gozinho lista somente os três jogadores ativos e não inventa goleiro. Na tela estreita/baixa, o desenho desaparece antes dos nomes. Em alturas extremas o card mantém só as informações gerais e a opção de pular. A entrada desloca os atletas de linha conjuntamente para preservar a separação e limita o deslocamento do goleiro. Os tempos da apresentação foram ampliados de 4,4/5,4 s para 6,4/7,4 s para dar espaço às escalações; é possível pular ou desativar em Opções como antes. Treino e CPU contra CPU continuam sem introdução. Teste início automático, pular por teclado/joystick/toque, foco perdido, primeira partida, reabertura, cooperação, versus, telas estreitas e equipes com nomes longos. A apresentação não avança simulação, altera escalação ou sorteia resultados. Testes automatizados verificam dados, limites, fases e visibilidade compacta; layout e câmera ainda precisam de verificação visual em aparelhos reais.

## Etapa 73 — relatório e melhores momentos

O relatório pós-jogo apresenta o destaque no início, líderes com empate compartilhado, camisa e função do atleta, chutes no alvo, precisão, tempo de posse e controle humano, além de bloqueios de chute, cruzamentos liberados e finalizações aéreas efetivas. Bloqueios confirmados contribuem até 0,65 ponto para a nota. Empates de nota usam o valor antes do arredondamento e as contribuições registradas; não há mudança de atributos ou prêmio de carreira. A cerimônia também mostra o destaque, sem prolongar sua duração.

Quando a preferência de reprises está ativada e não é treino, ficam até seis clipes da sessão, de até 3,6 s de simulação cada, priorizando gols, defesas, bloqueios e outros lances registrados. Um resultado substitui a preparação imediata quando mais relevante. No relatório, selecione um lance para rever snapshots reais com a câmera de replay. O botão Voltar ao relatório, cancelar, pausa, controle após o breve início ou conclusão automática retornam ao mesmo relatório, sem continuar a partida, alterar placar ou registrar novo resultado. As reprises selecionadas não reproduzem áudio histórico nem gravam vídeo, e o arquivo de frames é descartado ao sair. Teste gol antigo após vários minutos, último lance, placar empatado, replay desativado, retorno pelo toque/teclado/controle e perda de foco. Verifique a leitura do relatório em telas estreitas. Os testes verificam as amostras e os cálculos; o fluxo visual requer validação em aparelho real.
