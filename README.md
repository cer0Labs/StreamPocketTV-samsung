# StreamPocketTV para teles Samsung

Una app de móvil que pone StreamPocketTV en una tele Samsung de 2022 o más nueva, paso a paso y sin saber de tecnología. Es gratis y de
código abierto.

*A phone app that installs StreamPocketTV on a Samsung TV (2022 or newer), one step at a time, for people with no technical knowledge.
[English summary below](#in-english).*

![Cuatro pasos de la app](docs/pantallas.png)

## Cómo es

La persona enciende la tele, coge el mando y toca «Empezar». El móvil encuentra la tele, le pide permiso para hacer de mando y a partir de ahí
**lo hace casi todo él**: abre los ajustes, escribe el código, rellena la ventana y comprueba que está bien. A la persona solo se le
pregunta lo que el móvil no puede ver: «¿ha salido esta ventana en la tele?».

- Una sola cosa por pantalla, con un dibujo de lo que se verá en la tele y del botón que hay que pulsar.
- Letra y botones enormes, y un botón que lee cada pantalla en voz alta.
- Si algo sale mal, dice qué hacer. Nunca es culpa de quien lo usa, y ningún «no» deja sin salida.
- Al volver otro día avisa si hay una versión nueva, y la pone con un toque.
- En español, inglés, francés, alemán, italiano, portugués, ruso y chino. Los botones de la tele los nombra en el idioma de la tele.

Las teles de 2023 en adelante piden además entrar con una cuenta de Samsung. Es gratis, y se hace dentro de la app, en la página de Samsung.

## Estado

Funciona de principio a fin contra una **tele Samsung de mentira** que imita a las de verdad. **Aún no se ha probado en una tele real**: lo que
hay que mirar primero está en [docs/por-verificar.md](docs/por-verificar.md).

La versión de Android está completa. La de iPhone usa el mismo código y compila, pero aún no se ha probado en ninguno.

## Privacidad

No hay servidores propios, ni anuncios, ni estadísticas, y quien la hace no recibe ningún dato. Busca la tele entre los aparatos de la casa, y habla
con Samsung si hace falta su certificado y con GitHub para saber si hay una versión nueva. La contraseña de Samsung se escribe en la página de
Samsung, y la app no la ve. Todo lo que envía y lo que guarda está en [PRIVACY.md](PRIVACY.md).

## Compilarla

Hace falta Flutter 3.38.7.

```
flutter pub get
dart run tool/bring_app.dart        # mete dentro la app de la tele
flutter build apk --release --target-platform android-arm,android-arm64
```

La app de la tele (`StreamPocketTV.wgt`) es de código cerrado y no está aquí. Sin ella, el instalador compila y se pueden pasar todas las pruebas,
pero no tiene nada que instalar.

Hay dos claves que no se suben nunca:

- La de Android, que dice `android/key.properties`. Sin ella, el APK va firmado con la de depuración: vale para probar, no para repartirlo.
- La de autor de la app de la tele. `tool/bring_app.dart` la usa para firmarla para las teles de 2022. Cómo se hace, en
  [docs/teles-samsung.md](docs/teles-samsung.md#firmar).

### Publicar una versión

En **cada** publicación de GitHub, aunque solo cambie el instalador, van dos ficheros:

1. El APK.
2. `assets/tv/StreamPocketTV.wgt`, **ya firmado** por `tool/bring_app.dart`, con el nombre `StreamPocketTV-<versión>.wgt`: es lo que se descargan los
   móviles que ya tienen el instalador. Solo lo aceptan si lo firmó la misma clave que el que llevan dentro.

Tiene que ser una publicación normal: las marcadas como «pre-release» no las ven.

### Probarla sin tele

```
cd packages/samsung_tv
dart run bin/fake_tv.dart --tizen 6.5 --phone 10.0.2.15
```

Enciende una tele de mentira que un emulador de Android encuentra solo. Se maneja desde <http://localhost:8099>. Con `--tizen 7.0` o más, la app
pide una cuenta de Samsung de verdad.

Los tests recorren la guía entera contra ella, también cuando algo falla: `flutter test`, y `dart test` en `packages/samsung_tv`. En un Mac hay que
darle antes sus direcciones, y repetirlo cada vez que se reinicie: `sudo ifconfig lo0 alias 127.0.0.2 up`, y lo mismo con 127.0.0.5 y 127.0.0.9.

### Cómo está hecha

| Dónde | Qué |
| --- | --- |
| `packages/samsung_tv` | El motor, en Dart puro: buscar teles, el mando, los certificados, firmar e instalar. Y la tele de mentira |
| `lib/src/guide.dart` | La guía: qué pantalla toca en cada momento. No sabe cómo se pintan |
| `lib/src/drawings` | Los dibujos de la tele y del mando |
| `assets/texts` | Los textos, un fichero por idioma, y `tv.json`, con lo que pone en la tele en cada uno |
| `tool/screens_test.dart` | Dibuja todas las pantallas en una hoja, para revisarlas |

## Licencia

[MIT](LICENSE). Parte del código de [Apps2Samsung](https://github.com/Apps2Samsung/Apps2Samsung) 3.2.1 y de
[tizen-sdb](https://github.com/PatrickSt1991/tizen-sdb) 1.1.9, de Patrick Stel, también MIT. Lo que no es nuestro está en
[NOTICE.md](NOTICE.md). La app de la tele, el nombre StreamPocketTV y su logotipo no van incluidos en esta licencia.

Samsung es una marca de Samsung Electronics Co., Ltd. Tizen es una marca registrada de The Linux Foundation. Este proyecto no tiene relación con
ninguna de las dos.

## In English

StreamPocketTV is not in Samsung's store yet, so it has to be sideloaded: Developer Mode, the phone's address typed on the TV, a real
reboot and, on 2023 and newer sets, a certificate from a Samsung account. This app does nearly all of it. The phone acts as the TV's
network remote, opens the right menu, types the code and the address, and asks the person only what it cannot see. Every step has a drawing of the
TV and of the remote, very large text and a read-aloud button, and every "no" leads to another way.

The engine (`packages/samsung_tv`) is plain Dart and has no Flutter in it. It finds TVs, drives the remote channel, gets Samsung's
certificates, signs `.wgt` packages and speaks the `sdbd` protocol. It also contains a fake Samsung TV that checks signatures by the same rules as
Tizen's open source code, so the whole guide runs in tests without a TV. **It has not been tried on a real TV yet.** The iPhone version
compiles, but has not run on any iPhone.

MIT licensed, except the StreamPocketTV name and logo. The TV app itself is closed source and is not in this repository. What the app sends and
stores is described in [PRIVACY.md](PRIVACY.md#privacy).
