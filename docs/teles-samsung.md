# Lo que se sabe de estas teles

Reunido en diciembre de 2026 de los manuales de Samsung, del código abierto de Tizen, de vídeos grabados en teles de verdad y de cientos
de casos contados por gente en GitHub. **Nada de esto se ha probado aún en una tele propia**: lo que falta por comprobar está en
[por-verificar.md](por-verificar.md).

## Qué tele es

`http://TELE:8001/api/v2/` contesta sin preparar nada: nombre, modelo, si está encendida (`PowerState`), si tiene el modo desarrollador
(`developerMode`) y a qué dirección deja instalar (`developerIP`). El campo `model` empieza por el año: `22_KANTSU2E_…`. Puede ser anterior
al año de venta: hay teles vendidas en 2025 que dicen `24_`.

- Hace falta Tizen 6.5, que es la de 2022. La versión exacta solo se sabe al conectar (`capability:` → `platform_version`).
- Una barra de sonido Samsung contesta como una tele. Se reconoce por el modelo, que empieza por `HW-`.
- Recién encendida puede no dar su nombre. No es motivo para descartarla.

## Las tres pantallas de inicio

| | Cómo es | Quién la tiene |
| --- | --- | --- |
| Palabras | Tres palabras en el centro: «Para usted», «Directo», «Aplic.» | 2024 y 2025, y las de 2022 y 2023 al día |
| Iconos | Una barra de iconos arriba; el último es Apps | 2026 |
| Cuadro | Una fila de apps que empieza por «APPS» | 2022 y 2023 que nunca se han actualizado |

En las dos primeras, 1 2 3 4 5 se escribe **dentro de los ajustes de las apps**, al final del todo de la página de apps: es lo que dice Samsung, y
ahí no se conoce ningún fallo. En la propia página de apps ha ido en unas teles y en otras no. Si se baja de más se ilumina un círculo con una
flecha; una vez hacia arriba está «Configuración de la aplicación». En la tercera se escribe en la propia página de apps.

El final de `model` dice si la tele se ha puesto al día: `_OS80`, `_T09` y `_T10` son Tizen 8, 9 y 10. Las que tienen `_T10` llevan el menú de 2026.

## El mando

Es casi igual de 2022 a 2026: encendido arriba a la izquierda, «123» justo debajo, el aro en medio y la casa debajo del aro. No tiene
números: «123» los saca en la tele, pero la primera vez suele salir un menú de ajustes y hay que pulsarlo de dos a cuatro veces. Al acabar
de escribir hay que elegir «Hecho».

Por la red, el móvil puede hacer de mando (`wss://TELE:8002`, sin modo desarrollador) si en la tele eligen «Permitir». El aviso sale arriba
a la derecha, con «Permitir» ya marcado, y dura unos 30 segundos.

- Entre tecla y tecla, 300 ms. Con menos de 100 se salta alguna.
- Los números enviados así han abierto la ventana, dentro de los ajustes, en teles de 2022 y 2024. En la página de apps, en una Frame de 2025 y un
  monitor de 2022; en otras de 2022, 2023 y 2025, no. Dentro de los ajustes no consta ninguna prueba en una de 2025 o 2026.
- La tele no dice nunca si una tecla ha servido de algo: hay que preguntárselo a la persona.
- No hay forma fiable de abrir la página de apps por su nombre ni de reiniciar la tele desde el móvil.
- El permiso se guarda con el nombre del móvil. Si se cambia el nombre, vuelve a preguntar.
- Nada de `pingInterval`: estas teles no contestan a los avisos y Dart cortaría la conexión.

## La ventana del modo desarrollador

Está en inglés en todos los idiomas, menos sus botones. «On» viene marcado. Dos trampas, vistas en grabaciones: desde «On» se baja a la
**tercera** casilla, no a la primera; y desde la última se baja a «Cancelar», no a «Aceptar». En los dos casos hay que ir a la izquierda.

En cuanto se acepta, `developerIP` ya dice lo que se ha escrito, aunque el puerto siga cerrado hasta reiniciarla.

La dirección se compara **letra por letra**: `192.168.001.034` no vale. Las teles en árabe o en hebreo la guardan del revés.

Al aceptar sale otro aviso en inglés: «Develop Mode is in **On** status». Si dice «Off», no se ha pulsado «On».

## Reiniciarla

Apagar y encender no la reinicia: solo la duerme. El propio aviso de la tele se equivoca al decir que basta con dejar el botón pulsado dos
segundos: hay que aguantar hasta que salgan las letras de arranque, unos cinco. Si no, un minuto desenchufada, también la cajita aparte si la
tiene. En las The Frame (`FrameTVSupport`) el botón casi nunca sirve: se desenchufan directamente.

La única prueba de que está lista es que el puerto 26101 **salude**. Que esté abierto no basta:

