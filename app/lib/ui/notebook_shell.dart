import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/cover.dart';
import 'widgets/paper.dart';
import 'widgets/skeleton.dart';

/// The index tabs of the notebook, top to bottom.
enum NotebookTab { search, mine, friends, favorites, newRecipe, about }

/// What you see of the notebook: its front cover (when the app opens), the
/// open notebook, or its back cover ("What is this?").
enum NotebookFace { front, open, back }

/// Windows at least this wide show the notebook open on a two-page spread;
/// narrower ones show one page.
const double notebookWideBreakpoint = 900;

/// The open notebook lying on the table, around every signed-in page.
///
/// Wide: a two-page spread bound with flat indigo rings in the middle, a few
/// pages showing underneath; coloured index tabs stick out of the right edge, the
/// open one page-coloured and joined to the page. Phone: one page, rings off
/// its left edge, the tabs along its bottom with New recipe in the middle.
/// The logo (home) and, inside the notebook, a back arrow sit in the left
/// page's margin; on a phone What is this? and the day/night switch too.
class NotebookShell extends StatefulWidget {
  const NotebookShell({super.key, required this.child});

  final Widget child;

  /// The tab a location belongs to; null for pages inside the notebook
  /// (a recipe, someone else's profile). My own page belongs to My recipes,
  /// the list of people to follow to Friends.
  static NotebookTab? tabFor(String path, String? myId) {
    if (path == '/mine' || path == '/me' || (myId != null && path == '/user/$myId')) return NotebookTab.mine;
    if (path == '/friends' || path == '/people') return NotebookTab.friends;
    if (path == '/search') return NotebookTab.search;
    if (path == '/favorites') return NotebookTab.favorites;
    if (path == '/new' || path == '/new/write') return NotebookTab.newRecipe;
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
  NotebookTab _tab = NotebookTab.friends;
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
    // The page on top: a pushed page (a new recipe, a recipe) leaves the
    // configuration's uri at the page underneath.
    final path = router.state.uri.path;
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
      case NotebookTab.mine:
        router.go('/mine');
      case NotebookTab.friends:
        router.go('/friends');
      case NotebookTab.search:
        router.go('/search');
      case NotebookTab.favorites:
        router.go('/favorites');
      case NotebookTab.newRecipe:
        // Already on the New recipe page or writing a new recipe: stay.
        // From "Make it my way" (/new?from=…) it starts a new one.
        final here = router.state.uri;
        final onNew = here.path == '/new/write' || (here.path == '/new' && !here.queryParameters.containsKey('from'));
        if (!onNew) router.push('/new');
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
    // Read above the Scaffold, which hides the keyboard from what it holds.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      backgroundColor: n.table,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= notebookWideBreakpoint;
          // On a phone, while the keyboard is up, the tabs make way for the
          // page: no stray tap on one just above the keys leaves what is being written.
          final tabsShown = wide || !typing;
          final layout = NotebookLayout(wide: wide, child: const SizedBox());
          final open = _face == NotebookFace.open;
          // The table shows around the notebook; the tabs stick out on the
          // right, or on a phone along the bottom.
          final spread = wide
              ? Rect.fromLTRB(24, 20, box.maxWidth - 24 - _IndexTab.out, box.maxHeight - 26)
              : Rect.fromLTRB(
                  8, 6, box.maxWidth - 8,
                  math.max(6.0, box.maxHeight - (tabsShown ? _BottomTab.bigOut + _BottomTab.grow(context) + 4 : 10)));
          // Shut, on a wide screen, the notebook is one page wide, in the middle.
          final shutWidth = math.min(spread.width / 2, spread.height * 0.78);
          final book = open || !wide
              ? spread
              : Rect.fromLTWH((box.maxWidth - shutWidth - _IndexTab.out) / 2, spread.top, shutWidth, spread.height);
          final duration = still ? Duration.zero : opening;
          final tabs = _Tabs(
            wide: wide,
            active: switch (_face) {
              NotebookFace.front => null,
              NotebookFace.back => wide ? NotebookTab.about : null,
              NotebookFace.open => _tab,
            },
            onOpen: _open,
          );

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
                  child: _MarginMarks(canPop: _canPop, wide: wide, onAbout: () => _open(NotebookTab.about)),
                ),
              if (wide)
                AnimatedPositioned(
                  duration: duration,
                  curve: curve,
                  left: book.right - _IndexTab.under,
                  top: book.top + 22,
                  bottom: 26,
                  width: _IndexTab.out + _IndexTab.under,
                  child: tabs,
                )
              else if (tabsShown)
                Positioned(
                  left: book.left,
                  right: box.maxWidth - book.right,
                  top: book.bottom - _IndexTab.under,
                  height: _BottomTab.bigOut + _BottomTab.grow(context) + _IndexTab.under,
                  child: tabs,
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
/// open page(s), the shadow of the spine and the rings. The child is
/// clipped to the paper.
class _Book extends StatelessWidget {
  const _Book({required this.wide, required this.child});

  final bool wide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    // The rings go outside the paper's clip: on a phone they arc off its edge.
    return CustomPaint(
      key: const ValueKey('rings'),
      foregroundPainter: _RingsPainter(n, wide: wide),
      child: PaperSheet(
        child: CustomPaint(foregroundPainter: _SpinePainter(n, wide: wide), child: child),
      ),
    );
  }
}

/// How far apart the rings are.
const double _ringPitch = 64;

/// Where the rings go down a page [height] tall: every [_ringPitch], the set
/// in the middle.
@visibleForTesting
List<double> ringCentres(double height) {
  final count = ((height - _ringPitch) / _ringPitch).floor();
  final top = (height - (count - 1) * _ringPitch) / 2;
  return [for (var i = 0; i < count; i++) top + i * _ringPitch];
}

/// The rings are the cover's indigo; at night a lighter indigo, to show on the table.
@visibleForTesting
Color ringColour(Notebook n) => n.isNight ? const Color(0xFF7C80A3) : n.cover;

/// Flat rings, each through a punched hole: across the gap of a spread, or on
/// a phone from a hole near the page's left edge off to its left.
class _RingsPainter extends CustomPainter {
  const _RingsPainter(this.n, {required this.wide});

