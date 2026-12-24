import 'package:flutter/material.dart';

import '../guide.dart' show HomeKind;
import '../theme.dart';
import 'tv.dart';

// Las pantallas de la tele, dibujadas a partir de fotos de teles de 2022 a 2026 y de los manuales de Samsung. No son copias: solo lo
// justo para reconocerlas. Lo que la tele escribe en inglés en todos los idiomas va aquí en inglés; lo demás llega traducido.

const _night = Color(0xFF070B12);
const _panel = Color(0xFF16294D);
const _apps = [
  Color(0xFF12A0B5),
  Color(0xFFF4F4F5),
  Color(0xFF7C6CF6),
  Color(0xFF2E6BFF),
  Color(0xFF10A5FF),
  Color(0xFFE11D74),
  Color(0xFF1DB954),
];
const _shows = [Color(0xFF1B9A84), Color(0xFF3B1D8F), Color(0xFF0B1A6B), Color(0xFF2C8C97), Color(0xFF7A3B12)];

/// La pantalla de inicio, con las apps marcadas.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.kind,
    required this.apps,
    required this.forYou,
    required this.live,
    this.glow = 0,
    this.isLit = true,
  });

  final HomeKind kind;

  /// Cómo se llaman en la tele las apps y las otras dos palabras.
  final String apps;
  final String forYou;
  final String live;
  final double glow;
  final bool isLit;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xFF0C3D63), _night], begin: Alignment.topCenter, end: Alignment(0, 0.5)),
    ),
    child: switch (kind) {
      HomeKind.words => _words(),
      HomeKind.icons => _icons(),
      HomeKind.tile => _tile(),
    },
  );

  Widget _words() => Row(
    children: [
      const _SideBar(),
      Expanded(
        child: Column(
          children: [
            const SizedBox(height: 62),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFF5B6B86), width: 1.5),
                color: const Color(0x33000000),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _word(forYou),
                  _word(live),
                  Spotlight(
                    glow: glow,
                    isOn: isLit,
                    radius: 20,
                    child: _word(apps, isOn: isLit),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            const _Strip(colors: _shows, width: 96, height: 56),
            const SizedBox(height: 14),
            const _Strip(colors: _apps, width: 44, height: 44, radius: 16),
          ],
        ),
      ),
    ],
  );

  Widget _word(String text, {bool isOn = false}) => Container(
    height: 40,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: isOn ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: tvText(20, color: isOn ? Palette.navy : Colors.white)),
  );

  Widget _icons() => Column(
    children: [
      const SizedBox(height: 12),
      SizedBox(
        height: 74,
        width: double.infinity,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            const Positioned(
              left: 18,
              top: 11,
              child: Row(
                children: [
                  CircleAvatar(radius: 11, backgroundColor: Colors.white),
                  SizedBox(width: 10),
                  Icon(Icons.search, size: 22, color: Colors.white),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFF8FA3C4), width: 1.5),
                color: const Color(0x44000000),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final icon in const [Icons.home_outlined, Icons.live_tv, Icons.sports_esports_outlined])
                    SizedBox(width: 46, height: 38, child: Icon(icon, size: 24, color: Colors.white)),
                  Spotlight(
                    glow: glow,
                    isOn: isLit,
                    radius: 19,
                    child: Container(
                      width: 60,
                      height: 38,
                      decoration: BoxDecoration(color: isLit ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(19)),
                      child: Icon(Icons.apps_rounded, size: 27, color: isLit ? const Color(0xFF2563EB) : Colors.white),
                    ),
                  ),
                ],
              ),
            ),
            // Justo debajo del último icono.
            Positioned(
              top: 49,
              left: 264,
              width: 120,
              child: Text(apps, textAlign: TextAlign.center, style: tvText(18)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      const Padding(
        padding: EdgeInsets.only(left: 18),
        child: Column(
          children: [
            _Strip(colors: _shows, width: 112, height: 70),
            SizedBox(height: 16),
            _Strip(colors: _apps, width: 50, height: 50, radius: 18),
          ],
        ),
      ),
    ],
  );

  Widget _tile() => Row(
    children: [
      const _SideBar(),
      Expanded(
        child: Column(
          children: [
            const SizedBox(height: 44),
            Row(
              children: [
                Spotlight(
                  glow: glow,
                  isOn: isLit,
                  child: Container(
                    width: 84,
                    height: 66,
                    decoration: BoxDecoration(
                      color: isLit ? Colors.white : const Color(0xFF2B3A55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.workspaces_outline, size: 26, color: isLit ? Palette.navy : Colors.white),
                        Text('APPS', style: tvText(18, color: isLit ? Palette.navy : Colors.white)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(child: _Strip(colors: _apps, width: 84, height: 66)),
              ],
            ),
            const SizedBox(height: 24),
            const _Strip(colors: _shows, width: 112, height: 78),
          ],
        ),
      ),
    ],
  );
}

/// El final de la pantalla de apps, con sus ajustes marcados. Debajo está el círculo con una flecha que se ilumina al pasarse.
class AppsBottomScreen extends StatelessWidget {
  const AppsBottomScreen({super.key, required this.settings, required this.appSettings, this.glow = 0});

  /// El título de esa fila y el nombre de lo que hay que elegir, como salen en la tele.
  final String settings;
  final String appSettings;
  final double glow;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _night,
    child: Row(
      children: [
        const _SideBar(),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              const _Strip(colors: _shows, width: 112, height: 44),
              const SizedBox(height: 14),
              Text(settings, style: tvText(20)),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 158,
                    child: Column(
                      children: [
                        Spotlight(
                          glow: glow,
                          radius: 30,
                          child: const CircleAvatar(radius: 28, backgroundColor: Colors.white, child: _AppSettingsIcon()),
                        ),
                        const SizedBox(height: 8),
                        Text(appSettings, textAlign: TextAlign.center, style: tvText(19)),
                      ],
                    ),
                  ),
                  for (final icon in const [Icons.refresh, Icons.autorenew, Icons.info_outline])
                    Padding(
                      padding: const EdgeInsets.only(left: 22, top: 6),
                      child: CircleAvatar(
                        radius: 21,
                        backgroundColor: const Color(0xFF263041),
                        child: Icon(icon, size: 24, color: const Color(0xFFB8C1D3)),
                      ),
                    ),
                ],
              ),
              const Spacer(),
              const Center(
                child: CircleAvatar(
                  radius: 15,
                  backgroundColor: Color(0xFF3A465C),
                  child: Icon(Icons.arrow_upward_rounded, size: 20, color: Color(0xFFB8C1D3)),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Los ajustes de las apps: una fila de apps grandes, con un menú que cuelga de la primera. Es donde se escribe 1 2 3 4 5: con [typed]
/// se ve la tira de números y las cifras que ya se han escrito. También es donde se borran: con [delete] se marca en el menú.
class AppsSettingsScreen extends StatelessWidget {
  const AppsSettingsScreen({super.key, required this.title, this.typed, this.done = '', this.delete = '', this.glow = 0});

  final String title;
  final int? typed;

  /// El botón con el que se acaba de escribir.
  final String done;
  final String delete;
  final double glow;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _night,
    child: Stack(
      children: [
        Container(
          height: 40,
          color: _panel,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.centerLeft,
          child: Text(title, style: tvText(23)),
        ),
        const Positioned(left: 20, right: 0, top: 62, child: _Strip(colors: _apps, width: 88, height: 88, radius: 8)),
        if (typed case final typed?)
          Positioned(
            left: 14,
            right: 14,
            bottom: 14,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('12345'.substring(0, typed), style: tvText(30)),
                      _doneButton(isLit: typed == 5),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                // La tira se abre siempre con el 6 marcado.
                NumberRow(
                  lit: switch (typed) {
                    0 => 6,
                    5 => null,
                    _ => typed + 1,
                  },
                  glow: glow,
                ),
              ],
            ),
          )
        else
          Positioned(
            left: 12,
            top: 160,
            child: Container(
              width: delete.isEmpty ? 104 : 150,
              height: delete.isEmpty ? 84 : 98,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF1F4480), borderRadius: BorderRadius.circular(8)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [_line(70), if (delete.isEmpty) _line(46) else _deleteButton(), _line(38)],
              ),
            ),
          ),
      ],
    ),
  );

  static Widget _line(double width) => Container(width: width, height: 9, color: const Color(0xFFB8C1D3));

  Widget _deleteButton() => Spotlight(
    glow: glow,
    radius: 6,
    child: Container(
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
      child: Text(delete, style: tvText(20, color: Palette.navy)),
    ),
  );

  Widget _doneButton({required bool isLit}) => Spotlight(
    glow: glow,
    isOn: isLit,
    radius: 18,
    child: Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: isLit ? Colors.white : const Color(0xFF2C3350), borderRadius: BorderRadius.circular(18)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check, size: 20, color: isLit ? Palette.navy : Colors.white),
          const SizedBox(width: 5),
          Text(done, style: tvText(19, color: isLit ? Palette.navy : Colors.white)),
        ],
      ),
    ),
  );
}

