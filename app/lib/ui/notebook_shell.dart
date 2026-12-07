import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/paper.dart';

/// The index tabs of the notebook, top to bottom.
enum NotebookTab { search, friends, recipes, favorites, newRecipe, me, about }

/// What you see of the notebook: its front cover (when the app opens), the
/// open notebook, or its back cover ("What is this?").
enum NotebookFace { front, open, back }

/// Windows at least this wide show the notebook open on a two-page spread;
/// narrower ones show one page.
const double notebookWideBreakpoint = 900;

/// The open notebook lying on the table, around every signed-in page.
///
/// Wide: a two-page spread with the spine in the middle and a few pages
/// showing underneath; coloured index tabs stick out of the right edge, the
/// open one page-coloured and joined to the page. Phone: one page, the tabs
/// as narrow strips down its right edge. The logo (home) and, inside the
/// notebook, a back arrow sit in the left page's margin.
class NotebookShell extends StatefulWidget {
  const NotebookShell({super.key, required this.child});

  final Widget child;

  /// The tab a location belongs to; null for pages inside the notebook
  /// (a recipe, someone's profile).
  static NotebookTab? tabFor(String path, String? myId) {
    if (path == '/recipes') return NotebookTab.recipes;
    if (path == '/friends') return NotebookTab.friends;
    if (path == '/search') return NotebookTab.search;
    if (path == '/favorites') return NotebookTab.favorites;
    if (path == '/new') return NotebookTab.newRecipe;
    if (path == '/me' || (myId != null && path == '/user/$myId')) return NotebookTab.me;
    if (path == '/about') return NotebookTab.about;
    return null;
  }

  static NotebookFace faceFor(String path) => switch (path) {
        '/' || '' => NotebookFace.front,
        '/about' => NotebookFace.back,
        _ => NotebookFace.open,
      };

  @override
  State<NotebookShell> createState() => _NotebookShellState();
}

class _NotebookShellState extends State<NotebookShell> {
  GoRouter? _router;

  /// Inside a recipe, the tab you came from stays open.
  NotebookTab _tab = NotebookTab.recipes;
  NotebookFace _face = NotebookFace.front;
  bool _canPop = false;

