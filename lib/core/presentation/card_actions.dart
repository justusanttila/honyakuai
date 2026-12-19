import 'package:material_ui/material_ui.dart';

/// A card's main actions side by side, each taking an equal share of the
/// width, so the buttons line up however long their labels are.
class CardButtonRow extends StatelessWidget {
  const CardButtonRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, child) in children.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: child),
      ],
    ],
  );
}

/// One of a card's less frequent actions, as a full-width row with an icon
/// and an optional line saying what it does. [destructive] rows are drawn
/// in the error colour.
class CardActionRow extends StatelessWidget {
  const CardActionRow({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    this.onTap,
    this.destructive = false,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? Theme.of(context).colorScheme.error : null;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      dense: true,
      visualDensity: VisualDensity.compact,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      leading: Icon(icon, color: color),
      iconColor: color,
      textColor: color,
      title: Text(label),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing,
      enabled: onTap != null,
      onTap: onTap,
    );
  }
}

/// A red button for a deletion that can't be undone, as the Delete & reset
/// card lines them up. Each asks before it deletes anything.
class DangerButton extends StatelessWidget {
  const DangerButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ElevatedButton(
    style: ElevatedButton.styleFrom(
      backgroundColor: Colors.red,
      foregroundColor: Colors.white,
    ),
    onPressed: onPressed,
    child: Text(label, textAlign: TextAlign.center),
  );
}