/// La tira de números que saca el botón «123», con [lit] marcado.
class NumberRow extends StatelessWidget {
  const NumberRow({super.key, this.lit, this.glow = 0});

  final int? lit;
  final double glow;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xFF232B42),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFF6B7688), width: 1.5),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final digit in const [1, 2, 3, 4, 5, 6, 7, 8, 9, 0])
          Spotlight(
            glow: glow,
            isOn: digit == lit,
            radius: 20,
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: digit == lit ? Colors.white : Colors.transparent, shape: BoxShape.circle),
              child: Text('$digit', style: tvText(25, color: digit == lit ? Palette.navy : Colors.white)),
            ),
          ),
      ],
    ),
  );
}

/// Qué se marca en la ventana del modo desarrollador.
enum PopupPart { on, accept }

/// La ventana del modo desarrollador. No tiene título, y casi todo está en inglés en cualquier idioma. [address] es lo que hay en las
/// cuatro casillas.
class DeveloperPopup extends StatelessWidget {
  const DeveloperPopup({
    super.key,
    required this.title,
    required this.accept,
    required this.cancel,
    this.address = const ['0', '0', '0', '0'],
    this.isOn = false,
    this.lit = const {},
    this.litBox,
    this.wrong = const [false, false, false, false],
    this.glow = 0,
  });

