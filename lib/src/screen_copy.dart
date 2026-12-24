import 'dart:math';

import 'copy.dart';
import 'guide.dart';
import 'screens.dart';

/// Lo que dice la pantalla en la que está [guide], con sus huecos rellenos: el nombre de la tele, el número que toca…
ScreenCopy copyFor(Guide guide, Copy copy) {
  final parts = guide.addressParts;
  final part = parts[guide.box];
  return copy.of(
    guide.screen,
    variant: switch (guide.screen) {
      Screen.found => guide.willAskAccount(guide.tvs.first) ? 'account' : '',
      Screen.newVersion => guide.knownName.isEmpty ? '' : 'several',
      Screen.allowAgain => guide.tvs.length > 1 ? 'several' : '',
      Screen.chooseApps => guide.home.name,
      Screen.compare => guide.isFilledByPhone ? 'phone' : 'hand',
      Screen.boxWithPhone || Screen.boxByHand => guide.box == 0 ? 'first' : 'next',
      _ => '',
    },
    values: {
      'app': 'StreamPocketTV',
      'name': guide.screen == Screen.newVersion ? guide.knownName : tvName(guide, copy),
      'percent': '${(guide.progress * 100).floor()}',
      'part': part,
      'previous': parts[max(0, guide.box - 1)],
      'partSpoken': _spoken(part),
      'addressSpoken': parts.map(_spoken).join('. '),
      'ordinal': copy.fixed('ordinal${guide.box + 1}'),
      'target': guide.deletesOwn ? 'StreamPocketTV' : copy.fixed('anyApp'),
      'permission': copy.fixed(guide.phone.isIPhone ? 'permissionIphone' : 'permissionAndroid'),
      'tvAllow': copy.tv('allow'),
      'tvApps': copy.tv('apps'),
      'tvAppSettings': copy.tv('appSettings'),
      'tvDone': copy.tv('done'),
      'tvAccept': copy.tv('accept'),
      'tvClose': copy.tv('close'),
      'tvDelete': copy.tv('delete'),
    },
  );
}

/// El nombre que le ha puesto su dueño a la tele, o «Tele Samsung» si no tiene.
String tvName(Guide guide, Copy copy) {
  final name = guide.tvs.firstOrNull?.name ?? guide.tv?.name ?? '';
  return name.isEmpty ? copy.fixed('unknownTv') : name;
}

/// Un número dicho cifra a cifra: 192 se lee «1, 9, 2».
String _spoken(String number) => number.split('').join(', ');
