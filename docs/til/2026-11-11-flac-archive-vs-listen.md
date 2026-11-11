# TIL 2026-11-11: archivar FLAC no es lo mismo que escuchar FLAC

Hoy entendí por qué "archivar FLAC pero escuchar Opus" no es contradicción:

- FLAC es el negativo digital. Lo guardo una vez en el server (~330MB/hora en 16/44.1).
- En el celu escucho ese mismo FLAC transcodificado a Opus 160 (~72MB/hora, 5x menos). A ciegas, level-matched, es indistinguible (ITU-R 2026: 160kbps p=0.747 indistinguible; 128kbps sí detectable por golden-ears en clave).
- Escuchar el FLAC directo no suena peor, suena igual y gasta 5x batería/datos/espacio. Por eso "casi nunca" en móvil.
- El caso que rompe Opus 128 es clave/harpsicordio barroco (pre-echo + reverb). Ahí Opus 160.
- Aprendí: el sighted bias ("veo FLAC 24/192, escucho mejor") se cae en ABX. Si no paso 9/10 en ABXAudio con Rameau clave sola, no distingo nada.

Setup actual: FLAC torrenteado + KZ Castor Silver Harman (31-35Ω, 105dB, 2xDD, sin BA real) desde celu sin DAC externo = óptimo sin comprar nada. Cuello real: sellado de tips + master con DR decente, no el DAC.

Próximo: ABX 10 trials Opus 128 vs 160 vs FLAC en Yes - Close to the Edge y Rameau.
