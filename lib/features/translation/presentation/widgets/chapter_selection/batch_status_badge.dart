import 'package:material_ui/material_ui.dart';

class BatchStatusBadge extends StatelessWidget {
  final IconData icon;
  final Color? color;

  const BatchStatusBadge({
    super.key,
    required this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Icon(
      icon,
      size: 16,
      color: color,
    );
  }
}