  final Notebook n;
  final bool wide;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = Paint()..color = n.table;
    final holeEdge = Paint()
      ..color = n.shadow.withValues(alpha: n.isNight ? 0.6 : 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    Paint stroke(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final ring = stroke(ringColour(n));
    final shade = stroke(n.shadow.withValues(alpha: n.isNight ? 0.4 : 0.18));

    final x = size.width / 2;
    for (final y in ringCentres(size.height)) {
      // A spread: from a hole on each side of the gap. A phone: from a hole
      // near the edge to just off the page.
      final (a, b, rise) = wide ? (Offset(x - 13, y), Offset(x + 13, y), 8.0) : (Offset(9, y), Offset(-4, y), 7.0);
      for (final c in wide ? [a, b] : [a]) {
        final r = Rect.fromCircle(center: c, radius: 2.5);
        canvas.drawOval(r, hole);
        canvas.drawOval(r, holeEdge);
      }
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo((a.dx + b.dx) / 2, y - rise, b.dx, b.dy);
      canvas.drawPath(path.shift(const Offset(0, 2.5)), shade);
      canvas.drawPath(path, ring);
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.n != n || old.wide != wide;
}

class _SpinePainter extends CustomPainter {
  const _SpinePainter(this.n, {required this.wide});

  final Notebook n;
  final bool wide;

  /// The gap between the two pages of a spread.
  static const double gap = 12;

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

    // Two sheets with the table showing between them, a soft shadow on each
    // inner edge.
    canvas.drawRect(Rect.fromLTRB(x - gap / 2, 0, x + gap / 2, size.height), Paint()..color = n.table);
    final soft = n.shadow.withValues(alpha: n.isNight ? 0.35 : 0.12);
    final left = Rect.fromLTRB(x - gap / 2 - 18, 0, x - gap / 2, size.height);
    final right = Rect.fromLTRB(x + gap / 2, 0, x + gap / 2 + 18, size.height);
    canvas.drawRect(
        left, Paint()..shader = LinearGradient(colors: [n.shadow.withValues(alpha: 0), soft]).createShader(left));
    canvas.drawRect(
        right, Paint()..shader = LinearGradient(colors: [soft, n.shadow.withValues(alpha: 0)]).createShader(right));
  }

  @override
  bool shouldRepaint(_SpinePainter old) => old.n != n || old.wide != wide;
}

/// In the left page's margin: the logo (closes the notebook), inside the
/// notebook a back arrow, and on a phone What is this? and day/night.
class _MarginMarks extends StatelessWidget {
  const _MarginMarks({required this.canPop, required this.wide, required this.onAbout});

  final bool canPop;

  /// On a phone, What is this? ([onAbout]) and the day/night switch are here
  /// too, under the back arrow: the tabs along the bottom have no room for them.
  final bool wide;
  final VoidCallback onAbout;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    return FocusTraversalGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          _MarginButton(
            label: l.closeNotebook,
            onTap: () => context.go('/'),
            child: AppLogo(size: 30, color: n.pencil),
          ),
          if (canPop)
            IconButton(
              tooltip: l.back,
              onPressed: () => context.pop(),
              icon: Icon(Icons.arrow_back, size: 20, color: n.ink),
            ),
          if (!wide) ...[
            _MarginButton(label: l.tabAbout, onTap: onAbout, child: Icon(Icons.help_outline, size: 20, color: n.pencil)),
            _MarginButton(
              key: const ValueKey('theme-switch'),
              // One name, "Dark pages", on or off; the tooltip says what a tap does.
              label: l.themeDark,
              tooltip: n.isNight ? l.themeLight : l.themeDark,
              toggled: n.isNight,
              onTap: () => themeMode.choose(n.isNight ? Brightness.light : Brightness.dark),
              child: Icon(n.isNight ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 20, color: n.pencil),
            ),
          ],
        ],
      ),
    );
  }
}

