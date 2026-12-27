import 'package:material_ui/material_ui.dart';

class Snow3DWebFrame extends StatelessWidget {
  const Snow3DWebFrame({
    super.key,
    required this.payloadJson,
    this.onClose,
    this.pauseNotifier,
  });

  final String payloadJson;
  final VoidCallback? onClose;
  final ValueNotifier<int>? pauseNotifier;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
