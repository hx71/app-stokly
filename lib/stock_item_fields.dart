import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'rupiah.dart';
import 'stock_item_photo.dart';
import 'theme.dart';

class StockItemFields extends StatelessWidget {
  const StockItemFields({
    super.key,
    required this.name,
    required this.costPrice,
    required this.salePrice,
    required this.quantity,
    this.existingNames = const {},
    this.allowMissingCostPrice = false,
    this.allowMissingSalePrice = false,
    this.isPurchase = false,
    this.onSubmitted,
    required this.photo,
    required this.onPhotoChanged,
  });

  static final _wholeNumber = RegExp(r'^[0-9]+$');

  final TextEditingController name;
  final TextEditingController costPrice;
  final TextEditingController salePrice;
  final TextEditingController quantity;
  final Set<String> existingNames;
  final bool allowMissingCostPrice;
  final bool allowMissingSalePrice;
  final bool isPurchase;
  final VoidCallback? onSubmitted;
  final Uint8List? photo;
  final ValueChanged<Uint8List?> onPhotoChanged;

  Widget _priceField(
    String label,
    TextEditingController controller, {
    required bool allowMissing,
    bool mustBePositive = false,
  }) {
    return TextFormField(
      controller: controller,
      inputFormatters: const [RupiahInputFormatter()],
      decoration: StoklyTheme.fieldDecoration(label: label, prefixText: 'Rp '),
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      validator: (value) {
        final digits = value?.trim() ?? '';
        if (digits.isEmpty && allowMissing) return null;
        final amount = parseRupiahInput(digits);
        if (amount == null) {
          return 'Masukkan ${label.toLowerCase()} yang valid.';
        }
        if (mustBePositive && amount == 0) {
          return 'Masukkan ${label.toLowerCase()} lebih dari 0.';
        }
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          controller: name,
          autofocus: true,
          decoration: StoklyTheme.fieldDecoration(
            label: 'Nama barang',
            icon: Icons.label_outline,
          ),
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          validator: (value) {
            final trimmed = value?.trim() ?? '';
            if (trimmed.isEmpty) return 'Masukkan nama barang.';
            if (existingNames.contains(trimmed.toLowerCase())) {
              return 'Nama barang sudah digunakan.';
            }
            return null;
          },
        ),
        const SizedBox(height: 14),
        _priceField(
          'Harga modal',
          costPrice,
          allowMissing: allowMissingCostPrice,
          mustBePositive: isPurchase,
        ),
        const SizedBox(height: 14),
        _priceField(
          'Harga jual',
          salePrice,
          allowMissing: allowMissingSalePrice,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: quantity,
          decoration: StoklyTheme.fieldDecoration(
            label: 'Jumlah stok',
            icon: Icons.numbers_rounded,
          ),
          keyboardType: TextInputType.number,
          textInputAction: onSubmitted == null
              ? TextInputAction.next
              : TextInputAction.done,
          onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
          validator: (value) {
            final amount = int.tryParse(value ?? '');
            if (value == null ||
                !_wholeNumber.hasMatch(value) ||
                amount == null) {
              return 'Masukkan jumlah stok yang valid.';
            }
            if (isPurchase && amount == 0) {
              return 'Masukkan jumlah stok lebih dari 0.';
            }
            return null;
          },
        ),
        const SizedBox(height: 14),
        StockPhotoField(photo: photo, onChanged: onPhotoChanged),
      ],
    );
  }
}
