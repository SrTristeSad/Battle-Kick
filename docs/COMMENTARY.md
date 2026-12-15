# Narração do Battle Kick — PT-BR

O banco inicial contém 117 falas originais, separadas entre Fut Fight (transmissão esportiva) e Gozinho (pelada de bairro). Narrador e comentarista usam um único canal de voz, com prioridade de acontecimentos, intervalo mínimo entre falas, seleção sem repetição imediata e fila curta. As legendas funcionam mesmo sem arquivos de áudio.

## Gravação e integração

1. Abra `docs/commentary_pt_br.csv` (UTF-8, separado por ponto e vírgula). Cada linha define o modo, papel de voz, emoção, texto e caminho exato.
2. Grave o texto correspondente com uma voz de narrador ou comentarista autorizada. Pode usar ElevenLabs ou gravação própria. Não incluir as indicações de emoção no áudio falado.
3. Exporte cada fala como Ogg Vorbis, mono, 24 ou 32 kHz, com volume consistente (ex.: -16 LUFS, pico verdadeiro abaixo de -1 dBTP). Evite silêncios prolongados antes da fala. Se necessário, converta um WAV/MP3 com FFmpeg:
   ```sh
   ffmpeg -i entrada.wav -ac 1 -ar 32000 -c:a libvorbis -q:a 3 saida.ogg
   ```
4. Salve com o nome e na pasta da coluna `arquivo_ogg`, mantendo os IDs. O Godot importa os arquivos automaticamente.
5. Execute `python tools/check_commentary.py` para verificar cobertura e arquivos OGG. Use `--strict` quando todos os arquivos estiverem prontos. Não existe dependência de ElevenLabs durante o jogo.

O áudio definitivo ainda não está incluído nesta etapa. Não usamos voz de narradores reais sem autorização, nem copiamos áudios de outros jogos. Verifique a licença comercial antes de distribuir um pacote de vozes.

## Comportamento

- Gol, gol contra, empate, fim de jogo, pênalti e trânsito podem interromper falas comuns.
- Fintas sem bola não são anunciadas como dribles; Gozinho não recebe falas de goleiro.
- A pausa cancela a fila. A reprise automática pode deixar terminar a chamada do gol, sem reanunciar lances gravados.
- O volume da narração é independente de efeitos e torcida. A torcida diminui durante a reprodução de voz, não durante legendas sem áudio.
- As configurações de frequência e legenda são persistidas em `user://settings.json`.
- O motor de futebol não depende da narração nem de sua aleatoriedade.
