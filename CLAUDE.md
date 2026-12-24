Instalador de StreamPocketTV para teles Samsung: una app de móvil (Flutter; Android primero, iPhone después) que cualquiera pueda usar solo,
aunque sea mayor y no sepa de tecnología. Eso manda sobre todo lo demás.

Los otros proyectos, al lado de este:
- `../StreamPocketTV-tizen` hace la app de la tele. Su `npm run wgt` deja el paquete que se mete aquí con `dart run tool/bring_app.dart`.
- Esa app es de código cerrado y este repositorio es público: el `.wgt` no entra nunca en git. Sí se adjunta, ya firmado, a cada publicación de
  GitHub: cómo, en README.md, «Publicar una versión».

Cómo tiene que ser la app:
- Una sola cosa por pantalla. Un botón principal, siempre abajo. Nunca más de dos preguntas seguidas.
- El móvil hace todo lo que pueda hacer él. A la persona se le pregunta solo lo que el móvil no puede ver.
- Un «no» nunca deja sin salida: la app pasa sola a la siguiente manera de hacerlo.
- Nada es culpa de quien la usa. Ni «error», ni «incorrecto», ni palabras técnicas: ni IP, ni puerto, ni certificado.
- Las palabras son siempre las mismas: la tele, el móvil, el mando, el aro; en la tele se «pulsa» y se «elige», en el móvil se «toca».
- Lo que manda es lo que dice la tele, no lo que recuerda la app. Cualquier paso se puede repetir.
- Un cambio en un texto se hace en los ocho idiomas de `assets/texts`. Un test comprueba que no falte ninguno. Lo que pone en la tele no se escribe
  en ellos: está en `tv.json`, y sale en el idioma de la tele.
- Lo que hace el móvil solo en la tele, la persona lo ve y puede decir que no ha salido bien. «Aceptar» no se pulsa hasta que lo confirma.

Cómo se trabaja:
- `packages/samsung_tv` es el motor, sin Flutter. `lib/src/guide.dart` decide la pantalla. Lo demás solo pinta.
- Todo se prueba contra la tele de mentira (`packages/samsung_tv/lib/fake_tv.dart`), que imita lo que se sabe de las de verdad. Si una tele real hace
  otra cosa, primero se cambia la de mentira, luego se ve fallar un test y después se arregla la app.
- Lo que no se pueda comprobar sin una tele se apunta en `docs/por-verificar.md`. Lo aprendido, en `docs/teles-samsung.md`.
- Después de tocar una pantalla, dibujarlas todas y mirarlas: `flutter test tool/screens_test.dart --dart-define=OUT=carpeta`, también con
  `SIZE=360x640` y con `SCALE=2.0`.
- Sin dependencias nuevas si se resuelve con poco código.
- Cada función exportada lleva un comentario breve. Un arreglo lleva su test.

Trampas ya encontradas:
- `Socket.address` da la dirección de la tele, no la del móvil. La del móvil se le pregunta al sistema (`Phone.addressFor`).
- No pedir `ACCESS_LOCAL_NETWORK` mientras `targetSdk` sea 36: pedirlo quita el permiso automático y la app no vería ninguna tele.
- Ante Samsung, la app se presenta primero como Chrome (`samsung_page.dart`). Cambiarlo solo si se ve terminar una entrada de verdad de otra manera.
- En Android, no poner `onNavigationRequest` en la página de Samsung: el componente para cada paso y lo repite por su cuenta. En iPhone sí hace falta.
- La página de Samsung solo admite volver a `http://localhost:4794/signin/callback`, letra por letra.
- El certificado de autor de casa tiene que acabar antes de 2027, y la clave de firma no se puede cambiar nunca.
- Un móvil solo acepta una versión nueva de la app de la tele si la firmó la misma clave que la que lleva dentro, y con el mismo formato
  (`authorOf`): cambiar cómo se escribe la firma dejaría sin actualizaciones a los instaladores que ya hay.
- Una guía que falla a la primera se nota; la que falla a la segunda deja a la gente dando vueltas. Cada «no» tiene que llevar a otro sitio.
- Con la pantalla apagada, Android corta las conexiones a los pocos segundos: por eso no se deja apagar.
- `flutter test` tarda: los tests de la guía van en varios ficheros para que se pasen a la vez.

Licencias: solo se puede tomar código MIT, BSD o Apache. Apps2Samsung es MIT hasta la 3.2.1 incluida; las siguientes son GPL y no se abren ni
se copian. Del SDK de Tizen no se reparte nada: con él se firma en el PC, y ya está.

Claves, fuera del repositorio y sin enseñarlas nunca. Perder cualquiera impide actualizar para siempre:
- La de Android, que dice `android/key.properties` (tampoco se sube). Sin ella, el APK sale firmado con la de depuración y no se puede repartir.
- La de autor de la app de la tele, en la carpeta `tizen` que hay junto a la de Android.

Privacidad: ni direcciones, ni nombres, ni cuentas, ni identificadores de teles en el código, los documentos, los tests o los commits. Los
registros no llevan el acceso de Samsung ni el identificador de la tele.
