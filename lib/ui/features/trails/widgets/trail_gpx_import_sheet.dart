import 'package:material_ui/material_ui.dart';

import '../../../../domain/use_cases/gpx_parser.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/desktop_frame.dart';
import '../platform/trail_platform_helper.dart';
import '../view_models/trails_view_model.dart';
import 'trail_theme.dart';

Future<void> showTrailGpxImportSheet(
  BuildContext context, {
  required TrailsViewModel trailsViewModel,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: DesktopResponsiveFrame.modalSheetConstraints,
    builder: (ctx) => _TrailGpxImportSheet(trailsViewModel: trailsViewModel),
  );
}

class _TrailGpxImportSheet extends StatefulWidget {
  const _TrailGpxImportSheet({required this.trailsViewModel});

  final TrailsViewModel trailsViewModel;

  @override
  State<_TrailGpxImportSheet> createState() => _TrailGpxImportSheetState();
}

class _TrailGpxImportSheetState extends State<_TrailGpxImportSheet> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _xmlController = TextEditingController();
  String? _error;
  bool _importing = false;

  @override
  void dispose() {
    _nameController.dispose();
    _xmlController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    setState(() => _error = null);
    final picked = await TrailPlatformHelper.pickGpxFileContent();
    if (!mounted) return;
    if (picked == null) {
      setState(() {
        _error =
            'No file selected — you can also paste GPX XML below.';
      });
      return;
    }
    _xmlController.text = picked.content;
    if (_nameController.text.trim().isEmpty) {
      _nameController.text =
          picked.name.replaceAll(RegExp(r'\.gpx$', caseSensitive: false), '');
    }
    await _importXml();
  }

  Future<void> _importXml() async {
    final xml = _xmlController.text.trim();
    if (xml.isEmpty) {
      setState(() => _error = 'Choose a .gpx file or paste GPX XML first.');
      return;
    }
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      final route = await widget.trailsViewModel.importGpxXml(
        xml,
        fileName: _nameController.text.trim().isEmpty
            ? null
            : _nameController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Imported "${route.name}" into My GPX.'),
        ),
      );
    } on GpxParseException catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = 'Could not parse GPX XML. Check <trkpt> or <rtept> tags.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          14,
          16,
          18 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.upload_file_rounded,
                    size: 20,
                    color: TrailColors.ukmoCyan,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Import .gpx Route',
                      style: AppTheme.displayStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Supports OS Maps, Walkhighlands & Komoot GPX files (auto-simplified to ≤ 250 points).',
                style: AppTheme.bodyStyle(
                  fontSize: 12,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _importing ? null : _pickFile,
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: const Text('Choose .gpx File'),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'Route Name (optional)',
                  hintText: 'e.g. Cairn Gorm Loop',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _xmlController,
                maxLines: 5,
                style: AppTheme.telemetryStyle(fontSize: 11.5),
                decoration: InputDecoration(
                  labelText: 'Or Paste GPX XML',
                  hintText: '<gpx><trk><trkseg><trkpt lat="..." lon="...">...',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: AppTheme.bodyStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: TrailColors.amberWarn,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _importing ? null : _importXml,
                    child: _importing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Parse & Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
