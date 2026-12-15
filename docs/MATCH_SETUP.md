# Seleção de partidas

Fut Fight e Gozinho mantêm entradas independentes no menu. A seleção direta de clubes substitui a necessidade de percorrer toda a liga com um único botão; a troca de equipes e o sorteio são opcionais. A cor principal e a formação/nível aparecem na seleção.

A última configuração iniciada é guardada separadamente por modo, incluindo identidade dos clubes, duração, dificuldade, modo equipe/individual e opção de piso. O treino tem seu próprio perfil. A câmera continua compartilhando a preferência por campo das opções globais. A escolha de piso no Gozinho é aleatória (padrão anterior), asfalto ou terra, e o valor explícito chega à simulação e ao cenário. O trânsito continua com as regras existentes.

Ao retornar de uma partida, os clubes e controles locais escolhidos são restaurados quando disponíveis. IDs de controles físicos não são gravados no arquivo de preferências. A configuração permite CPU contra CPU. Se um controle desconectar, a política existente de substituição é mantida.

Correção de compilação: a variável de preset do controle por toque agora se chama touch_preset, sem colidir com Control.layout_mode.

A validação automatizada verifica seleção, compatibilidade com configurações antigas e piso. A qualidade visual e a interação física em celular ainda precisam ser conferidas.


## Etapa 99 — perspectivas do Gozinho

Três opções pessoais: 1ª pessoa na altura dos olhos (modelo do atleta controlado oculto); 2ª pessoa, interpretada como câmera frontal voltada para o atleta; 3ª pessoa, câmera elevada atrás do atleta. Acompanham o atleta selecionado, não a bola. A orientação horizontal fica estável em relação à equipe, sem rotação automática com o corpo; comandos são relativos à tela. Ainda não há controle independente de olhar. A primeira pessoa usa abertura de 90 graus; as externas, 68 graus. A seta indica também a bola atrás da câmera pessoal; a barra de força tem posição alternativa e o mouse em primeira pessoa usa o centro da tela.

Disponíveis nas Configurações, na preparação e no seletor Câmera da pausa (C no teclado / Back no controle). IDs antigos preservados. Novas configurações começam em 3ª pessoa; escolhas existentes são mantidas. As vistas pessoais são para um controlador local; múltiplos controladores ou CPU-only usam a visão compartilhada. Trânsito, replays e cerimônias usam enquadramento compartilhado temporário. Fut Fight mantém quatro opções. Física e direção da bola não mudam. Testes geométricos, de comandos, enquadramento e compatibilidade; resultado visual exige teste jogável.


## Etapa 100 — quatro referências de câmera nos dois modos

Foram implementados quatro presets próprios, inspirados nas referências, sem importar código ou assets de outros jogos: Longitudinal (FIFA Street 2, visão da jogada de trás da equipe); Orbital (Rematch, câmera individual com rotação horizontal independente); Individual próxima (OutMatch, enquadramento mais elevado e próximo, com eixos estáveis para toque); Tática elevada (FIFA Street 2012, visão panorâmica em perspectiva inclinada). Os presets têm IDs 7–10 e aparecem tanto no Gozinho quanto no Fut Fight. Os IDs 0–6 anteriores não mudam. Fut Fight mantém suas quatro opções anteriores; Gozinho conserva as sete. A câmera Longitudinal é o padrão para novas configurações do Gozinho, sem substituir escolhas explícitas anteriores.

Na Orbital, N/M no teclado (inclusive ao usar mouse), eixo horizontal do analógico direito do controle conectado, ou arrasto em espaço livre da metade superior direita no controle de toque rotacionam a câmera. Os botões e o joystick de movimento têm prioridade; a rotação altera os eixos de comando somente conforme a orientação exibida. Não há mira independente para o chute de Fut Fight nem alteração de física. As câmeras pessoais exigem um controlador local; a Longitudinal serve como alternativa compartilhada para elas. Treinos especializados preservam suas câmeras próprias. Configurações, preparação, pausa e atalho C/Back usam IDs persistentes e seleção compatível com cada modo. Os testes cobrem listas, geometria, controles, fallback, persistência e zonas de toque. É uma adaptação ao motor e aos modelos existentes, não uma reprodução 1:1 das câmeras originais; a visibilidade real com obstáculos e em telas pequenas requer teste visual.


## Etapa 101 — proteção visual das câmeras individuais

As câmeras pessoais ganharam um braço horizontal com limite analítico, independente de colisões do jogo. No Fut Fight, a lente permanece dentro das linhas arredondadas da quadra, com margem de 26 cm em relação aos limites geométricos. No Gozinho pode usar até 1,5 m da calçada e o corredor livre além dos gols, sem entrar na faixa das casas. O braço encurta imediatamente ao encontrar o limite e volta gradualmente ao comprimento original quando houver espaço. A elevação é preservada para manter o atleta visível; a inclinação se ajusta sem mudar o rumo horizontal dos comandos. O enquadramento no centro do campo continua igual. As fachadas e cercas próximas voltam a ser visíveis nas perspectivas pessoais internas e são ocultadas novamente nas vistas compartilhadas e reprises.

Não se adicionaram corpos físicos, raycasts ou alterações à bola, atletas, paredes de rebote e regras. A proteção utiliza a geometria conhecida dos campos; não é detecção arbitrária de toda malha do cenário. Os testes cobrem os dois lados, cantos arredondados, limites laterais e de fundo, oito ângulos orbitais, visibilidade do atleta em 4:3, recuperação do braço, eixos dos controles e restauração das decorações. A validação geométrica não substitui um teste visual de uma partida real.