/// A small pencil drawing in the margin that does something when tapped:
/// 48 px to tap, an ink outline when reached with the keyboard.
class _MarginButton extends StatefulWidget {
  const _MarginButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.tooltip,
    this.toggled,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  /// Shown on hover or long press; defaults to [label].
  final String? tooltip;
  final bool? toggled;

  @override
  State<_MarginButton> createState() => _MarginButtonState();
}

class _MarginButtonState extends State<_MarginButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    const radius = BorderRadius.all(Radius.circular(6));
    final showRing = _focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Semantics(
      button: true,
      toggled: widget.toggled,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: widget.tooltip ?? widget.label,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (f) => setState(() => _focused = f),
          borderRadius: radius,
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            foregroundDecoration:
                showRing ? BoxDecoration(border: Border.all(color: n.ink, width: 2), borderRadius: radius) : null,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- the covers

/// The shut notebook: a cloth cover with a darker spine, the pages' edges
/// showing underneath and an elastic band. The front has a pasted label with
/// the logo; on the back ([back]) [child] is written straight on the cloth.
class _Cover extends StatelessWidget {
  const _Cover({super.key, this.back = false, this.child});

  final bool back;
  final Widget? child;

  static const geometry = CoverGeometry();

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return RepaintBoundary(
      child: CustomPaint(
        painter: ClothPainter(n, geometry: back ? geometry.withoutBand : geometry),
        child: back ? _back() : _front(context),
      ),
    );
  }

  Widget _front(BuildContext context) {
    final l = AppLocalizations.of(context);
    return LayoutBuilder(builder: (context, box) {
      final room = box.maxWidth - geometry.spine - geometry.bandLeft;
      final logo = math.min(180.0, room - 80);
      return Padding(
        padding: EdgeInsets.only(left: geometry.spine, right: geometry.bandLeft),
        child: Column(
          children: [
            SizedBox(height: box.maxHeight * 0.16),
            CoverLabel(logoSize: logo, semanticLabel: l.appTitle),
          ],
        ),
      );
    });
  }

  /// Written on the back cover, like the blurb on the back of a book.
  Widget _back() => Padding(
        padding: EdgeInsets.only(left: geometry.spine),
        child: OnCloth(child: NotebookLayout(wide: false, child: child ?? const SizedBox())),
      );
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

    if (!wide) return _BottomTabs(active: active, onOpen: onOpen);

    Widget tab(NotebookTab t, String label, {Widget? leading, bool skeleton = false}) {
      final i = t.index;
      return _IndexTab(
        key: ValueKey(t),
        label: label,
        leading: leading,
        skeleton: skeleton,
        color: n.tabs[i],
        onColor: n.onTabs[i],
        active: active == t,
        onTap: () => onOpen(t),
      );
    }

    // My recipes carries my drawing and my name, so it is easy to tell from
    // my friends'. While my profile loads it is a faint skeleton of them; if
    // it can't load, it reads "My recipes".
    final mine = ListenableBuilder(
      listenable: Listenable.merge([myProfile, myProfileFailed]),
      builder: (context, _) {
        final me = myProfile.value;
        return tab(
          NotebookTab.mine,
          myRecipesTitle(me, l.tabMine),
          leading: me == null ? null : CookAvatar(avatarKey: me.avatarKey, colorKey: me.avatarColor, size: 26),
          skeleton: myProfileLoading,
        );
      },
    );

    return FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in [
            tab(NotebookTab.search, l.tabSearch),
            mine,
            tab(NotebookTab.friends, l.tabFriends),
            tab(NotebookTab.favorites, l.tabSaved),
            tab(NotebookTab.newRecipe, '+ ${l.newRecipe}'),
            tab(NotebookTab.about, l.tabAbout),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: SizedBox(height: _IndexTab.height, child: t),
            ),
          const Spacer(),
          const _ThemeSwitch(),
        ],
      ),
    );
  }
}

