# Seleção de partidas

Fut Fight e Gozinho mantêm entradas independentes no menu. A seleção direta de clubes substitui a necessidade de percorrer toda a liga com um único botão; a troca de equipes e o sorteio são opcionais. A cor principal e a formação/nível aparecem na seleção.

A última configuração iniciada é guardada separadamente por modo, incluindo identidade dos clubes, duração, dificuldade, modo equipe/individual e opção de piso. O treino tem seu próprio perfil. A câmera continua compartilhando a preferência por campo das opções globais. A escolha de piso no Gozinho é aleatória (padrão anterior), asfalto ou terra, e o valor explícito chega à simulação e ao cenário. O trânsito continua com as regras existentes.

Ao retornar de uma partida, os clubes e controles locais escolhidos são restaurados quando disponíveis. IDs de controles físicos não são gravados no arquivo de preferências. A configuração permite CPU contra CPU. Se um controle desconectar, a política existente de substituição é mantida.

Correção de compilação: a variável de preset do controle por toque agora se chama touch_preset, sem colidir com Control.layout_mode.

A validação automatizada verifica seleção, compatibilidade com configurações antigas e piso. A qualidade visual e a interação física em celular ainda precisam ser conferidas.
