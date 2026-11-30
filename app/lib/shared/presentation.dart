import 'package:flutter/material.dart';

import '../core/theme.dart';

/// iOS Settings-style solid rounded icon tile with a white glyph.
class IosIconTile extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;
  const IosIconTile(this.icon, {super.key, this.color, this.size = 30});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color ?? Theme.of(context).colorScheme.primary,
      borderRadius: BorderRadius.circular(size * 0.24),
    ),
    child: Icon(icon, size: size * 0.6, color: Colors.white),
  );
}

/// Inset-grouped section (UITableView.Style.insetGrouped): a flat white
/// rounded block whose rows are separated by inset 0.5px separators.
class InsetGroup extends StatelessWidget {
  final List<Widget> children;
  final String? header;
  final String? footer;
  final double separatorIndent;
  const InsetGroup({
    super.key,
    required this.children,
    this.header,
    this.footer,
    this.separatorIndent = 60,
  });
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 7),
            child: Text(
              header!.toUpperCase(),
              style: t.textTheme.bodySmall?.copyWith(letterSpacing: 0.1),
            ),
          ),
        Material(
          color: t.colorScheme.surface,
          borderRadius: BorderRadius.circular(PncRadius.row),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: separatorIndent),
                    child: Container(height: 0.5, color: accent.hairline),
                  ),
                children[i],
              ],
            ],
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 7, 16, 0),
            child: Text(footer!, style: t.textTheme.bodySmall),
          ),
      ],
    );
  }
}

/// A single iOS table row: optional icon tile, title, subtitle, chevron.
class IosRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final Color? titleColor;
  const IosRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.chevron = true,
    this.titleColor,
  });
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 14, 10),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: t.textTheme.bodyLarge?.copyWith(color: titleColor),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(subtitle!, style: t.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              if (chevron) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: PncAccentTheme.of(context).hairline,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PageHeading extends StatelessWidget {
  final String title, subtitle;
  final String? eyebrow;
  final TextAlign textAlign;
  const PageHeading(
    this.title, {
    super.key,
    this.subtitle = '',
    this.eyebrow,
    this.textAlign = TextAlign.start,
  });
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final align = textAlign == TextAlign.center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: align,
      children: [
        if (eyebrow != null) ...[
          Text(
            eyebrow!.toUpperCase(),
            textAlign: textAlign,
            style: t.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 4),
        ],
        Text(title, textAlign: textAlign, style: t.textTheme.displaySmall),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: textAlign,
            style: t.textTheme.bodyMedium?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  final String title, message;
  final IconData icon;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
  });
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: Column(
        children: [
          Icon(icon, size: 48, color: t.colorScheme.onSurfaceVariant),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: t.textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: t.textTheme.bodyMedium?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const SectionCard({super.key, required this.title, required this.children});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 7),
        child: Text(
          title.toUpperCase(),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            letterSpacing: 0.1,
          ),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                children[i],
              ],
            ],
          ),
        ),
      ),
    ],
  );
}

class StatGrid extends StatelessWidget {
  final Map<String, String> values;
  const StatGrid(this.values, {super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final t = Theme.of(context);
      final columns = box.maxWidth >= 650
          ? 3
          : box.maxWidth >= 330 &&
                  MediaQuery.textScalerOf(context).scale(14) <= 21
              ? 2
              : 1;
      final width = (box.maxWidth - 10 * (columns - 1)) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final entry in values.entries)
            SizedBox(
              width: width,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.key,
                        style: t.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        entry.value,
                        style: t.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Widget? trailing;
  const MenuRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.trailing,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(PncRadius.row),
    clipBehavior: Clip.antiAlias,
    child: IosRow(
      leading: IosIconTile(icon),
      title: title,
      subtitle: subtitle,
      trailing: trailing,
      chevron: trailing == null,
      onTap: onTap,
    ),
  );
}
