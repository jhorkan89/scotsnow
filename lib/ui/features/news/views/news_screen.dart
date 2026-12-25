import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';

enum _SocialPlatform {
  facebook('Facebook (All 14)'),
  instagram('Instagram (Verified)');

  const _SocialPlatform(this.label);
  final String label;
}

/// Tab 4: Native Resort News & Quick-Launch Facebook/Instagram Hub.
class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key, required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  _SocialPlatform _platform = _SocialPlatform.facebook;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final allHills = widget.viewModel.allHills;
        final visibleHills = _platform == _SocialPlatform.facebook
            ? allHills
            : allHills.where((h) => h.instagramUrl != null).toList();
        final news = widget.viewModel.newsItems;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'News & Socials',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
            children: [
              const Text(
                'Quick-Check Resort & Club Socials',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 4),
              const Text(
                'Jump straight to Facebook Groups for volunteer club tows, or verified Instagram feeds.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              InstrumentSegmentedBar<_SocialPlatform>(
                segments: _SocialPlatform.values
                    .map((p) => InstrumentSegment(value: p, label: p.label))
                    .toList(),
                selected: _platform,
                onSelected: (p) => setState(() => _platform = p),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: visibleHills.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final hill = visibleHills[index];
                    final targetUrl = _platform == _SocialPlatform.facebook
                        ? hill.facebookUrl
                        : hill.instagramUrl!;
                    final chipLabel = _platform == _SocialPlatform.instagram &&
                            hill.instagramHandle != null
                        ? '${hill.name.split(' ').first} (${hill.instagramHandle})'
                        : hill.name.split(' ').take(2).join(' ');

                    return ActionChip(
                      avatar: ResortLogoAvatar(hill: hill, size: 22),
                      label: Text(chipLabel),
                      onPressed: () =>
                          ExternalLauncher.openUrl(context, targetUrl),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Latest Conditions & Resort Updates',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 10),
              ...news.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: AtmosphericGlassCard(
                    glowColor: AppTheme.iceCyan,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '● ${item.category.toUpperCase()}',
                              style: AppTheme.telemetryStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              DateFormat('d MMM HH:mm')
                                  .format(item.publishedAt),
                              style: AppTheme.telemetryStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          item.title,
                          style: AppTheme.displayStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.summary,
                          style: AppTheme.bodyStyle(fontSize: 13),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => ExternalLauncher.openUrl(
                                context,
                                item.sourceUrl,
                              ),
                              icon: const Icon(Icons.open_in_new, size: 15),
                              label: Text(item.sourceLabel),
                            ),
                            TextButton(
                              onPressed: () =>
                                  context.push('/hills/${item.hillId}'),
                              child: Text('View ${item.hillName}'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