/// On a phone, the tabs along the bottom of the page: Search, Mine, then New
/// recipe in the middle, bigger, then Friends and Saved. What is this? and
/// the day/night switch are in the margin instead.
class _BottomTabs extends StatelessWidget {
  const _BottomTabs({required this.active, required this.onOpen});

  final NotebookTab? active;
  final ValueChanged<NotebookTab> onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;

    Widget tab(NotebookTab t, String label, Widget icon, {String? text, bool big = false, bool skeleton = false}) {
      final i = t.index;
      return _BottomTab(
        key: ValueKey(t),
        label: label,
        text: text ?? label,
        icon: icon,
        big: big,
        skeleton: skeleton,
        // Lighter where the tab is too dark for small writing.
        color: n.phoneTabs[i],
        onColor: n.onTabs[i],
        active: active == t,
        onTap: () => onOpen(t),
      );
    }

    Widget plain(IconData icon) => Icon(icon, size: 20);

    final mine = ListenableBuilder(
      listenable: Listenable.merge([myProfile, myProfileFailed]),
      builder: (context, _) {
        final me = myProfile.value;
        return tab(
          NotebookTab.mine,
          myRecipesTitle(me, l.tabMine),
          me == null
              ? plain(Icons.menu_book_outlined)
              : CookAvatar(avatarKey: me.avatarKey, colorKey: me.avatarColor, size: 22),
          skeleton: myProfileLoading,
        );
      },
    );

    const gap = 4.0;
    final grow = _BottomTab.grow(context);
    Widget small(Widget t) => Expanded(child: SizedBox(height: _BottomTab.out + grow + _IndexTab.under, child: t));
    return FocusTraversalGroup(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          small(tab(NotebookTab.search, l.tabSearch, plain(Icons.search))),
          const SizedBox(width: gap),
          small(mine),
          const SizedBox(width: gap),
          SizedBox(
            width: _BottomTab.bigWidth,
            height: _BottomTab.bigOut + grow + _IndexTab.under,
            child: tab(NotebookTab.newRecipe, '+ ${l.newRecipe}', const Icon(Icons.add, size: 28),
                text: l.newRecipe, big: true),
          ),
          const SizedBox(width: gap),
          small(tab(NotebookTab.friends, l.tabFriends, plain(Icons.people_outline))),
          const SizedBox(width: gap),
          small(tab(NotebookTab.favorites, l.tabSaved, plain(Icons.favorite_border))),
        ],
      ),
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
    this.skeleton = false,
  });

  /// How far a tab sticks out of the page, and how much of it is under it.
  static const double out = 164;
  static const double under = 10;
  static const double height = 48;

  final String label;
  final Color color;
  final Color onColor;
  final bool active;
  final VoidCallback onTap;
  final Widget? leading;

  /// Still loading (my tab, before my profile arrives): a faint dot and bar
  /// in place of [leading] and the words. Screen readers still hear [label].
  final bool skeleton;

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
      onTap: widget.onTap,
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
                    if (widget.skeleton)
                      ...[SkeletonDot(size: 26, color: fg), const SizedBox(width: 8)]
                    else if (widget.leading != null)
                      ...[widget.leading!, const SizedBox(width: 8)],
                    // A label a little too long ("+ Nuova ricetta") is written
                    // smaller; a much longer one (a long name) is cut short.
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: box.maxWidth * 1.25),
                            child: widget.skeleton
                                ? SkeletonBar(
                                    width: 72,
                                    height: MediaQuery.textScalerOf(context).scale(n.tabLabel.fontSize!) * 0.7,
                                    color: fg,
                                  )
                                : Text(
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
  const _TabShadePainter(this.color, {this.top = false});

  final Color color;

  /// Along the top edge (a tab under the page's bottom), not the left.
  final bool top;

  @override
  void paint(Canvas canvas, Size size) {
    final r = top ? Rect.fromLTWH(0, 0, size.width, 7) : Rect.fromLTWH(0, 0, 7, size.height);
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          begin: top ? Alignment.topCenter : Alignment.centerLeft,
          end: top ? Alignment.bottomCenter : Alignment.centerRight,
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_TabShadePainter old) => old.color != color || old.top != top;
}

