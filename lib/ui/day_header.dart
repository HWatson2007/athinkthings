import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

/// The chosen day, large, with the way to the days around it: the head of the
/// pages that show one day.
class DayHeader extends StatelessWidget {
  const DayHeader({super.key, this.detail});

  /// Said after the month, about what the page shows of this day.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final p = context.palette;
    final date = ui.date;
    final compact = isCompact(context);
    // On a phone the tag also tells that the date can be touched to return.
    final relative =
        relativeDay(date, store.today) ??
        (compact && date != store.today ? 'Back to today' : null);

    final title = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          date.day.toString().padLeft(2, '0'),
          style: sans(
            compact ? 56 : FontSize.numeral,
            color: p.ink,
            weight: FontWeight.w200,
            height: 1,
            spacing: compact ? -2 : -3,
          ).copyWith(fontVariations: const [FontVariation('wght', 220)]),
        ),
        SizedBox(width: compact ? 10 : 18),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The tag drops below the weekday when they do not fit together.
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Text(
                      weekdayName(date),
                      maxLines: 1,
                      style: sans(
                        FontSize.weekday,
                        color: p.ink,
                        weight: FontWeight.w600,
                      ),
                    ),
                    if (relative != null)
                      Glass(
                        color: p.accentSoft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 3,
                        ),
                        child: Text(
                          relative,
                          maxLines: 1,
                          style: sans(
                            FontSize.caption,
                            color: p.accent,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${monthName(date)}'
                  '${date.year == store.today.year ? '' : ' ${date.year}'}'
                  '${detail == null ? '' : '  ·  $detail'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sans(FontSize.label, color: p.inkSoft),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (compact) {
      // Previous and next flank the date. Touching the date itself goes back
      // to today, so there is no button for that.
      final away = date != store.today;
      return Row(
        children: [
          IconAction(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Previous day',
            size: 40,
            onTap: () => ui.showDate(date.addDays(-1)),
          ),
          Expanded(
            child: Center(
              child: Semantics(
                button: away,
                label: away ? 'Back to today' : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: away ? () => ui.showDate(store.today) : null,
                  child: title,
                ),
              ),
            ),
          ),
          IconAction(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Next day',
            size: 40,
            onTap: () => ui.showDate(date.addDays(1)),
          ),
        ],
      );
    }

    // Previous, today and next share one capsule.
    final navigation = Glass(
      padding: const EdgeInsets.all(5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconAction(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Previous day (Alt ←)',
            size: 40,
            onTap: () => ui.showDate(date.addDays(-1)),
          ),
          const SizedBox(width: 4),
          AppButton(
            label: 'Today',
            height: 40,
            tone: date == store.today ? ButtonTone.solid : ButtonTone.plain,
            onTap: () => ui.showDate(store.today),
          ),
          const SizedBox(width: 4),
          IconAction(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Next day (Alt →)',
            size: 40,
            onTap: () => ui.showDate(date.addDays(1)),
          ),
        ],
      ),
    );

    // The buttons wrap below when the date leaves no room beside it.
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 16,
        runSpacing: 12,
        children: [title, navigation],
      ),
    );
  }
}
