import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'copy.dart';
import 'phone.dart';
import 'theme.dart';
import 'widgets/buttons.dart';

/// La página de Samsung para entrar en la cuenta. Al cerrarse da un [SignInResult].
///
/// Tiene que ir dentro de la app: Samsung acaba enviando el acceso a este mismo móvil, y un navegador normal no lo deja. La app no
/// lee ni escribe nada en esa página, ni mete código en ella: solo recoge lo que Samsung envía al final.
class SamsungPage extends StatefulWidget {
  const SamsungPage({super.key, required this.copy, required this.phone});

  final Copy copy;
  final Phone phone;

  /// Borra la sesión de Samsung que ha quedado en la app. Con el certificado ya hecho, no sirve para nada más.
  static Future<void> forget() async {
    await WebViewCookieManager().clearCookies();
    final web = WebViewController();
    await web.clearLocalStorage();
    await web.clearCache();
  }

  @override
  State<SamsungPage> createState() => _SamsungPageState();
}

/// Qué ha ido mal.
enum _Problem { offline, down, busy, odd }

class _SamsungPageState extends State<SamsungPage> with WidgetsBindingObserver {
  /// Cómo se presenta un Android ante Samsung. De entrada, como un navegador normal: es la única manera con la que se sabe que otras
  /// herramientas llegan al final. Si se presenta como lo que es, Samsung esconde el botón de Google, que aquí no puede funcionar, y
  /// ofrece otra entrada a quien hizo su cuenta con él. Se cambia de una a otra si pulsan ese botón o si algo no va.
  static bool _isItself = false;

  static const _asBrowser = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  late final _web = _makeWeb();
  SamsungSignIn? _signIn;
  _Problem? _problem;
  bool _isLoading = true;