/// A tab on a phone: out of the page's bottom edge, a drawing over a word.
/// Closed tabs come out from under the page; the open one is page-coloured
/// and joins the page. [big] is New recipe, wider and longer than the rest.
class _BottomTab extends StatefulWidget {
  const _BottomTab({
    super.key,
    required this.label,
    required this.text,
    required this.icon,
    required this.color,
    required this.onColor,
    required this.active,
    required this.onTap,
    this.big = false,
    this.skeleton = false,
  });

  /// How far a tab sticks out below the page; New recipe further, and wider.
  static const double out = 50;
  static const double bigOut = 60;
  static const double bigWidth = 84;

  /// The writing's size before the person's text size is applied.
  static const double labelSize = 13;

  /// The person's text size, for the writing: it grows with it, up to 1.6
  /// times, beyond which the words would no longer fit across the tabs.
  static TextScaler labelScaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);

  /// How much taller the tabs are for larger writing.
  static double grow(BuildContext context) => (labelScaler(context).scale(labelSize) - labelSize) * 1.2;

  /// What screen readers say; [text] is what is written on it.
  final String label;
  final String text;
  final Widget icon;
  final Color color;
  final Color onColor;
  final bool active;
  final VoidCallback onTap;
  final bool big;

  /// Still loading (my tab, before my profile arrives): a faint dot and bar
  /// in place of [icon] and [text]. Screen readers still hear [label].
  final bool skeleton;

  @override
  State<_BottomTab> createState() => _BottomTabState();
}

class _BottomTabState extends State<_BottomTab> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final active = widget.active;
    final fg = active ? n.ink : widget.onColor;
    const radius = BorderRadius.vertical(bottom: Radius.circular(7));
    final showRing = _focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final style = n.small.copyWith(color: fg, fontWeight: FontWeight.w800, fontSize: _BottomTab.labelSize, height: 1.2);

    return Semantics(
      button: true,
      selected: active,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: widget.label,
        excludeFromSemantics: true,
        child: Padding(
          // Closed tabs start at the page's edge, the open one under the page.
          padding: EdgeInsets.only(top: active ? 0 : _IndexTab.under),
          child: Material(
            color: active ? n.paper : widget.color,
            shape: const RoundedRectangleBorder(borderRadius: radius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              onFocusChange: (f) => setState(() => _focused = f),
              child: CustomPaint(
                painter:
                    active ? null : _TabShadePainter(n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.22), top: true),
                child: Container(
                  foregroundDecoration:
                      showRing ? BoxDecoration(border: Border.all(color: fg, width: 2), borderRadius: radius) : null,
                  padding: EdgeInsets.fromLTRB(3, active ? _IndexTab.under + 4 : 4, 3, 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.skeleton)
                        SkeletonDot(size: 22, color: fg)
                      else
                        IconTheme.merge(data: IconThemeData(color: fg), child: widget.icon),
                      const SizedBox(height: 2),
                      // A word a little too long is written smaller; a long name is cut short.
                      Flexible(
                        child: LayoutBuilder(
                          builder: (context, box) => FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: box.maxWidth * 1.25),
                              child: widget.skeleton
                                  ? SkeletonBar(
                                      width: 40,
                                      height: _BottomTab.labelScaler(context).scale(_BottomTab.labelSize) * 0.7,
                                      color: fg,
                                    )
                                  : Text(
                                      widget.text,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: style,
                                      textScaler: _BottomTab.labelScaler(context),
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
      ),
    );
  }
}

/// The sun/moon switch at the bottom of the tabs: day or night notebook.
class _ThemeSwitch extends StatelessWidget {
  const _ThemeSwitch();

  static const double height = 48;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final night = n.isNight;
    // One name, "Dark pages", on or off; the tooltip says what a tap does.
    final tooltip = night ? l.themeLight : l.themeDark;
    void flip() => themeMode.choose(night ? Brightness.light : Brightness.dark);
    return Padding(
      padding: const EdgeInsets.only(left: _IndexTab.under),
      child: SizedBox(
        width: 58,
        height: height,
        child: Semantics(
          button: true,
          toggled: night,
          label: l.themeDark,
          onTap: flip,
          excludeSemantics: true,
          child: Tooltip(
            message: tooltip,
            excludeFromSemantics: true,
            child: IconButton(
              key: const ValueKey('theme-switch'),
              onPressed: flip,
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