  final String title;
  final String accept;
  final String cancel;
  final List<String> address;
  final bool isOn;
  final Set<PopupPart> lit;

  /// La casilla que toca, si es una sola.
  final int? litBox;

  /// Las casillas que están mal.
  final List<bool> wrong;
  final double glow;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: AppsSettingsScreen(title: title)),
      const Positioned.fill(child: ColoredBox(color: Color(0x99000000))),
      Center(
        child: Container(
          width: 436,
          height: 232,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF5B6478), width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(width: 208, child: Text('Developer mode: ${isOn ? 'On' : 'Off'}', style: tvText(20.5))),
                  Expanded(child: _button('On', isLit: lit.contains(PopupPart.on))),
                  const SizedBox(width: 6),
                  Expanded(child: _button('Off')),
                ],
              ),
              const SizedBox(height: 14),
              Text('Host PC IP :', style: tvText(20.5)),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.all(5),
                child: Row(
                  children: [
                    for (final (index, part) in address.indexed) ...[
                      if (index > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text('.', style: tvText(26)),
                        ),
                      Expanded(
                        child: Spotlight(
                          glow: glow,
                          isOn: index == litBox,
                          child: _box(part, isWrong: wrong[index], isChosen: index == litBox),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(width: 136, child: _button(accept, isLit: lit.contains(PopupPart.accept))),
                  const SizedBox(width: 10),
                  SizedBox(width: 136, child: _button(cancel)),
                ],
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _box(String text, {required bool isWrong, required bool isChosen}) => Container(
    height: 42,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: isWrong
          ? const Color(0xFFFFD98A)
          : isChosen
          ? Colors.white
          : const Color(0xFF12151F),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: const Color(0xFF5B6478), width: 1.5),
    ),
    child: Text(text, style: tvText(26, color: isWrong || isChosen ? Palette.navy : Colors.white)),
  );

  Widget _button(String text, {bool isLit = false}) => Spotlight(
    glow: glow,
    isOn: isLit,
    radius: 8,
    child: Container(
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isLit ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF5B6478), width: 1.5),
      ),
      child: Text(text, style: tvText(20, color: isLit ? Palette.navy : Colors.white)),
    ),
  );
}

/// El aviso que sale después, en inglés.
class InfoPopup extends StatelessWidget {
  const InfoPopup({super.key, required this.title, required this.information, required this.close, this.glow = 0});

