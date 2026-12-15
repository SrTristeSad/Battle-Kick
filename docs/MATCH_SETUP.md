# Seleção de partidas

Fut Fight e Gozinho mantêm entradas independentes no menu. A seleção direta de clubes substitui a necessidade de percorrer toda a liga com um único botão; a troca de equipes e o sorteio são opcionais. A cor principal e a formação/nível aparecem na seleção.

A última configuração iniciada é guardada separadamente por modo, incluindo identidade dos clubes, duração, dificuldade, modo equipe/individual e opção de piso. O treino tem seu próprio perfil. A câmera continua compartilhando a preferência por campo das opções globais. A escolha de piso no Gozinho é aleatória (padrão anterior), asfalto ou terra, e o valor explícito chega à simulação e ao cenário. O trânsito continua com as regras existentes.

Ao retornar de uma partida, os clubes e controles locais escolhidos são restaurados quando disponíveis. IDs de controles físicos não são gravados no arquivo de preferências. A configuração permite CPU contra CPU. Se um controle desconectar, a política existente de substituição é mantida.

Correção de compilação: a variável de preset do controle por toque agora se chama touch_preset, sem colidir com Control.layout_mode.

A validação automatizada verifica seleção, compatibilidade com configurações antigas e piso. A qualidade visual e a interação física em celular ainda precisam ser conferidas.


## Etapa 99 — perspectivas do Gozinho

Três opções pessoais: 1ª pessoa na altura dos olhos (modelo do atleta controlado oculto); 2ª pessoa, interpretada como câmera frontal voltada para o atleta; 3ª pessoa, câmera elevada atrás do atleta. Acompanham o atleta selecionado, não a bola. A orientação horizontal fica estável em relação à equipe, sem rotação automática com o corpo; comandos são relativos à tela. Ainda não há controle independente de olhar. A primeira pessoa usa abertura de 90 graus; as externas, 68 graus. A seta indica também a bola atrás da câmera pessoal; a barra de força tem posição alternativa e o mouse em primeira pessoa usa o centro da tela.

Disponíveis nas Configurações, na preparação e no seletor Câmera da pausa (C no teclado / Back no controle). IDs antigos preservados. Novas configurações começam em 3ª pessoa; escolhas existentes são mantidas. As vistas pessoais são para um controlador local; múltiplos controladores ou CPU-only usam a visão compartilhada. Trânsito, replays e cerimônias usam enquadramento compartilhado temporário. Fut Fight mantém quatro opções. Física e direção da bola não mudam. Testes geométricos, de comandos, enquadramento e compatibilidade; resultado visual exige teste jogável.
