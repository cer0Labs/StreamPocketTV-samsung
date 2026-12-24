# Por verificar en una tele de verdad

Todo está probado contra una tele de mentira que se comporta como cuentan los manuales, el código de Tizen y las grabaciones. Esto es lo que
solo se puede saber delante de una de verdad, por orden de lo que más cambiaría la app.

**Qué apuntar.** La app lo hace casi todo: en Ayuda → «Datos para quien te ayuda» está lo que ha ido pasando y cuándo, y se puede enviar. De
`http://TELE:8001/api/v2/`, solo `model`, `modelName`, `Language`, `FrameTVSupport`, `PowerState` y `developerMode`. Nada más: el resto lleva el nombre de
la wifi, direcciones e identificadores, y esto es público.

## El recorrido

1. El aviso de «Permitir»: ¿sale arriba a la derecha?, ¿está marcado «Permitir»?, ¿qué pone en español?
2. Tras «Permitir», ¿llega el móvil solo a «Configuración de la aplicación»? ¿Y si el menú ya estaba abierto?
3. ¿Se abre la ventana al escribir el móvil 1 2 3 4 5? Dentro de los ajustes de las apps no consta ninguna prueba en teles de 2025 o 2026.
4. ¿Rellena bien las cuatro casillas? ¿Salta sola la tele a la siguiente? Al escribir en una que ya tiene un número, ¿lo cambia o lo añade?
5. ¿Queda marcado «Aceptar» al final, y no «Cancelar»?
6. ¿Cambian `developerMode` y `developerIP` nada más aceptar? Todo apunta a que sí.
7. Con el botón apretado hasta las letras, ¿se reinicia? ¿Cuánto tarda en abrirse el puerto 26101?
8. Apagada con un toque corto, ¿contesta `standby`?

## La firma

9. ¿Instala una tele de 2022 la app firmada en casa? ¿Y a partir del 1 de enero de 2027?
10. ¿Entra de verdad la cuenta de Samsung, con código por mensaje, y da los dos certificados? ¿Y una hecha con Google?
11. ¿Instala una tele de 2023 o posterior con ellos?
12. ¿Se actualiza sin quitar la anterior cuando los certificados se han renovado con la misma clave?

## Después

13. ¿Se abre sola la app al acabar? ¿Dónde queda en la lista, y con qué nombre?
14. ¿Contesta `GET /api/v2/applications/StrmPocket.StreamPocketTV` si está, y 404 si no?
15. ¿Qué pasa si se corta la wifi a medias?

## Con personas

Tres o cuatro personas de más de 70 años, con su móvil y una tele que no sea la suya. Decirles solo «pon esto en la tele» y no ayudar. Apuntar
dónde se paran más de 20 segundos.