  final String title;
  final String information;
  final String close;
  final double glow;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: AppsSettingsScreen(title: title)),
      const Positioned.fill(child: ColoredBox(color: Color(0x99000000))),
      Center(
        child: Container(
          width: 424,
          height: 208,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF5B6478), width: 2),
          ),
          child: Column(
            children: [
              Text(information, style: tvText(23)),
              const SizedBox(height: 10),
              Text(
                'Develop Mode is in On status.\nTo enable developer mode on a TV,\nturn it off and then restart it.',
                style: tvText(19, weight: FontWeight.w400),
              ),
              const Spacer(),
              Spotlight(
                glow: glow,
                radius: 8,
                child: Container(
                  width: 150,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                  child: Text(close, style: tvText(21, color: Palette.navy)),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// La pregunta de la tele la primera vez que se usa el móvil como mando: una tarjeta arriba a la derecha, con tres botones.
class AllowScreen extends StatelessWidget {
  const AllowScreen({super.key, required this.name, required this.allow, required this.deny, required this.close, this.glow = 0});

  /// El nombre con el que sale el móvil.
  final String name;
  final String allow;
  final String deny;
  final String close;
  final double glow;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xFF3E7CA6), Color(0xFF16405C)], begin: Alignment.topLeft, end: Alignment.bottomRight),
    ),
    child: Align(
      alignment: Alignment.topRight,
      child: Container(
        width: 268,
        margin: const EdgeInsets.all(14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xE60A0D14), borderRadius: BorderRadius.circular(14)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 21,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.widgets_outlined, size: 26, color: Palette.navy),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(name, style: tvText(20))),
              ],
            ),
            const SizedBox(height: 12),
            _button(allow, isLit: true),
            const SizedBox(height: 7),
            _button(deny),
            const SizedBox(height: 7),
            _button(close),
          ],
        ),
      ),
    ),
  );

  Widget _button(String text, {bool isLit = false}) => Spotlight(
    glow: glow,
    isOn: isLit,
    radius: 6,
    child: Container(
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: isLit ? Colors.white : const Color(0xFF1B2230), borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: tvText(22, color: isLit ? Palette.navy : Colors.white)),
    ),
  );
}

/// La app ya instalada, abierta en la tele.
class InstalledScreen extends StatelessWidget {
  const InstalledScreen({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xFF1B2140), Palette.navy], begin: Alignment.topCenter, end: Alignment.bottomCenter),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Image.asset('assets/images/logo.png', width: 190, height: 150, fit: BoxFit.cover),
        Text(name, style: tvText(32)),
      ],
    ),
  );
}

/// La página de las apps, con la nuestra marcada.
class FindAppScreen extends StatelessWidget {
  const FindAppScreen({super.key, required this.title, required this.name, this.glow = 0});

  final String title;
  final String name;
  final double glow;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _night,
    child: Row(
      children: [
        const _SideBar(),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 18),
              Text(title, style: tvText(24)),
              const SizedBox(height: 14),
              const _Strip(colors: _apps, width: 58, height: 58, radius: 18),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final color in _apps.take(2)) ...[
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(18)),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Column(
                    children: [
                      Spotlight(glow: glow, radius: 24, child: const AppIcon(size: 84)),
                      const SizedBox(height: 6),
                      Text(name, style: tvText(20)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// El icono de StreamPocketTV, como sale en la tele.
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.27),
      gradient: const LinearGradient(colors: [Color(0xFF1B2140), Palette.navy], begin: Alignment.topLeft, end: Alignment.bottomRight),
    ),
    child: Image.asset('assets/images/logo.png', fit: BoxFit.cover),
  );
}

/// La tele arrancando. Estas letras son la señal de que se ha reiniciado de verdad.
class StartingScreen extends StatelessWidget {
  const StartingScreen({super.key, this.opacity = 1});

  final double opacity;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Center(
      child: Opacity(
        opacity: opacity.clamp(0, 1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('Smart TV', style: tvText(48)),
            Text('Powered by TIZEN', style: tvText(24)),
            Text('Secured by Knox', style: tvText(19, weight: FontWeight.w400)),
          ],
        ),
      ),
    ),
  );
}

/// El dibujo de los ajustes de las apps: tres cuadritos y una rueda.
class _AppSettingsIcon extends StatelessWidget {
  const _AppSettingsIcon();

  static const _blue = Color(0xFF2563EB);

  @override
  Widget build(BuildContext context) {
    final square = Container(
      width: 14,
      height: 14,
      margin: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(color: _blue, borderRadius: BorderRadius.circular(4)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [square, square]),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            square,
            const Icon(Icons.settings, size: 17, color: _blue),
          ],
        ),
      ],
    );
  }
}

/// La barra de iconos de la izquierda.
class _SideBar extends StatelessWidget {
  const _SideBar();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 46,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 6; i++)
          Container(
            width: 15,
            height: 15,
            margin: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: i == 5 ? const Color(0xFF2FC3D6) : const Color(0xFFA9B4C6),
              borderRadius: BorderRadius.circular(5),
            ),
          ),
      ],
    ),
  );
}

/// Una fila de cuadros de colores que se sale por la derecha.
class _Strip extends StatelessWidget {
  const _Strip({required this.colors, required this.width, required this.height, this.radius = 10});

  final List<Color> colors;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ClipRect(
      child: OverflowBox(
        maxWidth: double.infinity,
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            for (final color in colors)
              Container(
                width: width,
                height: height,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
              ),
          ],
        ),
      ),
    ),
  );
}