| Puerto 26101 | `developerIP` | Qué pasa |
| --- | --- | --- |
| Rechaza o no contesta | La del móvil | No se ha reiniciado de verdad |
| Se abre y se cierra al instante | Otra | El número está mal |
| Se abre y se cierra al instante | La del móvil | Está atendiendo a otro: solo atiende a uno a la vez |
| Saluda | Da igual | Lista |

## Firmar

| Tizen | Firma hecha con el SDK | Certificado de una cuenta de Samsung |
| --- | --- | --- |
| 6.5 (2022) | Sí, con el distribuidor de 2012 | Sí |
| 7.0 (2023 sin actualizar) | A veces; una actualización borra la app | Sí |
| 8.0 en adelante | No: «Invalid certificate chain» | Sí |

Por eso la app de la tele ya viene firmada de casa para las de 2022, y para las demás firma el móvil.

- **La trampa del 1 de enero de 2027.** Ese día caduca «Tizen Developers CA», quien emite el certificado de autor. La tele comprueba la firma con
  la fecha de hoy si el certificado vale hoy, y si no, con la mitad de su vida (`BaseValidator::preStep`, en `cert-svc`). Uno que acabe
  después que su emisor deja de valer ese día; uno que acabe antes vale siempre. El nuestro acaba el 31 de diciembre de 2026.
- Desde Tizen 6.5 la tele solo deja actualizar una app firmada con la misma **clave** (`IsSameAuthor`, en `app-installers`). El certificado
  puede cambiar.
- El certificado de autor de casa se hace una vez con el SDK de Tizen (el paquete `certificate-generator` 0.1.4, que trae a ese emisor) y OpenSSL 3.4 o
  posterior. En `ext.cnf`, una por línea: `basicConstraints=CA:false`, `keyUsage=digitalSignature,keyEncipherment`,
  `extendedKeyUsage=clientAuth,emailProtection` y `subjectKeyIdentifier=hash`.

  ```
  openssl x509 -req -in author.csr -CA tizen-developer-ca.cer -CAkey tizen-developer-ca-privatekey.pem -set_serial 1 \
    -not_before 20260101000000Z -not_after 20261231235959Z -extfile ext.cnf -sha256 -out author.crt
  ```

  `tool/bring_app.dart` quiere cuatro ficheros: `author.key.pem`, `author.chain.pem`, `distributor.key.pem` y `distributor.chain.pem`. Los del
  distribuidor son los del público de 2012 (`tizen-distributor-signer.p12`), nunca los del «new». Nada del SDK se puede repartir.
- Los certificados de Samsung valen un año y solo en las teles que nombran. La app ya instalada sigue funcionando cuando caducan.
- Con ellos, la tele necesita internet **al instalar**. Si no lo tiene, o si recién encendida aún no sabe la hora, dice «Invalid format of
  certificate».
- Samsung les pone la fecha unos segundos por delante: «not valid yet» se arregla esperando y enviando lo mismo, no volviendo a entrar.

## Lo que contesta al instalar

Dice que ha ido bien aunque no sea verdad: se lee el texto y después se mira si la app está. Y no siempre se despide: hay teles que dejan el
canal abierto o cortan la conexión nada más decirlo. Los textos reales están en `packages/samsung_tv/test/install_report_test.dart`. Los que más
engañan:

- `[118, -12]` son seis problemas distintos. Hay que leer lo que viene detrás.
- `[118, -22]`: la tele guarda el identificador de la app para quien la firmó antes. No lo arregla ni restablecer Smart Hub; con otro
  identificador entra.
- `Failed open device: Operation not permitted` antes del identificador de la tele **no es un error**: lo escriben las de 32 a 43 pulgadas de
  2025.

## Fuentes

- Samsung: [TV Device](https://developer.samsung.com/smarttv/develop/getting-started/using-sdk/tv-device.html),
  [arranque en frío](https://www.samsung.com/es/support/tv-audio-video/que-es-el-arranque-en-frio-y-como-realizarlo-en-tu-televisor/),
  manuales de 2022 a 2026 y [tizen-agent-skills](https://github.com/Samsung/tizen-agent-skills).
- Tizen: [`cert-svc`](https://git.tizen.org/cgit/platform/core/security/cert-svc.git/tree/src/vcore?h=tizen_6.5) y
  [`app-installers`](https://git.tizen.org/cgit/platform/core/appfw/app-installers.git/tree/src/common/certificate_validation.cc?h=tizen_6.5).
- Casos: los avisos de [Apps2Samsung](https://github.com/Apps2Samsung/Apps2Samsung/issues),
  [TizenBrew](https://github.com/reisxd/TizenBrew/issues),
  [install-jellyfin-tizen](https://github.com/Georift/install-jellyfin-tizen/issues) y
  [couch-tv](https://github.com/Seagey/couch-tv).
