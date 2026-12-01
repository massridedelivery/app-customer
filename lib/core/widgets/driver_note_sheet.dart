import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The note to the driver (backend v1.6.26 `note`): at most 200 characters
/// as the backend counts them (Unicode code points, after trimming, so a
/// Thai vowel or tone mark counts as one). Longer is 400 NOTE_TOO_LONG, which
/// the field never lets happen.
const kDriverNoteMax = 200;

/// The note's length as the backend counts it.
int driverNoteLength(String text) => text.trim().runes.length;

/// Stops typing or pasting past [kDriverNoteMax] code points.
class DriverNoteLimitFormatter extends TextInputFormatter {
  const DriverNoteLimitFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (driverNoteLength(newValue.text) <= kDriverNoteMax) return newValue;
    // A paste that runs over: keep what fits.
    if (driverNoteLength(oldValue.text) <= kDriverNoteMax &&
        newValue.text.length > oldValue.text.length) {
      final lead = newValue.text.length - newValue.text.trimLeft().length;
      final runes = newValue.text.runes.toList();
      final kept = String.fromCharCodes(runes.take(lead + kDriverNoteMax));
      return TextEditingValue(
        text: kept,
        selection: TextSelection.collapsed(offset: kept.length),
      );
    }
    return oldValue;
  }
}

/// The sheet to write the note: back with the note (trimmed; '' removes it),
/// or null when dismissed.
Future<String?> showDriverNoteSheet(
  BuildContext context, {
  String initial = '',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: SafeArea(child: _DriverNoteEditor(initial: initial)),
    ),
  );
}

class _DriverNoteEditor extends StatefulWidget {
  const _DriverNoteEditor({required this.initial});

  final String initial;

  @override
  State<_DriverNoteEditor> createState() => _DriverNoteEditorState();
}

class _DriverNoteEditorState extends State<_DriverNoteEditor> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void initState() {
    super.initState();
    _c.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final had = widget.initial.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.driverNoteTitle, style: AppTypography.heading4),
          const SizedBox(height: 4),
          Text(
            l10n.driverNoteHelp,
            style: AppTypography.caption3.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('driverNoteField'),
            controller: _c,
            autofocus: true,
            maxLines: 3,
            minLines: 2,
            textInputAction: TextInputAction.newline,
            inputFormatters: const [DriverNoteLimitFormatter()],
            decoration: InputDecoration(
              hintText: l10n.driverNoteHint,
              counterText: '${driverNoteLength(_c.text)}/$kDriverNoteMax',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AppColors.primary,
                  width: 2,
                ),
              ),
            ),
            cursorColor: AppColors.primary,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (had) ...[
                Expanded(
                  child: OutlinedButton(
                    key: const Key('driverNoteRemove'),
                    onPressed: () => Navigator.pop(context, ''),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(
                        color: AppColors.foundationGrayscale300,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(l10n.driverNoteRemove),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 2,
                child: FilledButton(
                  key: const Key('driverNoteSave'),
                  onPressed: () => Navigator.pop(context, _c.text.trim()),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    l10n.driverNoteSave,
                    style: AppTypography.label1.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
