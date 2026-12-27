import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/travel_origin.dart';
import '../theme/app_theme.dart';
import '../view_models/app_state_view_model.dart';
import 'desktop_frame.dart';

/// Opens a frosted-glass modal bottom sheet to set or update the user's UK
/// origin postcode.
Future<void> showPostcodePickerSheet(
  BuildContext context,
  AppStateViewModel viewModel,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: kIsWeb
        ? const BoxConstraints(maxWidth: DesktopResponsiveFrame.standardMaxWidth)
        : null,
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + bottomInset),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.alpineSurface : AppTheme.glacialBg,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(
            color: isDark
                ? AppTheme.darkBorderSubtle
                : AppTheme.lightBorderSubtle,
            width: 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.location_on_outlined, color: colors.primary),
                const SizedBox(width: 8),
                Text(
                  'Origin UK Postcode',
                  style: AppTheme.displayStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Used to calculate drive times, sort by nearest, and power the Send It calculator.',
              style: AppTheme.bodyStyle(
                fontSize: 13,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              style: AppTheme.telemetryStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: colors.onSurface,
              ),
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
                filled: true,
                fillColor: isDark
                    ? AppTheme.abyssBg.withValues(alpha: 0.55)
                    : AppTheme.glacialSurfaceHigh.withValues(alpha: 0.65),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                ),
                prefixIcon: Icon(
                  Icons.pin_drop_outlined,
                  color: colors.primary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _isSaving ? null : _submit,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        'Save Postcode',
                        style: AppTheme.displayStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
