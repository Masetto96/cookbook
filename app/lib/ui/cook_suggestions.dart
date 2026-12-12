import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'home_screen.dart' show PersonRow;
import 'recipe_list.dart' show LoadingLine, PencilNote;
import 'session.dart';
import 'tag_names.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';
import 'widgets/hug_icon.dart' show FollowButton;
import 'widgets/paper.dart';

/// The follow button at the end of a person's row.
class PersonFollowButton extends StatelessWidget {
  const PersonFollowButton({super.key, required this.person, required this.following});

  final PersonResult person;
  final bool following;

  @override
  Widget build(BuildContext context) => FollowButton(
        following: following,
        name: person.displayName,
        compact: true,
        onChanged: (follow) async {
          try {
            await setFollowing(person.id, follow);
          } catch (e) {
            if (context.mounted) showError(context, e);
            rethrow;
          }
        },
      );
}

/// "See all 5 people ›" or "Everyone ›" in pencil, under a list of people:
/// opens the list of everyone (and a way to follow them).
class PeopleLink extends StatelessWidget {
  const PeopleLink({super.key, required this.words});

  final String words;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    // Two lines tall, to be easy to tap: the words on the first line, in
    // line with the names above (past the 36 px drawing and its 10 px gap).
    return PaperTap(
      onTap: () => context.push('/people'),
      semanticLabel: words,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Rules.pitch * 2),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 46),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: OnRules(
              child: ExcludeSemantics(
                child: Text('$words ›', maxLines: 1, overflow: TextOverflow.ellipsis, style: n.small),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Cooks you might like": the people I don't follow yet, those who cook
/// the way I say I like first, each with the reason and a follow button; a
/// note to pick my tastes when I have none; "Everyone ›" at the end.
class CookSuggestions extends StatefulWidget {
  const CookSuggestions({super.key});

  @override
  State<CookSuggestions> createState() => CookSuggestionsState();
}

/// Public so the page around can reload the suggestions (pull to refresh).
class CookSuggestionsState extends State<CookSuggestions> {
  /// Not reloaded when I follow someone: a suggestion stays where it is,
  /// hugging, instead of jumping away under my finger.
  List<CookSuggestion>? _suggestions;
  Object? _error;

  /// Who I follow now, as the list of everyone knows it.
  Set<String> _following = const {};

  @override
  void initState() {
    super.initState();
    recipesChanged.addListener(_loadSuggestions);
    myProfile.addListener(_loadSuggestions); // my tastes may have changed
    followsChanged.addListener(_loadFollowing);
    _loadSuggestions();
    _loadFollowing();
  }

  @override
  void dispose() {
    recipesChanged.removeListener(_loadSuggestions);
    myProfile.removeListener(_loadSuggestions);
    followsChanged.removeListener(_loadFollowing);
    super.dispose();
  }

  Future<void> _loadSuggestions() async {
    try {
      final suggestions = await Repository.instance.suggestCooks();
      if (mounted) {
        setState(() {
          _suggestions = suggestions;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadFollowing() async {
    try {
      final people = await Repository.instance.listPeople();
      if (mounted) setState(() => _following = {for (final p in people) if (p.following) p.id});
    } catch (_) {
      // The follow buttons show not following; the suggestions show their own error.
    }
  }

  /// Reloads the suggestions and who I follow: a followed suggestion goes.
  Future<void> reload() => Future.wait([_loadSuggestions(), _loadFollowing()]);

  /// Why someone is suggested: their recipes with my tags (the two most
  /// common), else the tastes we share, else nothing.
  String? _reason(AppLocalizations l, CookSuggestion s) {
    if (s.matches.isNotEmpty) {
      return l.suggestMatches(
          [for (final (tag, n) in s.matches.take(2)) '$n ${recipeTagName(l, tag).toLowerCase()}'].join(', '));
    }
    if (s.sharedTags.isNotEmpty) {
      return l.suggestShared([for (final t in s.sharedTags) tasteTagName(l, t)].join(', '));
    }
    return null;
  }

  List<Widget> _suggested(AppLocalizations l) {
    final n = context.notebook;
    final suggestions = _suggestions;
    if (suggestions == null) return [_error != null ? PencilNote(l.genericError) : const LoadingLine()];
    if (suggestions.isEmpty) return [PencilNote(l.suggestNobody)];
    return [
      for (final s in suggestions)
        Column(
          key: ValueKey('suggest-${s.person.id}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PersonRow(
                person: s.person,
                trailing: PersonFollowButton(person: s.person, following: _following.contains(s.person.id))),
            if (_reason(l, s) case final reason?)
              Padding(
                // Under the name, past the drawing.
                padding: const EdgeInsets.only(left: 46),
                child: Lines(reason, style: n.small, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        PageTitle(l.cooksYouMightLike),
        ValueListenableBuilder(
          valueListenable: myProfile,
          builder: (context, me, _) {
            if (me == null || me.tasteTags.isNotEmpty) return const SizedBox();
            return PaperTap(
              onTap: () => context.push('/me'),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: Rules.lines(2)),
                child: PencilNote('${l.suggestNoTastes} ›'),
              ),
            );
          },
        ),
        ..._suggested(l),
        PeopleLink(words: l.everyone),
      ],
    );
  }
}