  @override
  void initState() {
    super.initState();
    if (myProfile.value == null) reloadMyProfile();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (router != _router) {
      _router?.routerDelegate.removeListener(_onRoute);
      _router = router;
      _router?.routerDelegate.addListener(_onRoute);
      _onRoute(first: true);
    }
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_onRoute);
    super.dispose();
  }

  /// [first]: while building for the first time, so the notebook starts
  /// as it should (a link to a recipe never shows the cover).
  void _onRoute({bool first = false}) {
    final router = _router;
    if (router == null) return;
    final path = router.routerDelegate.currentConfiguration.uri.path;
    final tab = NotebookShell.tabFor(path, _myIdOrNull()) ?? _tab;
    final face = NotebookShell.faceFor(path);
    if (first) {
      _tab = tab;
      _face = face;
    }
    // Called during a navigation, maybe while building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final canPop = router.canPop();
      if (tab != _tab || face != _face || canPop != _canPop) {
        setState(() {
          _tab = tab;
          _face = face;
          _canPop = canPop;
        });
      }
    });
  }

  static String? _myIdOrNull() {
    try {
      return Repository.instance.myId;
    } catch (_) {
      return null;
    }
  }

  void _open(NotebookTab tab) {
    final router = GoRouter.of(context);
    switch (tab) {
      case NotebookTab.recipes:
        router.go('/recipes');
      case NotebookTab.friends:
        router.go('/friends');
      case NotebookTab.search:
        router.go('/search');
      case NotebookTab.favorites:
        router.go('/favorites');
      case NotebookTab.newRecipe:
        if (router.routerDelegate.currentConfiguration.uri.path != '/new') router.push('/new');
      case NotebookTab.me:
        router.go('/me');
      case NotebookTab.about:
        router.go('/about');
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final still = MediaQuery.disableAnimationsOf(context);
    const opening = Duration(milliseconds: 420);
    const curve = Curves.easeInOutCubic;
    return Scaffold(
      backgroundColor: n.table,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= notebookWideBreakpoint;
          final layout = NotebookLayout(wide: wide, child: const SizedBox());
          final open = _face == NotebookFace.open;
          // The table shows around the notebook; the tabs stick out on the right.
          final spread = wide
              ? Rect.fromLTRB(24, 20, box.maxWidth - 24 - _IndexTab.out, box.maxHeight - 26)
              : Rect.fromLTRB(4, 6, box.maxWidth - _Strip.out - 4, box.maxHeight - 10);
          // Shut, on a wide screen, the notebook is one page wide, in the middle.
          final shutWidth = math.min(spread.width / 2, spread.height * 0.78);
          final book = open || !wide
              ? spread
              : Rect.fromLTWH((box.maxWidth - shutWidth - _IndexTab.out) / 2, spread.top, shutWidth, spread.height);
          final duration = still ? Duration.zero : opening;

          final Widget face = switch (_face) {
            // Laid out at its full size while it opens, so the pages never
            // squeeze: it slides into place with its right edge.
            NotebookFace.open => OverflowBox(
                key: const ValueKey('book'),
                alignment: Alignment.centerRight,
                minWidth: spread.width,
                maxWidth: spread.width,
                minHeight: spread.height,
                maxHeight: spread.height,
                child: _Book(wide: wide, child: NotebookLayout(wide: wide, child: widget.child)),
              ),
            NotebookFace.front => const _Cover(key: ValueKey('front')),
            NotebookFace.back => _Cover(key: const ValueKey('back'), back: true, child: widget.child),
          };

          return Stack(
            children: [
              AnimatedPositioned.fromRect(
                rect: book,
                duration: duration,
                curve: curve,
                // No cross-fade: the open book and the back cover both hold
                // the page, which can only be in one place.
                child: face,
              ),
              if (open)
                Positioned(
                  left: book.left,
                  top: book.top,
                  width: layout.marginX < 48 ? 48 : layout.marginX,
                  child: _MarginMarks(canPop: _canPop),
                ),
              AnimatedPositioned(
                duration: duration,
                curve: curve,
                left: book.right - _IndexTab.under,
                top: book.top + (wide ? 22 : 10),
                bottom: wide ? 26 : 4,
                width: (wide ? _IndexTab.out : _Strip.out) + _IndexTab.under,
                child: _Tabs(
                  wide: wide,
                  active: switch (_face) {
                    NotebookFace.front => null,
                    NotebookFace.back => NotebookTab.about,
                    NotebookFace.open => _tab,
                  },
                  onOpen: _open,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

// ------------------------------------------------------------- the book

/// The notebook's paper: the pages underneath peeking out at the edges, the
/// open page(s), and on a spread the shadow of the spine. The child is
/// clipped to the paper.
class _Book extends StatelessWidget {
  const _Book({required this.wide, required this.child});

  final bool wide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return PaperSheet(
      child: CustomPaint(foregroundPainter: _SpinePainter(n, wide: wide), child: child),
    );
  }
}

class _SpinePainter extends CustomPainter {
  const _SpinePainter(this.n, {required this.wide});

  final Notebook n;
  final bool wide;

  @override
  void paint(Canvas canvas, Size size) {
    final dark = n.shadow.withValues(alpha: n.isNight ? 0.45 : 0.22);
    final clear = n.shadow.withValues(alpha: 0);
    if (!wide) {
      // One page: the binding is just off its left edge.
      final r = Rect.fromLTWH(0, 0, 14, size.height);
      canvas.drawRect(r, Paint()..shader = LinearGradient(colors: [dark, clear]).createShader(r));
      return;
    }
    final x = size.width / 2;
    final left = Rect.fromLTRB(x - 26, 0, x, size.height);
    final right = Rect.fromLTRB(x, 0, x + 26, size.height);
    canvas.drawRect(left, Paint()..shader = LinearGradient(colors: [clear, dark]).createShader(left));
    canvas.drawRect(right, Paint()..shader = LinearGradient(colors: [dark, clear]).createShader(right));
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = n.shadow.withValues(alpha: n.isNight ? 0.6 : 0.25)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_SpinePainter old) => old.n != n || old.wide != wide;
}

/// In the left page's margin: the logo (closes the notebook) and, inside the
/// notebook, a back arrow.
class _MarginMarks extends StatelessWidget {
  const _MarginMarks({required this.canPop});

  final bool canPop;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    return FocusTraversalGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Tooltip(
            message: l.closeNotebook,
            excludeFromSemantics: true,
            child: Semantics(
              button: true,
              label: l.closeNotebook,
              child: InkWell(
                onTap: () => context.go('/'),
                borderRadius: const BorderRadius.all(Radius.circular(6)),
                child: SizedBox.square(
                  dimension: 44,
                  child: Center(child: AppLogo(size: 30, color: n.pencil)),
                ),
              ),
            ),
          ),
          if (canPop)
            IconButton(
              tooltip: l.back,
              onPressed: () => context.pop(),
              icon: Icon(Icons.arrow_back, size: 20, color: n.ink),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- the covers

/// The shut notebook: a cloth cover with a darker spine, the pages' edges
/// showing underneath and an elastic band. The front has a pasted label with
/// the logo and the name; the back ([back]) has a ruled sheet pasted on it,
/// where [child] is written.
class _Cover extends StatelessWidget {
  const _Cover({super.key, this.back = false, this.child});

  final bool back;
  final Widget? child;

  /// Width of the spine, on the left.
  static const double spine = 26;

  /// The elastic band: its distance from the right edge, and its width.
  static const double bandRight = 30;
  static const double bandWidth = 10;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _ClothPainter(n, band: !back),
        child: back ? _backSheet(context) : _front(context),
      ),
    );
  }

  Widget _front(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    return LayoutBuilder(builder: (context, box) {
      final room = box.maxWidth - spine - bandRight - bandWidth;
      final labelWidth = math.min(340.0, room - 40);
      return Padding(
        padding: const EdgeInsets.only(left: spine, right: bandRight + bandWidth),
        child: Column(
          children: [
            SizedBox(height: box.maxHeight * 0.16),
            _Label(width: labelWidth),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 36),
              child: Text(
                l.coverHint,
                textAlign: TextAlign.center,
                style: n.body.copyWith(color: n.onCover.withValues(alpha: 0.85), height: 1.4),
              ),
            ),
          ],
        ),
      );
    });
  }

  /// A ruled sheet pasted on the back cover.
  Widget _backSheet(BuildContext context) {
    final n = context.notebook;
    return Padding(
      padding: const EdgeInsets.fromLTRB(spine + 18, 22, 18, 22),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: n.paper,
          borderRadius: const BorderRadius.all(Radius.circular(3)),
          boxShadow: [
            BoxShadow(color: n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.25), blurRadius: 3, offset: const Offset(0, 1.5)),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(3)),
          child: NotebookLayout(wide: false, child: child ?? const SizedBox()),
        ),
      ),
    );
  }
}

