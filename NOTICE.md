# Material de terceros

El código de este proyecto es libre, con [licencia MIT](LICENSE). Aquí se dice qué hay dentro que no ha hecho cer0Labs.

## StreamPocketTV para la tele no es parte de este proyecto

El instalador lleva dentro la app de la tele (`assets/tv/StreamPocketTV.wgt`). Esa app es gratuita pero su código es cerrado: la
licencia MIT de aquí no la cubre. Por eso el fichero no está en el repositorio, y quien compile el instalador por su cuenta tiene
que poner el suyo.

El nombre StreamPocketTV, su logotipo y los iconos (`assets/images`, `docs/icono.png` y los de Android y iPhone) tampoco van con la
licencia MIT: quien publique otra versión tiene que poner los suyos.

## Código del que parte

- **Apps2Samsung 3.2.1**, de Patrick Stel (<https://github.com/Apps2Samsung/Apps2Samsung>). Licencia MIT, Copyright (c) 2025
  Patrick Stel. De ahí sale cómo pedir los certificados a Samsung, cómo entender lo que contesta la tele y los ejemplos de
  contestaciones que hay en los tests. Esa versión es la última con licencia MIT: de las siguientes, que son GPL, no hay nada.
- **tizen-sdb 1.1.9**, del mismo autor (<https://github.com/PatrickSt1991/tizen-sdb>). Licencia MIT. De ahí salen el protocolo
  para hablar con la tele y la forma de firmar un paquete.

Este proyecto no está hecho ni avalado por sus autores. Los dos están reescritos en Dart; el texto de su licencia es el de
[LICENSE](LICENSE).

## Certificados de Samsung

En `packages/samsung_tv/lib/src/authorities.dart` van, sin cambiar, los dos certificados públicos con los que Samsung emite los de
cada programador: «Samsung VD Author CA» y «VD DEVELOPER Public CA Class». Los publica Samsung en
<https://github.com/Samsung/tizen-agent-skills>, con [licencia Apache 2.0](assets/licenses/apache-2.0.txt):

> Samsung TV developer CA certificates. Public CA certificates (no private keys) as distributed with the Samsung TV SDK extension,
> used by the certificate manager to build TV signing profiles. Copyright Samsung Electronics Co., Ltd.

Del SDK de Tizen no va ninguna clave ni herramienta, ni en el repositorio ni en la app, porque su licencia no deja repartirlo. La app de la
tele se firma en el PC de quien la hace para las teles de 2022, y lleva dentro los certificados públicos que forman parte de esa firma. Para las
demás teles firma el móvil, con el certificado que Samsung le da a su dueño.

## Bibliotecas

| Biblioteca | Licencia | De quién |
| --- | --- | --- |
| [Flutter](https://flutter.dev) y `webview_flutter` | BSD de 3 cláusulas | The Flutter Authors |
| [pointycastle](https://pub.dev/packages/pointycastle) | MIT | The Legion of the Bouncy Castle |
| [AndroidX](https://developer.android.com/jetpack/androidx) | Apache 2.0 | The Android Open Source Project |
| [Kotlin](https://kotlinlang.org) y `kotlinx.coroutines` | Apache 2.0 | JetBrains |
| [ReLinker](https://github.com/KeepSafe/ReLinker) | Apache 2.0 | KeepSafe Software |
| [Material Icons](https://github.com/google/material-design-icons) | CC BY 4.0 | Google |

Sus textos completos están en la app, en Ayuda → Sobre esta aplicación.

## Marcas

Samsung es una marca de Samsung Electronics Co., Ltd. Tizen es una marca registrada de The Linux Foundation. Este proyecto no tiene
relación con ninguna de las dos. Los dibujos del mando y de las pantallas de la tele son propios, y solo sirven para explicar los pasos.
