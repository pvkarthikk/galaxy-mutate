import 'package:material_ui/material_ui.dart';

import '../../domain/tutorial/tutorial_catalog.dart';

/// Step-through in-arena interactive coach banner shown during training stages.
class TutorialCoachBanner extends StatefulWidget {
  /// Creates a [TutorialCoachBanner] for [lesson].
  const TutorialCoachBanner({super.key, required this.lesson});

  /// Curated training lesson metadata & interactive tips.
  final TutorialStageSpec lesson;

  @override
  State<TutorialCoachBanner> createState() => _TutorialCoachBannerState();
}

class _TutorialCoachBannerState extends State<TutorialCoachBanner> {
  int _tipIndex = 0;
  bool _collapsed = false;

  @override
  void didUpdateWidget(covariant TutorialCoachBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lesson.id != widget.lesson.id) {
      _tipIndex = 0;
      _collapsed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tips = widget.lesson.coachTips;
    if (tips.isEmpty) {
      return const SizedBox.shrink();
    }
    final safeIndex = _tipIndex.clamp(0, tips.length - 1);
    final tip = tips[safeIndex];

    return Material(
      key: const Key('tutorial_coach_banner'),
      color: const Color(0xE80A142B),
      borderRadius: BorderRadius.circular(12.0),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 10.0,
          vertical: _collapsed ? 5.0 : 8.0,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12.0),
          border: Border.all(color: const Color(0xBB34D399), width: 1.3),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6.0,
                    vertical: 2.0,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x3334D399),
                    borderRadius: BorderRadius.circular(5.0),
                    border: Border.all(color: const Color(0xAA34D399)),
                  ),
                  child: Text(
                    '${widget.lesson.code} • ${tip.badge}',
                    style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 6.0),
                Expanded(
                  child: Text(
                    _collapsed ? tip.title : 'ACADEMY COACH',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${safeIndex + 1}/${tips.length}',
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 10.0,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4.0),
                InkWell(
                  key: const Key('tutorial_btn_toggle_collapse'),
                  borderRadius: BorderRadius.circular(6.0),
                  onTap: () => setState(() => _collapsed = !_collapsed),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6.0,
                      vertical: 2.0,
                    ),
                    child: Text(
                      _collapsed ? 'SHOW TIPS' : 'HIDE',
                      style: const TextStyle(
                        color: Color(0xFF38BDF8),
                        fontSize: 10.0,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (!_collapsed) ...[
              const SizedBox(height: 5.0),
              Text(
                tip.title,
                style: const TextStyle(
                  color: Color(0xFFE6F1FF),
                  fontSize: 13.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3.0),
              Text(
                tip.body,
                style: const TextStyle(
                  color: Color(0xFFCBD5E1),
                  fontSize: 11.2,
                  height: 1.28,
                ),
              ),
              const SizedBox(height: 4.0),
              Text(
                'Try: ${tip.actionHint}',
                style: const TextStyle(
                  color: Color(0xFFFDE68A),
                  fontSize: 10.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6.0),
              Wrap(
                spacing: 8.0,
                runSpacing: 4.0,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton(
                    key: const Key('tutorial_btn_prev_tip'),
                    onPressed: safeIndex > 0
                        ? () => setState(() => _tipIndex = safeIndex - 1)
                        : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF9EE8FF),
                      side: const BorderSide(color: Color(0x5538BDF8)),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      minimumSize: const Size(0, 28.0),
                      padding: const EdgeInsets.symmetric(horizontal: 10.0),
                    ),
                    child: const Text(
                      'PREV',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilledButton(
                    key: const Key('tutorial_btn_next_tip'),
                    onPressed: () {
                      if (safeIndex < tips.length - 1) {
                        setState(() => _tipIndex = safeIndex + 1);
                      } else {
                        setState(() => _collapsed = true);
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF34D399),
                      foregroundColor: const Color(0xFF050814),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      minimumSize: const Size(0, 28.0),
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                    ),
                    child: Text(
                      safeIndex < tips.length - 1 ? 'NEXT TIP' : 'GOT IT',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