/// The label on the front cover, like the one on a school exercise book:
/// paper with a double border, the drawing, the name in handwriting, a line.
class _Label extends StatelessWidget {
  const _Label({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final title = n.title(width < 260 ? 28 : 34, lines: 2).copyWith(height: 1.25);
    return Container(
      width: width,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: n.paper,
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        boxShadow: [
          BoxShadow(color: n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.3), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
        decoration: BoxDecoration(
          border: Border.all(color: n.ink.withValues(alpha: 0.55), width: 1.2),
          borderRadius: const BorderRadius.all(Radius.circular(6)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLogo(size: 64, color: n.ink),
            const SizedBox(height: 10),
            Semantics(
              header: true,
              child: Text(l.appTitle, textAlign: TextAlign.center, style: title),
            ),
            const SizedBox(height: 10),
            // A peach line, like the margin of the pages inside.
            FractionallySizedBox(
              widthFactor: 0.7,
              child: Container(height: 2, color: n.margin),
            ),
            const SizedBox(height: 10),
            Text(l.coverSubtitle, textAlign: TextAlign.center, style: n.small.copyWith(height: 1.4)),
          ],
        ),
      ),
    );
  }
}

/// The cover's cloth: pages underneath at the edges, the cloth with a fine
/// weave, the spine and its groove, and (front) the elastic band.
class _ClothPainter extends CustomPainter {
  const _ClothPainter(this.n, {required this.band});

