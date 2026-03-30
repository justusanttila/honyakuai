import 'package:flutter/material.dart';

class ChapterSelectionHeader extends StatelessWidget {
  final Widget actions;

  const ChapterSelectionHeader({
    super.key,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Chapter Selection',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        actions,
      ],
    );
  }
}
