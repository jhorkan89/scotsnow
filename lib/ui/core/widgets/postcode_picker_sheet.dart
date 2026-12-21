import 'package:material_ui/material_ui.dart';

import '../../../domain/models/travel_origin.dart';
import '../theme/app_theme.dart';
import '../view_models/app_state_view_model.dart';

/// Opens a modal bottom sheet to set or update the user's UK origin postcode.
Future<void> showPostcodePickerSheet(
  BuildContext context,
  AppStateViewModel viewModel,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) => _PostcodePickerSheet(viewModel: viewModel),
  );
}

class _PostcodePickerSheet extends StatefulWidget {
  const _PostcodePickerSheet({required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  State<_PostcodePickerSheet> createState() => _PostcodePickerSheetState();
}

class _PostcodePickerSheetState extends State<_PostcodePickerSheet> {
  late final TextEditingController _controller;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.viewModel.origin?.postcode ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _controller.text;
    if (!TravelOrigin.isValidUkPostcode(raw)) {
      setState(() {
        _errorText = 'Enter a valid UK postcode (e.g. NE6 5XX or EH1 1AA).';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    final result = await widget.viewModel.lookupPostcode(raw);
    if (!mounted) return;

    if (!result.isSuccess) {
      setState(() {
        _isSaving = false;
        _errorText = result.errorMessage ?? 'Could not verify postcode.';
      });
      return;
    }

    await widget.viewModel.updateOriginPostcode(result.origin!);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.location_on_outlined, color: AppTheme.iceCyan),
              SizedBox(width: 8),
              Text(
                'Origin UK Postcode',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Used to calculate drive times, sort by nearest, and power the Send It calculator.',
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _isSaving ? null : _submit(),
            onChanged: (value) {
              if (_errorText != null &&
                  TravelOrigin.isValidUkPostcode(value)) {
                setState(() => _errorText = null);
              }
            },
            decoration: InputDecoration(
              labelText: 'UK Postcode',
              hintText: 'e.g. NE6 5XX',
              errorText: _errorText,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.pin_drop_outlined),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _isSaving ? null : _submit,
              child: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save Postcode'),
            ),
          ),
        ],
      ),
    );
  }
}