  final Notebook n;
  final bool band;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = BorderRadius.horizontal(left: Radius.circular(4), right: Radius.circular(12));
    final shape = radius.toRRect(Offset.zero & size);

    // A soft shadow on the table, and the pages' edges peeking out below.
    canvas.drawRRect(
      shape.shift(const Offset(0, 7)).inflate(2),
      Paint()
        ..color = n.shadow.withValues(alpha: n.isNight ? 0.45 : 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    final pages = radius.toRRect(Rect.fromLTRB(_Cover.spine, 4, size.width - 3, size.height + 4));
    canvas.drawRRect(pages, Paint()..color = n.sheets.last);
    for (var i = 1; i <= 2; i++) {
      final y = size.height + i * 1.4;
      canvas.drawLine(
        Offset(_Cover.spine + 4, y),
        Offset(size.width - 10, y),
        Paint()
          ..color = n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.18)
          ..strokeWidth = 0.8,
      );
    }

    // The cloth, with a fine diagonal weave.
    canvas.drawRRect(shape, Paint()..color = n.cover);
    canvas.save();
    canvas.clipRRect(shape);
    final weave = Paint()
      ..color = n.onCover.withValues(alpha: n.isNight ? 0.025 : 0.035)
      ..strokeWidth = 1;
    for (var d = -size.height; d < size.width; d += 4) {
      canvas.drawLine(Offset(d, size.height), Offset(d + size.height, 0), weave);
    }

    // The spine: darker cloth, a light edge and the groove where it bends.
    canvas.drawRect(Rect.fromLTWH(0, 0, _Cover.spine, size.height), Paint()..color = n.spine);
    canvas.drawLine(
      const Offset(_Cover.spine, 0),
      Offset(_Cover.spine, size.height),
      Paint()
        ..color = n.onCover.withValues(alpha: 0.12)
        ..strokeWidth = 1,
    );
    final groove = Rect.fromLTWH(_Cover.spine + 4, 0, 6, size.height);
    canvas.drawRect(
      groove,
      Paint()
        ..shader = LinearGradient(colors: [
          n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.3),
          n.shadow.withValues(alpha: 0),
        ]).createShader(groove),
    );

    // The elastic band, with its shadow on the cloth.
    if (band) {
      final x = size.width - _Cover.bandRight - _Cover.bandWidth;
      final shadow = Rect.fromLTWH(x - 5, 0, 5, size.height);
      canvas.drawRect(
        shadow,
        Paint()
          ..shader = LinearGradient(colors: [
            n.shadow.withValues(alpha: 0),
            n.shadow.withValues(alpha: n.isNight ? 0.45 : 0.3),
          ]).createShader(shadow),
      );
      canvas.drawRect(Rect.fromLTWH(x, 0, _Cover.bandWidth, size.height), Paint()..color = n.band);
      final edge = Paint()
        ..color = n.shadow.withValues(alpha: 0.25)
        ..strokeWidth = 1;
      canvas.drawLine(Offset(x + 0.5, 0), Offset(x + 0.5, size.height), edge);
      canvas.drawLine(Offset(x + _Cover.bandWidth - 0.5, 0), Offset(x + _Cover.bandWidth - 0.5, size.height), edge);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ClothPainter old) => old.n != n || old.band != band;
}

// ------------------------------------------------------------- the tabs

class _Tabs extends StatelessWidget {
  const _Tabs({required this.wide, required this.active, required this.onOpen});

