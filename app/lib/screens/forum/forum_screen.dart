import 'package:flutter/material.dart';
import '../../data/repositories/forum_repository.dart';
import '../../data/repositories/notifications_repository.dart';
import '../../data/repository_locator.dart';
import '../../l10n/app_localizations.dart';
import '../../models/forum_post.dart';
import '../../sheets/ask_forum_post_sheet.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_theme.dart';
import '../../widgets/notification_bell.dart';
import '../../widgets/spekooh_avatar.dart';
import '../../widgets/spekooh_badge.dart';
import 'forum_post_detail_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/accent.dart';

/// Ported from ui_kits/spekooh-app/ForumScreen.jsx. One of the 5 bottom
/// tabs — lives directly in RootShell's IndexedStack, not pushed.
class ForumScreen extends StatefulWidget {
  ForumScreen({super.key, ForumRepository? repository, NotificationsRepository? notificationsRepository, this.onOpenNotifications})
    : repository = repository ?? RepositoryLocator.instance.forum,
      notificationsRepository = notificationsRepository ?? RepositoryLocator.instance.notifications;

  final ForumRepository repository;
  final NotificationsRepository notificationsRepository;

  /// Null for a guest, who has no notifications: no bell is shown then.
  final VoidCallback? onOpenNotifications;

  @override
  State<ForumScreen> createState() => _ForumScreenState();
}

class _ForumScreenState extends State<ForumScreen> {
  late Future<List<ForumPost>> _postsFuture = widget.repository.getPosts();
  int _filter = 0;

  List<String> _filters(AppLocalizations l10n) =>
      [l10n.filterAll, l10n.forumFilterMySubjects, l10n.forumFilterUnanswered, l10n.forumFilterSolved];

  // "My subjects" needs a per-user subject-preference concept that doesn't
  // exist anywhere in the backend (no such field on User, no per-post
  // subject tagging); "Solved" needs a resolved flag ForumPost doesn't
  // have. Rather than silently show the same unfiltered list under a tab
  // that implies personalization/resolution, these two are honest
  // not-yet-available states. "Unanswered" is real — computed client-side
  // from the real answers count.
  static const _unavailableFilters = {1, 3};

  List<ForumPost> _applyFilter(List<ForumPost> posts) {
    if (_filter == 2) return posts.where((p) => p.answers == 0).toList();
    return posts;
  }

  void _reload() => setState(() {
        _postsFuture = widget.repository.getPosts();
      });

  Future<void> _openAsk() async {
    final created = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AskForumPostSheet(repository: widget.repository),
    );
    if (created != null) _reload();
  }

  Future<void> _openPost(ForumPost post) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ForumPostDetailScreen(post: post, repository: widget.repository),
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final filters = _filters(l10n);
    return Scaffold(
      backgroundColor: AppColors.surfaceBg,
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPad,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: AppSpacing.space2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.navForum,
                        style: TextStyle(
                          fontFamily: plusJakartaSansFamily,
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (widget.onOpenNotifications != null)
                        NotificationBell(repository: widget.notificationsRepository, onTap: widget.onOpenNotifications, onLight: true),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.space3),
                  SizedBox(
                    height: 32,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: filters.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final active = i == _filter;
                        return GestureDetector(
                          onTap: () => setState(() => _filter = i),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.ink900
                                  : AppColors.white,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: active ? null : AppShadows.card,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              filters[i],
                              style: TextStyle(
                                fontFamily: plusJakartaSansFamily,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: active
                                    ? AppColors.white
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space4),
                  Expanded(
                    child: _unavailableFilters.contains(_filter)
                        ? Center(
                            child: Text(
                              _filter == 1
                                  ? l10n.forumMySubjectsUnavailable
                                  : l10n.forumSolvedUnavailable,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 13, color: AppColors.textSecondary),
                            ),
                          )
                        : FutureBuilder<List<ForumPost>>(
                            future: _postsFuture,
                            builder: (context, snapshot) {
                              final posts = _applyFilter(snapshot.data ?? const []);
                              if (snapshot.connectionState != ConnectionState.waiting && posts.isEmpty) {
                                return Center(
                                  child: Text(_filter == 2 ? l10n.forumNoUnanswered : l10n.forumNoPosts,
                                      style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 13, color: AppColors.textSecondary)),
                                );
                              }
                              return ListView.separated(
                                itemCount: posts.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: AppSpacing.space3),
                                itemBuilder: (context, i) => GestureDetector(
                                  onTap: () => _openPost(posts[i]),
                                  child: _PostCard(post: posts[i]),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            Positioned(
              bottom: AppSpacing.space5,
              right: AppSpacing.fabHorizontalClearance,
              child: GestureDetector(
                onTap: _openAsk,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Accent.light, Accent.deep],
                    ),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: AppShadows.button,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 13,
                    ),
                    child: Text(
                      l10n.forumAskButton,
                      style: TextStyle(
                        fontFamily: plusJakartaSansFamily,
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({required this.post});
  final ForumPost post;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const SpekoohAvatar(size: 28),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.name,
                        style: TextStyle(
                          fontFamily: plusJakartaSansFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        post.time,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              SpekoohBadge(text: post.tag, tone: SpekoohBadgeTone.blue),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            post.title,
            style: TextStyle(
              fontFamily: plusJakartaSansFamily,
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            post.body,
            style: TextStyle(
              fontFamily: plusJakartaSansFamily,
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '↑ ${post.upvotes}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textTertiary,
                ),
              ),
              const SizedBox(width: 14),
              const Icon(
                LucideIcons.messageCircle,
                size: 14,
                color: AppColors.textTertiary,
              ),
              const SizedBox(width: 4),
              Text(
                l10n.forumAnswersCount(post.answers),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