  /// Si Samsung ya ha contestado y se está recogiendo.
  bool _isReturning = false;
  bool _isExplaining = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_signIn?.stop());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Mientras se leía el código de un mensaje, el móvil puede haber cerrado el puerto.
    if (state == AppLifecycleState.resumed) unawaited(_listenAgain());
  }

  WebViewController _makeWeb() {
    final web = WebViewController();
    unawaited(web.setJavaScriptMode(JavaScriptMode.unrestricted));
    unawaited(
      web.setNavigationDelegate(
        NavigationDelegate(
          // En Android no se pone: el componente para cada paso y lo repite por su cuenta. En un iPhone hace falta: pregunta antes de
          // salir de la página de Samsung, y cuando avisa de que otra ha empezado ya es tarde para volver.
          onNavigationRequest: Platform.isIOS ? _allow : null,
          onPageStarted: _pageStarted,
          onPageFinished: (_) => _update(() => _isLoading = false),
          onWebResourceError: _failed,
          onHttpError: _answeredBadly,
        ),
      ),
    );
    if (web.platform case final AndroidWebViewController android) {
      final cookies = AndroidWebViewCookieManager(const PlatformWebViewCookieManagerCreationParams());
      unawaited(cookies.setAcceptThirdPartyCookies(android, true));
    }
    return web;
  }

  Future<void> _open() async {
    // Puede que esa wifi no tenga internet y el móvil sí.
    await widget.phone.useWifi(false);
    await _signIn?.stop();
    final SamsungSignIn signIn;
    try {
      signIn = _signIn = await SamsungSignIn.start(language: widget.copy.samsung);
    } on SocketException {
      // Otra app tiene ocupado el puerto.
      return _update(() => _problem = _Problem.busy);
    }
    // Han cerrado la página mientras se abría: el puerto no se puede quedar cogido.
    if (!mounted) return signIn.stop();
    unawaited(signIn.result.then(_finish));
    if (Platform.isAndroid) await _web.setUserAgent(_isItself ? null : _asBrowser);
    await _web.loadRequest(signIn.page);
  }

  Future<void> _listenAgain() async {
    try {
      await _signIn?.reopen();
    } on SocketException {
      _update(() => _problem = _Problem.busy);
    }
  }

  void _finish(SignInResult result) {
    if (!mounted) return;
    if (result is SignInUnreadable) return _update(() => _problem = _Problem.odd);
    Navigator.of(context).pop(result);
  }

  void _pageStarted(String address) {
    final uri = Uri.tryParse(address);
    if (uri == null) return;
    _update(() {
      _isLoading = true;
      _isReturning = SamsungSignIn.isReturn(uri);
    });
    // Se vuelve a la página de Samsung, para no perder lo que haya escrito.
    if (!Platform.isIOS && _goesElsewhere(uri)) unawaited(_web.goBack());
  }

  NavigationDecision _allow(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    return request.isMainFrame && uri != null && _goesElsewhere(uri) ? NavigationDecision.prevent : NavigationDecision.navigate;
  }

  /// Si [address] no es parte de la entrada, la abre donde toca y da verdadero: aquí no tiene que verse.
  bool _goesElsewhere(Uri address) {
    switch (SamsungSignIn.placeOf(address)) {
      case SamsungPlace.inside:
        return false;
      case SamsungPlace.google:
        unawaited(_enterWithGoogle());
      case SamsungPlace.outside:
        // Al buzón de Gmail se va pasando por la entrada de Google: mejor directo.
        unawaited(widget.phone.openPage(address.host == 'accounts.google.com' ? Uri.https('mail.google.com') : address));
    }
    return true;
  }

  void _failed(WebResourceError error) {
    // Un iPhone sin memoria cierra la página mientras se lee el código en otra app.
    if (error.errorType == WebResourceErrorType.webContentProcessTerminated) return unawaited(_web.reload());
    if (error.isForMainFrame != true) return;
    // En iPhone, estos dos son cargas que se han cambiado por otra, no fallos.
    if (Platform.isIOS && (error.errorCode == -999 || error.errorCode == 102)) return;
    final uri = Uri.tryParse(error.url ?? '');
    if (uri != null && SamsungSignIn.placeOf(uri) != SamsungPlace.inside) return;
    _update(() => _problem = uri != null && SamsungSignIn.isReturn(uri) ? _Problem.odd : _Problem.offline);
  }

  void _answeredBadly(HttpResponseError error) {
    // También avisa de imágenes y otros ficheros, que no importan: solo cuentan las páginas de Samsung. Un iPhone solo avisa de las
    // páginas, y no dice de cuál.
    final uri = error.request?.uri;
    final isPage = uri == null ? Platform.isIOS : uri.host == 'account.samsung.com' && !uri.path.contains('.');
    if (isPage && (error.response?.statusCode ?? 0) >= 500) _update(() => _problem = _Problem.down);
  }

  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  /// La entrada con Google no puede acabar dentro de una app. Se abre la otra que ofrece Samsung, que manda un código por correo.
  Future<void> _enterWithGoogle() async {
    if (_isExplaining) return;
    _isExplaining = _isItself = true;
    unawaited(_open());
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Palette.paper,
        title: Text(widget.copy.fixed('googleTitle')),
        content: SingleChildScrollView(child: Text(widget.copy.fixed('googleBody'), style: const TextStyle(fontSize: 21, height: 1.3))),
        actions: [MainButton(widget.copy.fixed('understood'), sizes: Sizes.forHeight(600), onPressed: () => Navigator.of(context).pop())],
      ),
    );
    _isExplaining = false;
  }

  void _tryAgain() {
    _isItself = !_isItself;
    setState(() {
      _problem = null;
      _isLoading = true;
      _isReturning = false;
    });
    unawaited(_open());
  }

  Future<void> _back() async {
    final navigator = Navigator.of(context);
    if (_problem == null && await _web.canGoBack()) {
      await _web.goBack();
    } else {
      navigator.pop(const SignInCancelled());
    }
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _bar(context),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // La página no se quita nunca: los avisos la tapan, y al volver sigue como estaba.
                    WebViewWidget.fromPlatformCreationParams(params: _widgetParams()),
                    if (problem != null)
                      _problemView(problem)
                    else if (_isReturning)
                      _note(widget.copy.fixed('samsungReturning'))
                    else if (_isLoading)
                      const Align(alignment: Alignment.topCenter, child: LinearProgressIndicator(minHeight: 5)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Dice de quién es la página: es la única que no ha hecho la app. Es baja, porque el teclado ya quita mucho sitio y puede tapar el
  /// botón de Samsung: mientras se escribe, dice cómo encontrarlo.
  Widget _bar(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.2,
    child: Container(
      color: Palette.actionPaper,
      padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: widget.copy.fixed('close'),
            iconSize: 32,
            constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
            icon: const Icon(Icons.close_rounded, color: Palette.action),
            onPressed: () => Navigator.of(context).pop(const SignInCancelled()),
          ),
          Expanded(
            child: Text(
              widget.copy.fixed(MediaQuery.viewInsetsOf(context).bottom > 0 ? 'samsungTyping' : 'samsungNote'),
              style: smallStyle.copyWith(height: 1.2, color: Palette.ink),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _note(String text) => ColoredBox(
    color: Palette.paper,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Semantics(
          liveRegion: true,
          child: Text(text, textAlign: TextAlign.center, style: Sizes.forHeight(800).titleStyle),
        ),
      ),
    ),
  );

  Widget _problemView(_Problem problem) => ColoredBox(
    color: Palette.paper,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Expanded(
            child: _note(
              widget.copy.fixed(switch (problem) {
                _Problem.offline => 'samsungOffline',
                _Problem.down => 'samsungDown',
                _Problem.busy => 'samsungBusy',
                _Problem.odd => 'samsungOdd',
              }),
            ),
          ),
          MainButton(widget.copy.fixed('tryAgain'), sizes: Sizes.forHeight(800), onPressed: _tryAgain),
        ],
      ),
    ),
  );

  PlatformWebViewWidgetCreationParams _widgetParams() {
    final params = PlatformWebViewWidgetCreationParams(controller: _web.platform);
    if (_web.platform is! AndroidWebViewController) return params;
    // Va mejor con el teclado, con las contraseñas guardadas y con los lectores de pantalla.
    return AndroidWebViewWidgetCreationParams.fromPlatformWebViewWidgetCreationParams(params, displayWithHybridComposition: true);
  }
}