  final bool wide;

  /// The open section; null when the notebook is shut.
  final NotebookTab? active;
  final ValueChanged<NotebookTab> onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;

    Widget tab(NotebookTab t, String label, {Widget? leading}) {
      final i = t.index;
      return wide
          ? _IndexTab(
              key: ValueKey(t),
              label: label,
              leading: leading,
              color: n.tabs[i],
              onColor: n.onTabs[i],
              active: active == t,
              onTap: () => onOpen(t),
            )
          : _Strip(
              key: ValueKey(t),
              label: label,
              leading: leading,
              color: n.tabs[i],
              onColor: n.onTabs[i],
              active: active == t,
              onTap: () => onOpen(t),
            );
    }

    final me = ValueListenableBuilder(
      valueListenable: myProfile,
      builder: (context, me, _) => tab(
        NotebookTab.me,
        me?.displayName ?? l.tabMe,
        leading: me == null ? null : CookAvatar(avatarKey: me.avatarKey, colorKey: me.avatarColor, size: wide ? 26 : 24),
      ),
    );

    final tabs = [
      tab(NotebookTab.search, l.tabSearch),
      tab(NotebookTab.friends, l.tabFriends),
      tab(NotebookTab.recipes, l.tabRecent),
      tab(NotebookTab.favorites, l.tabSaved),
      tab(NotebookTab.newRecipe, '+ ${l.newRecipe}'),
      me,
      tab(NotebookTab.about, l.tabAbout),
    ];

    return FocusTraversalGroup(
      child: LayoutBuilder(builder: (context, box) {
        // Phones: the strips share the height, but never get below a finger's width.
        const gap = 5.0;
        final stripHeight = wide
            ? _IndexTab.height
            : ((box.maxHeight - _ThemeSwitch.height - gap * (tabs.length + 1)) / tabs.length).clamp(48.0, 124.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final t in tabs)
              Padding(
                padding: EdgeInsets.only(bottom: wide ? 6 : gap),
                child: SizedBox(height: wide ? _IndexTab.height : stripHeight, child: t),
              ),
            const Spacer(),
            _ThemeSwitch(wide: wide),
          ],
        );
      }),
    );
  }
}

/// A wide index tab with its label written on it. Closed tabs come out from
/// under the page; the open one is page-coloured and joins the page.
class _IndexTab extends StatefulWidget {
  const _IndexTab({
    super.key,
    required this.label,
    required this.color,
    required this.onColor,
    required this.active,
    required this.onTap,
    this.leading,
  });

  /// How far a tab sticks out of the page, and how much of it is under it.
  static const double out = 136;
  static const double under = 10;
  static const double height = 46;

  final String label;
  final Color color;
  final Color onColor;
  final bool active;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  State<_IndexTab> createState() => _IndexTabState();
}