## Etapa 102 — acompanhamento visual da bola

Nas câmeras externas individuais, a abertura vertical pode aumentar até 14 graus para tentar incluir a bola próxima e à frente da câmera (até 9 m do atleta no Gozinho ou 14 m no Fut Fight). A lente abre mais rapidamente do que fecha, sem alterar direção horizontal, braço, posição do atleta ou entradas do controlador. Primeira pessoa conserva sua abertura fixa. A bola distante ou atrás da câmera não força rotação. Fora da imagem, a seta indica também a distância horizontal real até o atleta controlado. Um receptor de passe confirmado fora da imagem pode receber um marcador distinto, desde que separado do indicador da bola. Respeita a opção existente de indicador de passe e não representa recepção garantida. Pausas, trânsito, replays e cerimônias preservam suas regras de apresentação. A lente limitada não garante enquadramento simultâneo de todos os alvos. Testes cobrem limites de abertura, suavização, orientação e posição dos indicadores. Não há alterações na física.


## Etapa 103 — seleção direta durante a partida

Na pausa, Câmera abre um submenu com todas as perspectivas realmente disponíveis para a configuração atual. A atual é destacada; cada botão informa sua perspectiva e emite o ID persistente correto, não a posição na lista. O painel tem duas colunas em telas largas, uma em telas menores e rolagem vertical com acompanhamento do foco. Escolher aplica imediatamente e retorna à pausa, sem avançar a partida. Voltar (inclusive Escape/Back de pausa) fecha apenas o seletor. A troca rápida C/Back durante o jogo continua funcionando. Partidas compartilhadas não oferecem câmeras individuais; exercícios especializados de goleiro, passe e finalização mantêm a alternância própria. Mudanças de câmera preservam a limpeza de comandos e a gravação da preferência por modo; não há alterações na física ou nas regras. A apresentação foi testada por verificações de catálogo, dimensões e interação programática, sem inspeção visual em dispositivo.


## Etapa 104 — orientação e posse no minimapa

O minimapa mantém a geometria e a orientação fixa do campo, em todos os modos. Nas perspectivas individuais, uma seta azul-clara junto ao atleta controlado representa o rumo horizontal efetivo da câmera, calculado pela mesma conversão usada no direcional. Girar a câmera Orbital modifica a seta, não o mapa nem as posições reais. A indicação segue o atleta atualmente controlado e desaparece em perspectivas compartilhadas, interrupções ou ausência de um sujeito válido. Um anel amarelo indica qual atleta tem a posse confirmada pela simulação, inclusive o adversário; bola solta não destaca um possuidor. A posse e a troca de atleta atualizam imediatamente; a rotação da câmera só redesenha a indicação, mantendo a amostragem usual de 20 Hz das posições. Não há nova câmera, previsão de trajetória, seleção automática de jogador ou mudança nas regras. Testes cobrem os dois campos e lados, rotação, dimensões do minimapa compacto, mudança de posse e limpeza dos indicadores. O ajuste de legibilidade em uma tela física ainda depende de teste visual.


## Etapa 105 — recentralização da câmera orbital

A câmera Orbital pode voltar ao rumo de ataque da equipe mediante comando explícito: H no teclado (também no modo mouse), deslocamento para baixo do analógico direito (sem usar R3, que continua disponível para ações), ou dois toques curtos próximos na área livre de olhar do celular. A rotação segue o caminho angular curto a uma velocidade máxima de 7,5 rad/s, terminando no eixo original. Um giro manual cancela o retorno, e pausas/interrupções impedem seu avanço. A leitura do eixo usa limiares de entrada/saída distintos; o gesto de toque rejeita arrastos, toques cancelados, distantes e demorados, além de limpar a sequência ao mudar a disponibilidade da câmera. Botões e joystick de movimento mantêm prioridade. A direção do controle acompanha o enquadramento real, sem alterar fisicamente atleta, bola, alvo de chute ou relógio. A posição orbital não passa a perseguir automaticamente o gol. Outros modos de câmera e exercícios especializados mantêm seus controles. Há testes para os dois lados, velocidade angular, cancelamento, histerese e gesto de toque; a ergonomia em controles e dispositivos reais ainda requer verificação.


## Etapa 106 — transição entre atletas nas câmeras individuais

As perspectivas externas individuais suavizam a translação ao trocar o controle entre atletas próximos, sem alterar a orientação horizontal, a posição dos atletas ou a escolha do destinatário do passe. O atraso espacial é limitado a 1,15 m no Gozinho e 1,6 m no Fut Fight. Saltos superiores a 3,5 m na rua ou 5 m na quadra, início de enquadramento, troca explícita de câmera e mudanças de atleta sem avanço de tempo continuam instantâneos. Primeira pessoa permanece ligada ao sujeito real, sem interpolar entre corpos. A proteção de paredes e a lente adaptativa continuam em uso. Antes de aceitar a posição intermediária, a projeção verifica se os pés e a cabeça do novo atleta permanecem dentro da imagem; caso contrário, corta para o atleta real. Indicadores e comandos continuam associados ao novo atleta desde a troca, não ao antigo ponto de enquadramento. A suavização usa parâmetros iniciais conservadores; a sensação visual em partidas reais ainda precisa de avaliação. Testes cobrem aproximação, convergência, cortes, limites, orientação e ambos os lados dos dois campos.
