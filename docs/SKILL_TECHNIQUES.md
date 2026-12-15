# Fintas direcionais

O botão de finta existente interpreta a direção relativa à orientação do atleta humano com a bola. Frente: arrancada; lateral/diagonal ampla: corte lateral; para trás: giro de retorno; sem direção: pedalada. Sem bola, o botão continua sendo arrancada. A IA mantém o comportamento anterior.

Todos compartilham o custo de resistência, duração de 0,25 s, recarga de 0,85 s, limite de velocidade e condições de disponibilidade anteriores. Cortes, giros e pedaladas iniciam com velocidade reduzida e atingem no máximo o multiplicador existente. Não há invulnerabilidade adicional, stun, teleporte de atleta ou nova moeda. A bola permanece na mesma posse e segue alvos próximos aos pés, com trajetória em arco no giro e alternância lateral na pedalada. A proteção original contra desarme durante uma finta não aumenta. Perder a posse cancela a finta de condução; passes, chutes, guarda e golpes continuam interrompendo o movimento conforme as regras existentes.

Os movimentos utilizam os clipes e o esqueleto disponíveis, com pequenas rotações procedurais distintas de tronco, quadril e pernas, sem novos arquivos de animação. O treino informa as direções, e a mensagem visual identifica a técnica. A reprise recebe uma seção opcional com quatro valores por atleta (tempo restante, tipo, lado e presença da bola); os offsets anteriores continuam intactos. O render usa os dados do quadro, sem inventar a finta em snapshots anteriores.

Cinco testes cobrem escolha, custos, trajetórias, cancelamento e reprise. As novas poses não são captura profissional nem IK de contato, e ainda precisam de inspeção visual e teste com controles físicos.
