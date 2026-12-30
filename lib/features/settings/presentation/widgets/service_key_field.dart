import 'package:material_ui/material_ui.dart';

/// Takes the user's API key for a service, where a feature needs one that
/// may have nothing to do with the provider that translates.
class ServiceKeyField extends StatefulWidget {
  const ServiceKeyField({
    super.key,
    required this.label,
    required this.onSave,
    this.onCancel,
  });

  /// The service's name.
  final String label;
  final ValueChanged<String> onSave;

  /// Goes back to the key there is; null when there is none.
  final VoidCallback? onCancel;

  @override
  State<ServiceKeyField> createState() => _ServiceKeyFieldState();
}

class _ServiceKeyFieldState extends State<ServiceKeyField> {
  final _key = TextEditingController();

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  void _save() {
    final key = _key.text.trim();
    if (key.isNotEmpty) widget.onSave(key);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _key,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: '${widget.label} API key',
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.key),
        ),
        onSubmitted: (_) => _save(),
      ),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (widget.onCancel case final onCancel?)
            TextButton(onPressed: onCancel, child: const Text('Cancel')),
          const SizedBox(width: 8),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    ],
  );
}
