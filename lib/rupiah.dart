import 'package:flutter/services.dart';

final _thousands = RegExp(r'\B(?=(\d{3})+(?!\d))');
final _numericInput = RegExp(r'^[0-9.]*$');
final _rupiahInput = RegExp(r'^[0-9]+(?:\.[0-9]{3})*$');

String _groupDigits(String digits) =>
    digits.replaceAllMapped(_thousands, (_) => '.');

String rupiah(BigInt value) =>
    "${value.isNegative ? '−' : ''}Rp ${_groupDigits(value.abs().toString())}";

String formatRupiahInput(int? value) =>
    value == null ? '' : _groupDigits(value.toString());

int? parseRupiahInput(String? value) {
  final text = value?.trim() ?? '';
  if (!_rupiahInput.hasMatch(text)) return null;
  return int.tryParse(text.replaceAll('.', ''));
}

class RupiahInputFormatter extends TextInputFormatter {
  const RupiahInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    if (!_numericInput.hasMatch(newValue.text)) return oldValue;

    final digits = newValue.text.replaceAll('.', '');
    final formatted = _groupDigits(digits);
    if (formatted == newValue.text) return newValue;

    int mapOffset(int offset) {
      if (offset < 0) return formatted.length;
      final digitsBefore = newValue.text
          .substring(0, offset)
          .replaceAll('.', '')
          .length;
      var index = 0;
      var count = 0;
      while (count < digitsBefore && index < formatted.length) {
        if (formatted[index++] != '.') count++;
      }
      return index;
    }

    final selection = newValue.selection;
    return TextEditingValue(
      text: formatted,
      selection: TextSelection(
        baseOffset: mapOffset(selection.baseOffset),
        extentOffset: mapOffset(selection.extentOffset),
      ),
    );
  }
}
