import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Segment definition for [InstrumentSegmentedBar].
class InstrumentSegment<T> {
  const InstrumentSegment({
    required this.value,
    required this.label,
    this.sublabel,
    this.icon,
  });

  final T value;
  final String label;
  final String? sublabel;
  final IconData? icon;
}

/// Flat, full-width 6px-radius segmented control bar replacing pill chips.
class InstrumentSegmentedBar<T> extends StatelessWidget {
  const InstrumentSegmentedBar({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelected,
    this.dense = false,
  });

  final List<InstrumentSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.alpineSurface : AppTheme.glacialSurfaceHigh;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        children: segments.map((seg) {
          final isSelected = seg.value == selected;
          final fg = isSelected ? colors.onPrimary : colors.onSurfaceVariant;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () => onSelected(seg.value),
              child: AnimatedContainer(
                duration: AppTheme.motionFast,
                curve: AppTheme.motionCurve,
                padding: EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: dense ? 6 : 8,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? colors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (seg.icon != null) ...[
                            Icon(seg.icon, size: dense ? 13 : 14, color: fg),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            seg.label,
                            maxLines: 1,
                            softWrap: false,
                            style: AppTheme.bodyStyle(
                              fontSize: dense ? 11.5 : 12.5,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (seg.sublabel != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        seg.sublabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.telemetryStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? colors.onPrimary.withValues(alpha: 0.85)
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Cell inside an [InstrumentHairlineStrip].
class InstrumentStripCell {
  const InstrumentStripCell({
    required this.label,
    required this.value,
    this.valueColor,
    this.dotColor,
    this.subtitle,
    this.onTap,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final Color? dotColor;
  final String? subtitle;
  final VoidCallback? onTap;
}

/// Flat 10px 3-column hairline summary strip separated by 1px vertical dividers.
class InstrumentHairlineStrip extends StatelessWidget {
  const InstrumentHairlineStrip({
    super.key,
    required this.cells,
  });

  final List<InstrumentStripCell> cells;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: border, width: 1),
        boxShadow: AppTheme.cardShadows(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < cells.length; i++) ...[
              if (i > 0) Container(width: 1, color: border),
              Expanded(
                child: InkWell(
                  onTap: cells[i].onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          cells[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.telemetryStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            if (cells[i].dotColor != null) ...[
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: cells[i].dotColor,
                                ),
                              ),
                              const SizedBox(width: 5),
                            ],
                            Expanded(
                              child: Text(
                                cells[i].value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.displayStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: cells[i].valueColor ?? colors.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (cells[i].subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            cells[i].subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.bodyStyle(
                              fontSize: 10,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Slim 10px callout strip with a 3px vertical accent bar on the left edge.
class InstrumentAccentCallout extends StatelessWidget {
  const InstrumentAccentCallout({
    super.key,
    required this.accentColor,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(12, 10, 14, 10),
    this.onTap,
  });

  final Color accentColor;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: border, width: 1),
        boxShadow: AppTheme.cardShadows(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3, color: accentColor),
            Expanded(
              child: InkWell(
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Row specification for [InstrumentLinkGroup].
class InstrumentLinkRow {
  const InstrumentLinkRow({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailingLabel,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final String? trailingLabel;
  final VoidCallback? onTap;
}

/// Grouped 10px native link list separated by 1px horizontal hairlines.
class InstrumentLinkGroup extends StatelessWidget {
  const InstrumentLinkGroup({
    super.key,
    required this.rows,
  });

  final List<InstrumentLinkRow> rows;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: border, width: 1),
        boxShadow: AppTheme.cardShadows(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: border),
            Opacity(
              opacity: rows[i].onTap != null ? 1.0 : 0.55,
              child: InkWell(
                onTap: rows[i].onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      if (rows[i].leading != null) ...[
                        rows[i].leading!,
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rows[i].title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.displayStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                            if (rows[i].subtitle != null) ...[
                              const SizedBox(height: 1),
                              Text(
                                rows[i].subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.bodyStyle(
                                  fontSize: 11.5,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (rows[i].trailingLabel != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          rows[i].trailingLabel!,
                          style: AppTheme.bodyStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ],
                      if (rows[i].onTap != null) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.north_east_rounded,
                          size: 15,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact 6px-radius flat action button (solid primary or hairline outlined).
class InstrumentActionButton extends StatelessWidget {
  const InstrumentActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = primary
        ? colors.primary
        : (isDark ? AppTheme.alpineSurfaceHigh : AppTheme.glacialSurfaceHigh);
    final fg = primary ? colors.onPrimary : colors.onSurface;
    final border = primary
        ? colors.primary
        : (isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.controlRadius),
            border: Border.all(color: border, width: 1),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 14, color: fg),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: AppTheme.bodyStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// High-contrast tinted pill badge for wrapped status/warning tags (never clipped).
class AlpinePillBadge extends StatelessWidget {
  const AlpinePillBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.showDot = false,
    this.compact = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool showDot;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2.5 : 3.5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.44 : 0.28),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ] else if (icon != null) ...[
            Icon(icon, size: compact ? 11.5 : 12.5, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            softWrap: false,
            style: AppTheme.telemetryStyle(
              fontSize: compact ? 10.5 : 11,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
