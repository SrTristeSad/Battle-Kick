# Narração do Battle Kick — PT-BR

O banco contém 270 falas originais, separadas entre Fut Fight (transmissão esportiva) e Gozinho (pelada de bairro). Narrador e comentarista usam um único canal de voz, com prioridade de acontecimentos, intervalo mínimo entre falas, seleção sem repetição imediata e fila curta. As legendas funcionam mesmo sem arquivos de áudio.

## Gravação e integração

1. Abra `docs/commentary_pt_br.csv` (UTF-8, separado por ponto e vírgula). Cada linha define o modo, papel de voz, emoção, texto e caminho exato.
2. Grave o texto correspondente com uma voz de narrador ou comentarista autorizada. Pode usar ElevenLabs ou gravação própria. Não incluir as indicações de emoção no áudio falado.
3. Exporte cada fala como Ogg Vorbis, mono, 24 ou 32 kHz, com volume consistente (ex.: -16 LUFS, pico verdadeiro abaixo de -1 dBTP). Evite silêncios prolongados antes da fala. Se necessário, converta um WAV/MP3 com FFmpeg:
   ```sh
   ffmpeg -i entrada.wav -ac 1 -ar 32000 -c:a libvorbis -q:a 3 saida.ogg
   ```
4. Salve com o nome e na pasta da coluna `arquivo_ogg`, mantendo os IDs. O Godot importa os arquivos automaticamente.
5. Execute `python tools/check_commentary.py` para verificar cobertura e arquivos OGG. Use `--strict` quando todos os arquivos estiverem prontos. Não existe dependência de ElevenLabs durante o jogo.

As vozes definitivas ainda não estão incluídas. O pacote de prévia usa síntese eSpeak NG, deliberadamente provisória. Não usamos voz de narradores reais sem autorização, nem copiamos áudios de outros jogos. Verifique a licença comercial antes de distribuir um pacote de vozes.

## Comportamento

- Gol, gol contra, empate, fim de jogo, pênalti e trânsito podem interromper falas comuns.
- Fintas sem bola não são anunciadas como dribles; Gozinho não recebe falas de goleiro.
- Bloqueios de chute, espalmadas, tabelinhas concluídas, contra-ataques, cruzamentos e finalizações aéreas têm chamadas próprias. Um novo chute da mesma equipe até três segundos após uma sobra verificada pode gerar a chamada de rebote; retomada adversária ou interrupção cancela o contexto.
- A pausa cancela a fila. A reprise automática pode deixar terminar a chamada do gol, sem reanunciar lances gravados.
- O volume da narração é independente de efeitos e torcida. A torcida diminui durante a reprodução de voz, não durante legendas sem áudio.
- As configurações de frequência e legenda são persistidas em `user://settings.json`.
- O motor de futebol não depende da narração nem de sua aleatoriedade.


## Produção em lote e pacote instalável

Ferramenta: `tools/prepare_commentary.py` (Python 3 e FFmpeg no PATH). Não há geração paga automática. O GitHub Actions "Commentary preview pack" produz um ZIP separado com vozes sintéticas provisórias, usando eSpeak NG. Não é a voz definitiva e não altera as exportações normais do jogo.

- Importar gravações próprias: organize `gravacoes/<modo>/<voz>/<id>.wav` (ou MP3/OGG), depois rode `python tools/prepare_commentary.py --source gravacoes`. Arquivos existentes são preservados.
- Ver o plano sem modificar arquivos: `python tools/prepare_commentary.py --source gravacoes --dry-run`.
- Gerar prévia grátis local: `python tools/prepare_commentary.py --draft` (instale também eSpeak NG). Saída em `build/commentary-preview`.
- Produção opcional com ElevenLabs: copie `tools/commentary_voices.example.json` para `.local/commentary_voices.json`, escolha IDs de voz autorizados e defina a variável de ambiente ELEVENLABS_API_KEY no seu computador. Teste primeiro `python tools/prepare_commentary.py --elevenlabs --voice-config .local/commentary_voices.json --dry-run --limit 4`. Só o comando com `--allow-paid` chama a API. Use `--limit`, `--mode` e `--role` para controlar o lote. Não salve a chave em arquivos versionados. A ferramenta conserva os MP3 brutos em `.local/commentary_raw` para evitar pagar novamente se a conversão falhar. Nunca faz novas tentativas automáticas de uma chamada paga.
- Para instalar um pacote de prévia em um jogo existente no Windows, copie a pasta `commentary` do ZIP para `%APPDATA%/Godot/app_userdata/Battle Kick/`. Para Android ou exportação definitiva, copie os áudios autorizados para `assets/commentary/pt_br` antes de exportar. Um pacote local em `user://commentary/pt_br` tem precedência sobre os áudios embutidos; remova-o para voltar às vozes oficiais. O jogo precisa ser reiniciado entre alterações.

A documentação oficial da API de voz está em https://elevenlabs.io/docs/api-reference/text-to-speech/convert/. A escolha do modelo, voz e licença é responsabilidade de quem produz o pacote.

## Etapa 70 — chamadas de jogadas especiais

Foram acrescentadas 72 falas (12 categorias, três variantes em cada modo) para chute colocado, chute de primeira, elevação, cabeçada, voleio, bicicleta, pedalada, corte lateral, giro de retorno, arrancada com bola, tentativa de finta e golpe fortalecido. As categorias anteriores e seus IDs permanecem disponíveis. O narrador anuncia o contato confirmado; o comentarista reage às técnicas e golpes. Uma tentativa de finta não é anunciada como drible bem-sucedido. Domínio de peito exige o sinal explícito da simulação, não apenas altura. O cruzamento real e o subtipo do chute têm preferência sobre uma descrição genérica do contra-ataque; rebote verificado continua prioritário, exceto chute de fogo.

O diretor cancela chamadas ainda não iniciadas quando a posse, o contato ou uma interrupção torna a descrição antiga. O resultado de uma finalização (trave, defesa, espalmada ou bloqueio) pode substituir a chamada do chute mesmo com prioridade numérica menor. A saída do trânsito interrompe a fala contraditória de entrada. Chamadas de chute e resultado aguardam no máximo 1 s antes de iniciar; outras usam prazos específicos. Reações de gol e fim de jogo preservam a prioridade. A sequência de passes expira após 8 s sem recepção confirmada. O contexto de rebote usa o identificador de toque, quando disponível, além da equipe e janela anterior de 3 s. A narração continua independente da física, com apenas um canal e uma fala pendente; não há conversa simultânea entre vozes. A CI verifica a correspondência literal do CSV com o catálogo. A atualização do CSV dispara a produção do pacote eSpeak de prévia; não inclui vozes profissionais ou síntese paga.
