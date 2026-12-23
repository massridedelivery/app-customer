import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/features/food_order/domain/food_order_ending.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Why the customer cancels. Both null: they chose not to say.
typedef FoodCancelChoice = ({String? reason, String? note});

/// Asks to confirm the cancellation and, if they like, why. Null when the
/// customer keeps the order.
Future<FoodCancelChoice?> showFoodCancelSheet(BuildContext context) =>
    showModalBottomSheet<FoodCancelChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => const _FoodCancelSheet(),
    );

/// What the backend keeps of a note, counted as it does (code points: a Thai
/// vowel or tone mark is one of its own).
const _noteMax = 500;

class _FoodCancelSheet extends StatefulWidget {
  const _FoodCancelSheet();

  @override
  State<_FoodCancelSheet> createState() => _FoodCancelSheetState();
}

class _FoodCancelSheetState extends State<_FoodCancelSheet> {
  final _note = TextEditingController();
  String? _reason;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _confirm() {
    final note = _note.text.trim();
    Navigator.of(context).pop((
      reason: _reason,
      note: _reason == null || note.isEmpty ? null : note,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.foodCancelTitle, style: AppTypography.heading3),
              const SizedBox(height: 2),
              Text(
                l10n.foodCancelHint,
                style: AppTypography.caption4.copyWith(
                  color: AppColors.semanticGrayNeutralFgMidOnWhite,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final code in FoodCancelReason.all)
                    _chip(code, FoodCancelReason.label(l10n, code)),
                ],
              ),
              if (_reason != null) ...[
                const SizedBox(height: 16),
                _noteField(l10n),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('foodCancelConfirm'),
                onPressed: _confirm,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  textStyle: AppTypography.heading5,
                ),
                child: Text(l10n.foodCancelConfirm),
              ),
              const SizedBox(height: 4),
              TextButton(
                key: const Key('foodCancelKeep'),
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  foregroundColor: AppColors.semanticGrayNeutralFgMidOnWhite,
                  textStyle: AppTypography.label2,
                ),
                child: Text(l10n.foodCancelKeep),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String code, String label) {
    final selected = _reason == code;
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        key: Key('foodCancelReason_$code'),
        // A second tap takes the reason back.
        onPressed: () => setState(() => _reason = selected ? null : code),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          backgroundColor: selected ? AppColors.foundationRed200 : Colors.white,
          foregroundColor: selected
              ? AppColors.foundationRed900
              : AppColors.semanticGrayNeutralFgHigh,
          side: BorderSide(
            color: selected
                ? AppColors.foundationRed700
                : AppColors.foundationGrayscale300,
            width: selected ? 1.5 : 1,
          ),
          shape: const StadiumBorder(),
          textStyle: selected ? AppTypography.label2 : AppTypography.caption4,
        ),
        child: Text(label),
      ),
    );
  }

  Widget _noteField(AppLocalizations l10n) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color),
    );
    return TextField(
      key: const Key('foodCancelNote'),
      controller: _note,
      minLines: 2,
      maxLines: 4,
      style: AppTypography.body2,
      inputFormatters: [
        TextInputFormatter.withFunction(
          (old, next) => next.text.runes.length > _noteMax ? old : next,
        ),
      ],
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: l10n.foodCancelNoteHint,
        hintStyle: AppTypography.body2.copyWith(
          color: AppColors.semanticGrayNeutralFgMidOnWhite,
        ),
        counterText: '${_note.text.runes.length}/$_noteMax',
        contentPadding: const EdgeInsets.all(14),
        enabledBorder: border(AppColors.foundationGrayscale300),
        focusedBorder: border(AppColors.foundationGrayscale700),
      ),
    );
  }
}
