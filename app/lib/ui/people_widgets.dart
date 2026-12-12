import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../l10n/app_localizations.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/dialogs.dart';
import 'widgets/hug_icon.dart' show FollowButton;
import 'widgets/paper.dart';

/// Someone found by the search, written like an entry in an address book:
/// their drawing, name, a dotted leader, how many recipes.
class PersonRow extends StatelessWidget {
  const PersonRow({super.key, required this.person, this.trailing});

  final PersonResult person;

  /// After the count (a follow button).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final p = person;
    return PaperTap(
      onTap: () => context.push('/user/${p.id}'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Rules.pitch * 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: CookAvatar(avatarKey: p.avatarKey, colorKey: p.avatarColor, size: 36),
            ),
            const SizedBox(width: 10),
            // The name on the second line; with larger text, on as many whole
            // lines as it needs.
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: Rules.pitch),
                child: OnRules(
                  child: DottedLeaderRow(
                    leading: Text(
                      p.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: n.bodyStrong,
                    ),
                    trailing: Text(
                      l.recipeCount(p.recipeCount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: n.small,
                    ),
                  ),
                ),
              ),
            ),
            if (trailing != null)
              Padding(padding: const EdgeInsets.only(left: 8, top: 10), child: trailing),
          ],
        ),
      ),
    );
  }
}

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