class _IndexTabState extends State<_IndexTab> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final active = widget.active;
    final fg = active ? n.ink : widget.onColor;
    const radius = BorderRadius.horizontal(right: Radius.circular(9));
    final showRing = _focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final pull = !active && _hovered ? 4.0 : 0.0;
    final still = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      button: true,
      selected: active,
      label: widget.label,
      excludeSemantics: true,
      child: AnimatedPadding(
        duration: still ? Duration.zero : const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        // Closed tabs start at the page's edge, the open one under the page.
        padding: EdgeInsets.only(left: active ? 0 : _IndexTab.under, right: 12 - pull),
        child: Material(
          color: active ? n.paper : widget.color,
          shape: const RoundedRectangleBorder(borderRadius: radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (h) => setState(() => _hovered = h),
            onFocusChange: (f) => setState(() => _focused = f),
            hoverColor: Colors.transparent,
            child: CustomPaint(
              painter: active ? null : _TabShadePainter(n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.22)),
              child: Container(
                foregroundDecoration: showRing
                    ? BoxDecoration(
                        border: Border.all(color: fg, width: 2),
                        borderRadius: const BorderRadius.horizontal(right: Radius.circular(7)),
                      )
                    : null,
                padding: EdgeInsets.only(left: active ? _IndexTab.under + 12 : 12, right: 8),
                child: Row(
                  children: [
                    if (widget.leading != null) ...[widget.leading!, const SizedBox(width: 8)],
                    // A label a little too long ("+ Nuova ricetta") is written
                    // smaller; a much longer one (a long name) is cut short.
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: box.maxWidth * 1.25),
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: n.tabLabel.copyWith(color: fg),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The page's shadow on a closed tab, where it comes out from under the page.
class _TabShadePainter extends CustomPainter {
  const _TabShadePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(0, 0, 7, size.height);
    canvas.drawRect(
      r,
      Paint()..shader = LinearGradient(colors: [color, color.withValues(alpha: 0)]).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_TabShadePainter old) => old.color != color;
}

/// A tab on a phone: a narrow strip down the page's right edge, its label
/// written sideways.
class _Strip extends StatefulWidget {
  const _Strip({
    super.key,
    required this.label,
    required this.color,
    required this.onColor,
    required this.active,
    required this.onTap,
    this.leading,
  });

  static const double out = 44;

  final String label;
  final Color color;
  final Color onColor;
  final bool active;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final active = widget.active;
    final fg = active ? n.ink : widget.onColor;
    const radius = BorderRadius.horizontal(right: Radius.circular(7));
    final showRing = _focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final label = n.small.copyWith(color: fg, fontWeight: FontWeight.w800, fontSize: 13, height: 1.2);

    return Semantics(
      button: true,
      selected: active,
      label: widget.label,
      excludeSemantics: true,
      child: Tooltip(
        message: widget.label,
        excludeFromSemantics: true,
        child: Padding(
          padding: EdgeInsets.only(left: active ? 0 : _IndexTab.under),
          child: Material(
            color: active ? n.paper : widget.color,
            shape: const RoundedRectangleBorder(borderRadius: radius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              onFocusChange: (f) => setState(() => _focused = f),
              child: CustomPaint(
                painter: active ? null : _TabShadePainter(n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.22)),
                child: Container(
                  foregroundDecoration: showRing
                      ? BoxDecoration(border: Border.all(color: fg, width: 2), borderRadius: radius)
                      : null,
                  padding: EdgeInsets.only(left: active ? _IndexTab.under : 0, top: 8, bottom: 8),
                  alignment: Alignment.topCenter,
                  child: Column(
                    children: [
                      if (widget.leading != null) ...[widget.leading!, const SizedBox(height: 6)],
                      Expanded(
                        child: RotatedBox(
                          quarterTurns: 1,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(widget.label, maxLines: 1, style: label),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The sun/moon switch at the bottom of the tabs: day or night notebook.
class _ThemeSwitch extends StatelessWidget {
  const _ThemeSwitch({required this.wide});

  static const double height = 46;

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final night = n.isNight;
    final label = night ? l.themeLight : l.themeDark;
    return Padding(
      padding: const EdgeInsets.only(left: _IndexTab.under),
      child: SizedBox(
        width: wide ? 58 : _Strip.out,
        height: height,
        child: Semantics(
          button: true,
          toggled: night,
          label: label,
          excludeSemantics: true,
          child: Tooltip(
            message: label,
            excludeFromSemantics: true,
            child: IconButton(
              key: const ValueKey('theme-switch'),
              onPressed: () => themeMode.choose(night ? Brightness.light : Brightness.dark),
              style: IconButton.styleFrom(
                backgroundColor: n.toggleTab,
                padding: EdgeInsets.zero,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(9))),
              ),
              icon: Icon(night ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 20, color: n.ink),
            ),
          ),
        ),
      ),
    );
  }
}
