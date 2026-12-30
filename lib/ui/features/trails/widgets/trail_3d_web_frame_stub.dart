import 'package:material_ui/material_ui.dart';

class Trail3DWebFrame extends StatelessWidget {
  const Trail3DWebFrame({
    super.key,
    required this.payloadJson,
    required this.scrubJson,
  });

  final String payloadJson;
  final String scrubJson;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
